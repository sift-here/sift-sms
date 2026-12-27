import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:sms_classifier/sms_classifier.dart';

import '../../../core/sms/sms_api.g.dart';
import 'db.dart';
import 'sms_app.dart';
import 'sms_source.dart';

/// What to classify: the sender address, the body, whether the sender is a
/// saved contact.
typedef SortInput = (String address, String body, bool isContact);

/// The classifier's answer, in database terms.
typedef Sorted = ({
  String senderKey,
  int category,
  int? sub,
  String rule,
  double confidence,
  String? otpCode,
  int? otpValidMs,
});

/// Runs the classifier over a batch. The default sends it to a background
/// isolate; tests pass [sortHere] to stay on the test's own event loop.
typedef SortRunner = Future<List<Sorted>> Function(List<SortInput> batch);

Future<List<Sorted>> sortInIsolate(List<SortInput> batch) =>
    Isolate.run(() => sortHere(batch));

Future<List<Sorted>> sortHere(List<SortInput> batch) async => [
  for (final (address, body, isContact) in batch)
    _sortOne(address, body, isContact),
];

/// One message; a classifier crash on one odd message never stops a sync —
/// it is stored as `unsorted` in Transactional and re-sorted on the next
/// classifier version.
///
/// [rule] is the tab you moved its sender to, if any.
Sorted _sortOne(String address, String body, bool isContact, [int? rule]) {
  try {
    final r = classify(
      SmsInput(sender: address, body: body, senderIsContact: isContact),
      override: rule == null ? null : SmsCategory.values[rule],
    );
    return (
      senderKey: r.sender.key,
      category: r.category.index,
      sub: r.sub?.index,
      rule: r.rule,
      confidence: r.confidence,
      otpCode: r.otp?.code,
      otpValidMs: r.otp?.validFor?.inMilliseconds,
    );
  } on Object {
    return unsortedFallback(address, rule);
  }
}

/// Stored for a message the classifier crashed on: grouped with its sender,
/// and written with classifier version 0 so the next sync tries it again.
Sorted unsortedFallback(String address, [int? rule]) {
  String key;
  try {
    key = parseSender(address).key;
  } on Object {
    key = address;
  }
  return (
    senderKey: key,
    category: rule ?? SmsCategory.transactions.index,
    sub: null,
    rule: 'unsorted',
    confidence: 0,
    otpCode: null,
    otpValidMs: null,
  );
}

/// The offer to make Sift SMS the SMS app: never answered, put off
/// with "Not now", or news again because it was the SMS app and no longer is.
enum SwitchAsk { first, later, again }

class SyncResult {
  const SyncResult({
    required this.added,
    required this.updated,
    required this.deleted,
    required this.resorted,
    required this.elapsed,
  });

  final int added;
  final int updated;
  final int deleted;
  final int resorted;
  final Duration elapsed;

  bool get changedAnything => added + updated + deleted + resorted > 0;

  @override
  String toString() =>
      '+$added ~$updated -$deleted ↻$resorted in ${elapsed.inMilliseconds} ms';
}

/// What Sift SMS holds and how its syncs went — the Storage & sync screen. A
/// null field was never measured.
class SyncInfo {
  const SyncInfo({
    required this.byCategory,
    required this.firstSync,
    required this.lastSyncAt,
    required this.lastSyncTookMs,
    required this.indexBuild,
    required this.sizeBytes,
  });

  /// Inbox and sent messages per `SmsCategory.index`.
  final Map<int, int> byCategory;

  /// The first full read of the phone, when it finished in one go.
  final ({int count, int ms})? firstSync;
  final int? lastSyncAt;
  final int? lastSyncTookMs;

  /// The search index built on the upgrade to v6; null on a fresh install
  /// (the index fills during the first read).
  final ({int count, int ms})? indexBuild;
  final int sizeBytes;

  int get total => byCategory.values.fold(0, (a, b) => a + b);
}

/// The phone reported no SMS at all while Sift SMS has some — treated as a
/// failed read, never as "delete everything".
class EmptyPhoneRead implements Exception {
  @override
  String toString() => 'The phone reported no messages';
}

/// Keeps [db] in step with the phone's SMS store.
///
/// Every sync reconciles instead of trusting "ids above the last one": the
/// provider reuses `_id`s and changes rows in place. Compare the phone's
/// `(_id, date, read, type)` with ours, then fetch new or reused ids, update
/// read/type, delete what is gone, and re-sort rows whose contact status or
/// classifier version is stale. One sync at a time; a request during a sync
/// runs exactly one more — also when that sync failed.
class SmsRepository {
  SmsRepository(
    this.db,
    this.source, {
    required this.contactsAllowed,
    this.sort = sortInIsolate,
    this.batchSize = 2000,
    this.sqlChunk = 500,
    this.now = DateTime.now,
    this.app,
  });

  final SiftDb db;
  final SmsSource source;

  /// Being the phone's SMS app; null where there is no phone
  /// (most tests) — reply, compose and the "make default" card then hide.
  final SmsApp? app;
  final Future<bool> Function() contactsAllowed;
  final SortRunner sort;

  /// Messages classified and written per transaction.
  final int batchSize;

  /// Ids per `IN (…)` — far below SQLite's 32 766-variable limit.
  final int sqlChunk;

  /// Clock, for the "phone really is empty" grace period; tests pass a fake.
  final DateTime Function() now;

  /// How long the phone must keep reporting zero SMS before Sift SMS believes
  /// it (the user deleted everything) and clears its copy too.
  static const emptyGrace = Duration(minutes: 2);

  /// `(done, total)` while a first sync is reading the phone; null otherwise.
  final progress = ValueNotifier<(int, int)?>(null);

  /// Ticks after every sync that finished, whoever started it — Storage &
  /// sync reads its numbers again (seen on a phone: the
  /// screen kept an old "Last sync" after Sift SMS came back to the front).
  final synced = ValueNotifier<int>(0);

  Future<SyncResult>? _running;
  bool _again = false;

  /// Every inbox and sent message with one sender, oldest first.
  Stream<List<Message>> watchConversation(String senderKey, {int? threadId}) =>
      db.watchConversation(senderKey, threadId: threadId);

  /// One row per conversation in a tab, newest first.
  Stream<List<ConversationRow>> watchConversations(
    int category, {
    required int limit,
  }) => db.watchConversations(category, limit: limit);

  /// Unread messages per category, all and since midnight.
  Stream<UnreadCounts> watchUnreadCounts({
    required int todayMs,
    Set<String> except = const {},
  }) => db.watchUnreadCounts(todayMs: todayMs, except: except);

  /// Phone and notifications were asked for since the app opened; asked again
  /// at once, Android would show the same boxes twice.
  bool askedPermissions = false;

  /// Android's box to make Sift SMS the SMS app; it goes on to ask for phone
  /// and notifications. True when Sift SMS now is.
  Future<bool> becomeSmsApp() async {
    askedPermissions = true; // before: coming back from the box re-checks
    var yes = false;
    try {
      yes = await app?.requestDefault() ?? false;
    } finally {
      askedPermissions = yes;
    }
    return yes;
  }

  /// The conversation was shown up to [untilMs] ("seen in Sift SMS").
  Future<void> markSeen(String convKey, int untilMs) =>
      db.markSeen(convKey, untilMs);

  /// Starred messages, newest first.
  Stream<List<MessageRow>> watchStarred({required int limit}) =>
      db.watchStarred(limit: limit);

  /// Every message, one row each, newest first — the All tab.
  Stream<List<MessageRow>> watchAll({required int limit}) =>
      db.watchAll(limit: limit);

  /// Messages containing any of the query's words, most matched first, then
  /// newest.
  Stream<List<SearchRow>> watchSearch(
    String query, {
    int? category,
    bool starredOnly = false,
    required int limit,
  }) => db.watchSearch(
    query,
    category: category,
    starredOnly: starredOnly,
    limit: limit,
  );

  /// Ids of the starred messages in one conversation.
  Stream<Set<int>> watchStarredIds(String senderKey, {int? threadId}) =>
      db.watchStarredIds(senderKey, threadId: threadId);

  Future<void> setStar(Message message, bool starred) =>
      db.setStar(message, starred, now: now().millisecondsSinceEpoch);

  // ---- Delete, mark read, old OTPs ------------------------------

  /// Deletes from the phone's store, then from Sift SMS's copy. Returns how
  /// many went; 0 (and nothing touched) when Sift SMS isn't the SMS app. A
  /// message the phone kept comes back with the next sync.
  Future<int> deleteMessages(List<MessageKey> keys) async {
    final app = this.app;
    if (app == null || keys.isEmpty) return 0;
    final gone = await app.deleteMessages(keys);
    if (gone > 0) await db.removeMessages(keys);
    return gone;
  }

  /// What "Delete chat" would remove: everything but starred messages.
  Future<List<MessageKey>> conversationToDelete(
    String senderKey, {
    int? threadId,
  }) => db.conversationToDelete(senderKey, threadId: threadId);

  /// Marks chats read, in every tab, as a chat you open is: in
  /// Sift SMS, and on the phone when it is the SMS app (best effort). One
  /// write here and one round to the phone, so the list redraws once.
  Future<void> markChatsRead(Iterable<ConversationRow> chats) async {
    final ids = await db.transaction(() async {
      final unread = <int>[];
      for (final c in chats) {
        unread.addAll(
          await db.unreadIds(senderKey: c.senderKey, threadId: c.ownThread),
        );
        await db.markSeenToLatest(
          senderKey: c.senderKey,
          threadId: c.ownThread,
        );
      }
      return unread;
    });
    await _markReadOnPhone(ids);
  }

  /// What deleting [chats] would remove: [keys] without starred
  /// messages, the [chats] that have any, and how many of the keys sit
  /// [elsewhere]: by category, outside the tab [category] you look at.
  Future<
    ({
      List<MessageKey> keys,
      List<ConversationRow> chats,
      Map<int, int> elsewhere,
    })
  >
  chatsToDelete(
    Iterable<ConversationRow> chats, {
    required int category,
  }) async {
    final keys = <MessageKey>{};
    final some = <ConversationRow>[];
    final elsewhere = <int, int>{};
    for (final c in chats) {
      final found = await db.conversationToDeleteByTab(
        c.senderKey,
        threadId: c.ownThread,
      );
      if (found.isEmpty) continue;
      some.add(c);
      for (final m in found) {
        if (keys.add(m.key) && m.category != category) {
          elsewhere.update(m.category, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    return (keys: keys.toList(), chats: some, elsewhere: elsewhere);
  }

  /// "Mark all read" for one tab.
  Future<void> markAllRead(int category) async {
    final ids = await db.unreadIds(category: category);
    await db.markSeenToLatest(category: category);
    await _markReadOnPhone(ids);
  }

  Future<void> _markReadOnPhone(List<int> ids) async {
    final app = this.app;
    if (app == null || ids.isEmpty) return;
    try {
      for (var i = 0; i < ids.length; i += 500) {
        await app.markRead(ids.sublist(i, math.min(i + 500, ids.length)));
      }
    } on Object {
      // Seen in Sift SMS already; the phone's flags catch up next time.
    }
  }

  // ---- Move a sender to another tab ------------------------------

  /// The tab you chose for [senderKey], null when Sift SMS sorts it, and how
  /// many of its messages are in each, the latest one's tab first.
  Future<({int? chosen, Map<int, int> counts})> tabsOf(
    String senderKey,
  ) async => (
    chosen: (await db.senderTabs())[senderKey],
    counts: await db.tabCountsOf(senderKey),
  );

  /// Puts each sender in its tab, old messages and those still to come: your
  /// choice wins over the sorting. Null lets Sift SMS sort it again. Returns
  /// what was chosen before, which is what Undo sets.
  Future<Map<String, int?>> moveSenders(Map<String, int?> tabs) async {
    final rules = await db.senderTabs();
    final before = {for (final sender in tabs.keys) sender: rules[sender]};
    await db.setSenderTabs(tabs);
    try {
      for (final sender in tabs.keys) {
        final rows = await (db.select(
          db.messages,
        )..where((m) => m.senderKey.equals(sender))).get();
        // Contacts stay as stored: only the tab is in question.
        await _resort(rows, null);
      }
    } on Object {
      // The choice is saved and its messages are marked: the next sync does it.
    }
    return before;
  }

  /// An OTP counts as old this many days after it arrived — you choose,
  /// 15 unless changed.
  static const otpDaysDefault = 15;
  static const otpDaysMin = 1;
  static const otpDaysMax = 365;
  static const otpDaysKey = 'otp.max_age_days';

  /// The daily clear runs at most this often.
  static const otpClearEvery = Duration(hours: 1);

  static const otpClearDailyKey = 'otp.clear_daily';
  static const otpReviewedKey = 'otp.reviewed';
  static const otpClearLastKey = 'otp.clear_last_ms';

  /// How many days an OTP is kept; [otpDaysDefault] until you set it, and
  /// a stored value outside 1–365 reads as the default.
  Future<int> otpMaxAgeDays() async {
    final days = int.tryParse(await db.metaValue(otpDaysKey) ?? '');
    return days != null && days >= otpDaysMin && days <= otpDaysMax
        ? days
        : otpDaysDefault;
  }

  /// Sets the number of days; anything outside 1–365 is refused. A smaller
  /// number would let the daily clear delete OTPs you haven't seen listed,
  /// so it turns the daily clear off and asks for a look at the list again.
  Future<void> setOtpMaxAgeDays(int days) async {
    if (days < otpDaysMin || days > otpDaysMax) {
      throw ArgumentError.value(days, 'days', 'must be 1–365');
    }
    final before = await otpMaxAgeDays();
    await db.setMeta(otpDaysKey, '$days');
    if (days < before) {
      await setOtpClearDaily(false);
      await db.setMeta(otpReviewedKey, '0');
    }
  }

  /// Flash SMS still on the phone, newest first. Empty when Sift SMS
  /// isn't the SMS app's bridge (tests without one) or none arrived.
  Future<List<MessageRow>> flashMessages() async {
    final keys = await app?.flashKeys() ?? const <MessageKey>[];
    return keys.isEmpty ? const [] : db.messagesByKeys(keys);
  }

  /// OTPs that "clear old OTPs" would delete now — the review list. Only
  /// messages that **state** their code ("OTP is 1234"): a bank alert
  /// saying "never share OTP" next to a balance has a Copy chip but is
  /// never cleared (there are no backups).
  Future<List<MessageRow>> oldOtps() async {
    final days = await otpMaxAgeDays();
    return [
      for (final c in await db.oldOtpCandidates(
        beforeMs: now().subtract(Duration(days: days)).millisecondsSinceEpoch,
      ))
        if (isStatedOtp(c.body, c.code)) c.row,
    ];
  }

  /// Whether old OTPs are cleared every day — off until you turn it on.
  Future<bool> otpClearDaily() async =>
      await db.metaValue(otpClearDailyKey) == '1';

  Future<void> setOtpClearDaily(bool on) =>
      db.setMeta(otpClearDailyKey, on ? '1' : '0');

  /// You opened the review list once — the daily switch can be turned on.
  Future<bool> otpsReviewed() async =>
      await db.metaValue(otpReviewedKey) == '1';

  Future<void> markOtpsReviewed() => db.setMeta(otpReviewedKey, '1');

  /// Deletes the old OTPs now; how many went.
  Future<int> clearOldOtps() async {
    final gone = await deleteMessages([
      for (final m in await oldOtps()) (id: m.id, date: m.date),
    ]);
    await db.setMeta(otpClearLastKey, '${now().millisecondsSinceEpoch}');
    return gone;
  }

  /// After a sync: the daily clear, when it's on and hasn't run in the last
  /// hour. Never throws — a failure waits for the next open.
  Future<int> clearOldOtpsIfDue() async {
    try {
      if (app == null || !await otpClearDaily()) return 0;
      final last = int.tryParse(await db.metaValue(otpClearLastKey) ?? '');
      final nowMs = now().millisecondsSinceEpoch;
      if (last != null && nowMs - last < otpClearEvery.inMilliseconds) return 0;
      return await clearOldOtps();
    } on Object {
      return 0;
    }
  }

  /// What the note about the SMS app says next.
  static const switchAskKey = 'note.switch';

  Future<SwitchAsk> switchAsk() async {
    final saved = await db.metaValue(switchAskKey);
    return SwitchAsk.values.firstWhere(
      (a) => a.name == saved,
      orElse: () => SwitchAsk.first,
    );
  }

  Future<void> setSwitchAsk(SwitchAsk ask) =>
      db.setMeta(switchAskKey, ask.name);

  static const lastTabKey = 'sms.last_tab';

  /// The tab open when Messages was last left; null on first run.
  Future<String?> lastTab() => db.metaValue(lastTabKey);

  Future<void> saveLastTab(String tab) => db.setMeta(lastTabKey, tab);

  /// Meta keys for Storage & sync.
  static const firstSyncKey = 'first_sync';
  static const lastSyncKey = 'last_sync_ms';
  static const lastSyncTookKey = 'last_sync_took_ms';

  /// What the Storage & sync screen shows.
  Future<SyncInfo> syncInfo() async => SyncInfo(
    byCategory: await db.countsByCategory(),
    firstSync: parseCountMs(await db.metaValue(firstSyncKey)),
    lastSyncAt: int.tryParse(await db.metaValue(lastSyncKey) ?? ''),
    lastSyncTookMs: int.tryParse(await db.metaValue(lastSyncTookKey) ?? ''),
    indexBuild: parseCountMs(await db.metaValue(SiftDb.ftsRebuildKey)),
    sizeBytes: await db.sizeBytes(),
  );

  /// The phone's SMS store changed (while the app is running).
  Stream<void> get changes => source.changes;

  /// Messages being sent again. The phone dates one anew when it takes it, so
  /// once a sync has read that the key here no longer matches any message.
  final _resending = <MessageKey>{};

  /// [m] was sent again and the phone's answer isn't in yet: no second Retry,
  /// it would send (and cost) the SMS twice.
  bool isResending(Message m) => _resending.contains((id: m.id, date: m.date));

  /// Sends a failed message again; a second ask while it is on its way does
  /// nothing. Throws when the phone refuses it.
  Future<void> resend(Message m) async {
    final app = this.app;
    final key = (id: m.id, date: m.date);
    if (app == null || !_resending.add(key)) return;
    try {
      await app.resend(m.id);
    } on Object {
      _resending.remove(key);
      rethrow;
    }
  }

  Future<SyncResult> sync() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    final run = _loop().whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  Future<SyncResult> _loop() async {
    var retriedAfterError = false;
    while (true) {
      _again = false;
      try {
        final result = await _syncOnce();
        synced.value++;
        if (!_again) return result;
      } on Object {
        // A change that arrived during a failed sync gets one more try.
        if (!_again || retriedAfterError) rethrow;
        retriedAfterError = true;
      } finally {
        progress.value = null;
      }
    }
  }

  /// Contact names by sender key; `{}` when contacts are off; null when the
  /// read failed — then contact status is left as it is this time.
  Future<Map<String, String>?> _contacts() async {
    try {
      return await contactsAllowed()
          ? await source.contactsByKey()
          : const <String, String>{};
    } on Object {
      return null;
    }
  }

  Future<SyncResult> _syncOnce() async {
    final watch = Stopwatch()..start();
    final contacts = await _contacts();
    final phoneStates = await source.idStates();
    final phone = {for (final s in phoneStates) s.id: s};

    final m = db.messages;
    final localRows =
        await (db.selectOnly(m)..addColumns([
              m.id,
              m.date,
              m.read,
              m.type,
              m.address,
              m.isContact,
              m.contactName,
              m.classifierVersion,
            ]))
            .get();
    if (phone.isEmpty && localRows.isNotEmpty) {
      // A glitch, or did the user delete every SMS? Believe it only once the
      // phone has stayed empty for [emptyGrace].
      final firstSeen = int.tryParse(await db.metaValue('empty_since') ?? '');
      final t = now().millisecondsSinceEpoch;
      if (firstSeen == null) {
        await db.setMeta('empty_since', '$t');
        throw EmptyPhoneRead();
      }
      if (t - firstSeen < emptyGrace.inMilliseconds) throw EmptyPhoneRead();
    }
    if (phone.isNotEmpty || localRows.isEmpty) {
      await (db.delete(
        db.meta,
      )..where((r) => r.key.equals('empty_since'))).go();
    }

    final toFetch = <int>[];
    final toUpdate = <SmsIdState>[];
    final toDelete = <int>[];
    final toResort = <int>[];
    final known = <int>{};

    for (final row in localRows) {
      final id = row.read(m.id)!;
      final now = phone[id];
      if (now == null) {
        toDelete.add(id);
        continue;
      }
      known.add(id);
      if (now.date != row.read(m.date)) {
        toFetch.add(id); // id reused for a different message
        continue;
      }
      if (now.read != row.read(m.read) || now.type != row.read(m.type)) {
        toUpdate.add(now);
      }
      var stale = row.read(m.classifierVersion)! < classifierVersion;
      if (contacts != null) {
        final name = _contactName(contacts, row.read(m.address)!);
        stale |=
            (name != null) != row.read(m.isContact) ||
            name != row.read(m.contactName);
      }
      if (stale) toResort.add(id);
    }
    for (final id in phone.keys) {
      if (!known.contains(id)) toFetch.add(id);
    }

    var added = 0;
    final first = localRows.isEmpty && toFetch.isNotEmpty;
    if (first) {
      // First sync: write each page as it arrives, so progress is visible
      // and a kill part-way keeps what was done.
      progress.value = (0, phone.length);
      await for (final page in source.readAll()) {
        added += await _write(page, contacts);
        progress.value = (added, phone.length);
      }
    } else if (toFetch.isNotEmpty) {
      added = await _write(await source.messagesByIds(toFetch), contacts);
    }

    var resorted = 0;
    for (final ids in _chunks(toResort, sqlChunk)) {
      final rows = await (db.select(m)..where((t) => t.id.isIn(ids))).get();
      resorted += await _resort(rows, contacts);
    }

    await db.batch((b) {
      for (final s in toUpdate) {
        b.update(
          m,
          MessagesCompanion(read: Value(s.read), type: Value(s.type)),
          where: (t) => t.id.equals(s.id),
        );
      }
      for (final ids in _chunks(toDelete, sqlChunk)) {
        b.deleteWhere(m, (t) => t.id.isIn(ids));
      }
    });
    // A deleted or replaced message takes its star with it.
    if (toDelete.isNotEmpty || toFetch.isNotEmpty) await db.dropOrphanStars();
    final took = watch.elapsedMilliseconds;
    // Storage & sync. Written only by a sync that finished: a first
    // read killed part-way is finished by an ordinary sync later, and is then
    // shown as not measured rather than as a wrong, short time.
    // Kept once written: after the empty-phone grace period wipes Sift SMS's
    // copy, the next read is not a first read of this install. Clearing
    // Sift SMS's storage clears this too, so a re-measure still works.
    if (first && await db.metaValue(firstSyncKey) == null) {
      await db.setMeta(firstSyncKey, '$added,$took');
    }
    await db.setMeta(lastSyncKey, '${now().millisecondsSinceEpoch}');
    await db.setMeta(lastSyncTookKey, '$took');

    return SyncResult(
      added: added,
      updated: toUpdate.length,
      deleted: toDelete.length,
      resorted: resorted,
      elapsed: watch.elapsed,
    );
  }

  /// Classifies and upserts [rows]. Upsert, not replace: a column this sync
  /// does not own would survive a refetch. (Stars live in their own table,
  /// keyed by id and date.)
  Future<int> _write(
    List<SmsMessage> rows,
    Map<String, String>? contacts,
  ) async {
    for (final batch in _chunks(rows, batchSize)) {
      final names = [
        for (final s in batch) _contactName(contacts ?? const {}, s.address),
      ];
      final sorted = await sort([
        for (var j = 0; j < batch.length; j++)
          (batch[j].address, batch[j].body, names[j] != null),
      ]);
      // The rules are read and the rows written in one go, so a move or its
      // Undo lands wholly before or after this batch.
      await db.transaction(() async {
        final moved = await db.senderTabs();
        await db.batch(
          (b) => b.insertAllOnConflictUpdate(db.messages, [
            for (var j = 0; j < batch.length; j++)
              _companion(
                batch[j],
                names[j],
                _byRule(
                  sorted[j],
                  moved,
                  batch[j].address,
                  batch[j].body,
                  names[j] != null,
                ),
              ),
          ]),
        );
      });
    }
    return rows.length;
  }

  Future<int> _resort(List<Message> rows, Map<String, String>? contacts) async {
    for (final batch in _chunks(rows, batchSize)) {
      // Contacts unknown this time: keep each row's current contact status.
      final names = [
        for (final r in batch)
          contacts == null ? r.contactName : _contactName(contacts, r.address),
      ];
      final sorted = await sort([
        for (var j = 0; j < batch.length; j++)
          (batch[j].address, batch[j].body, names[j] != null),
      ]);
      await db.transaction(() async {
        final moved = await db.senderTabs(); // as in [_write]
        await db.batch((b) {
          for (var j = 0; j < batch.length; j++) {
            final row = batch[j];
            final s = _byRule(
              sorted[j],
              moved,
              row.address,
              row.body,
              names[j] != null,
            );
            b.update(
              db.messages,
              MessagesCompanion(
                isContact: Value(names[j] != null),
                contactName: Value(names[j]),
                senderKey: Value(s.senderKey),
                category: Value(s.category),
                sub: Value(s.sub),
                rule: Value(s.rule),
                confidence: Value(s.confidence),
                otpCode: Value(s.otpCode),
                otpValidMs: Value(s.otpValidMs),
                classifierVersion: Value(
                  s.rule == 'unsorted' ? 0 : classifierVersion,
                ),
              ),
              // The phone may give its id to another message meanwhile.
              where: (t) => t.id.equals(row.id) & t.date.equals(row.date),
            );
          }
        });
      });
    }
    return rows.length;
  }

  /// [sorted], or sorted by the tab you moved its sender to. Done
  /// here and not in the isolate: the rules are only certain inside the
  /// transaction that writes, and few senders have one.
  static Sorted _byRule(
    Sorted sorted,
    Map<String, int> rules,
    String address,
    String body,
    bool isContact,
  ) {
    final rule = rules[sorted.senderKey];
    if (rule == null) return sorted;
    return sorted.rule == 'unsorted'
        ? unsortedFallback(address, rule)
        : _sortOne(address, body, isContact, rule);
  }

  static Iterable<List<T>> _chunks<T>(List<T> list, int size) sync* {
    for (var i = 0; i < list.length; i += size) {
      yield list.sublist(i, i + size < list.length ? i + size : list.length);
    }
  }

  static String? _contactName(Map<String, String> contacts, String address) {
    if (contacts.isEmpty) return null;
    final sender = parseSender(address);
    return sender.kind == SenderKind.phone ? contacts[sender.key] : null;
  }

  static MessagesCompanion _companion(
    SmsMessage s,
    String? contactName,
    Sorted r,
  ) => MessagesCompanion.insert(
    id: Value(s.id),
    threadId: s.threadId,
    address: s.address,
    senderKey: r.senderKey,
    body: s.body,
    date: s.date,
    dateSent: Value(s.dateSent),
    type: s.type,
    read: s.read,
    subId: Value(s.subId),
    isContact: contactName != null,
    contactName: Value(contactName),
    category: r.category,
    sub: Value(r.sub),
    rule: r.rule,
    confidence: r.confidence,
    otpCode: Value(r.otpCode),
    otpValidMs: Value(r.otpValidMs),
    classifierVersion: r.rule == 'unsorted' ? 0 : classifierVersion,
  );
}
