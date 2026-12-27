import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:sms_classifier/sms_classifier.dart' show unknownKey;

import 'sms_app.dart' show MessageKey;

part 'db.g.dart';

/// Sift SMS's own copy of every SMS on the phone, with the classifier's result.
/// The phone's SMS store stays the source of truth; this mirror is kept in step
/// by `SmsRepository.sync`.
@TableIndex(name: 'messages_date', columns: {#date})
@TableIndex(name: 'messages_category_date', columns: {#category, #date})
@TableIndex(name: 'messages_category_read', columns: {#category, #read})
@TableIndex(name: 'messages_thread', columns: {#threadId})
// v3: (sender_key, date) replaces `messages_sender` — the conversation
// screen reads one sender in date order without a temp sort.
@TableIndex(name: 'messages_sender_date', columns: {#senderKey, #date})
@DataClassName('Message')
class Messages extends Table {
  /// Provider `_id`. A key, not a high-water mark — see SmsRepository.
  IntColumn get id => integer()();
  IntColumn get threadId => integer()();
  TextColumn get address => text()();

  /// `SenderInfo.key` — the same sender across routes (`AX-HDFCBK-T` →
  /// `HDFCBK`).
  TextColumn get senderKey => text()();
  TextColumn get body => text()();

  /// Milliseconds since epoch.
  IntColumn get date => integer()();
  IntColumn get dateSent => integer().nullable()();

  /// 1 inbox, 2 sent, 3 draft, 4 outbox, 5 failed, 6 queued. The lists show
  /// all but drafts ([SiftDb.shownTypes]).
  IntColumn get type => integer()();
  BoolColumn get read => boolean()();

  /// SIM subscription (dual SIM), when the phone reports it.
  IntColumn get subId => integer().nullable()();

  BoolColumn get isContact => boolean()();
  TextColumn get contactName => text().nullable()();

  /// `SmsCategory.index`: 0 personal, 1 transactions, 2 promotions.
  IntColumn get category => integer()();

  /// `SmsSub.index` or null: 0 otp, 1 service, 2 government.
  IntColumn get sub => integer().nullable()();
  TextColumn get rule => text()();
  RealColumn get confidence => real()();
  TextColumn get otpCode => text().nullable()();
  IntColumn get otpValidMs => integer().nullable()();

  /// `classifierVersion` that produced category/sub/otp; older rows are
  /// re-sorted.
  IntColumn get classifierVersion => integer()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class Meta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// "Seen in Sift SMS": a conversation's received messages up to [untilMs] count
/// as read, whatever the phone's own read flag says. Sift SMS can only change
/// that flag once it is the default SMS app.
@DataClassName('SeenMark')
class Seen extends Table {
  /// [conversationKey] of the conversation.
  TextColumn get convKey => text()();
  IntColumn get untilMs => integer()();

  @override
  Set<Column<Object>> get primaryKey => {convKey};
}

/// A starred message. Keyed by the message's id *and*
/// date: the phone reuses `_id`s, and a new message under an old id must not
/// inherit the star.
@DataClassName('Star')
class Stars extends Table {
  IntColumn get messageId => integer()();
  IntColumn get date => integer()();
  IntColumn get starredAt => integer()();

  @override
  Set<Column<Object>> get primaryKey => {messageId, date};
}

/// Contact name, else the address; "Unknown sender" when there is none.
String senderTitle(String? contactName, String address) {
  final name = contactName ?? address.trim();
  return name.isEmpty ? 'Unknown sender' : name;
}

/// The conversation a message belongs to: its sender, except that senders
/// with no usable address (all keyed [unknownKey]) are kept apart by their
/// phone thread. Must match [_convSql].
String conversationKey(String senderKey, int threadId) =>
    senderKey == unknownKey ? '$unknownKey#$threadId' : senderKey;

/// [conversationKey] in SQL, for the `messages` row aliased [t].
String _convSql(String t) =>
    "CASE WHEN $t.sender_key = '$unknownKey' "
    "THEN $t.sender_key || '#' || $t.thread_id ELSE $t.sender_key END";

/// One row of a tab's conversation list: the conversation's latest message in
/// that tab, cut to a snippet.
class ConversationRow {
  const ConversationRow({
    required this.convKey,
    required this.senderKey,
    required this.threadId,
    required this.address,
    required this.contactName,
    required this.snippet,
    required this.lastDate,
    required this.lastType,
    required this.otpCode,
    required this.unread,
  });

  final String convKey;
  final String senderKey;
  final int threadId;
  final String address;
  final String? contactName;

  /// The first [SiftDb.snippetLength] characters of the latest body.
  final String snippet;
  final int lastDate;

  /// 1 received, 2 sent by me.
  final int lastType;
  final String? otpCode;

  /// Received messages in this tab, unread on the phone and not seen in Sift
  /// SMS.
  final int unread;

  /// Contact name, else the address; "Unknown sender" when there is none.
  String get title => senderTitle(contactName, address);

  /// The phone thread that tells this chat apart when its sender has no
  /// usable address (those all share one key); null for every other sender.
  int? get ownThread => senderKey == unknownKey ? threadId : null;

  @override
  bool operator ==(Object other) =>
      other is ConversationRow &&
      other.convKey == convKey &&
      other.address == address &&
      other.contactName == contactName &&
      other.snippet == snippet &&
      other.lastDate == lastDate &&
      other.lastType == lastType &&
      other.otpCode == otpCode &&
      other.unread == unread;

  @override
  int get hashCode => Object.hash(
    convKey,
    address,
    contactName,
    snippet,
    lastDate,
    lastType,
    otpCode,
    unread,
  );
}

/// One message in a one-row-per-message list — Starred, All — cut to a snippet.
class MessageRow {
  const MessageRow({
    required this.id,
    required this.date,
    required this.senderKey,
    required this.threadId,
    required this.address,
    required this.contactName,
    required this.snippet,
    required this.type,
    required this.starred,
    this.unread = false,
  });

  final int id;
  final int date;
  final String senderKey;
  final int threadId;
  final String address;
  final String? contactName;

  /// The start of the body: [SiftDb.messageSnippetLength] characters in a
  /// list, [SiftDb.searchBodyLength] in a search result.
  final String snippet;

  /// 1 received, 2 sent by me.
  final int type;
  final bool starred;

  /// Received, unread on the phone and not seen here. Only the All tab reads
  /// it ([SiftDb.watchAll]); false elsewhere.
  final bool unread;

  String get title => senderTitle(contactName, address);

  @override
  bool operator ==(Object other) =>
      other is MessageRow &&
      other.id == id &&
      other.date == date &&
      other.senderKey == senderKey &&
      other.threadId == threadId &&
      other.address == address &&
      other.contactName == contactName &&
      other.snippet == snippet &&
      other.type == type &&
      other.starred == starred &&
      other.unread == unread;

  @override
  int get hashCode => Object.hash(
    id,
    date,
    senderKey,
    threadId,
    address,
    contactName,
    snippet,
    type,
    starred,
    unread,
  );
}

/// Unread messages per `SmsCategory.index`, and how many of them came since
/// midnight. A category with none is left out.
typedef UnreadCounts = ({Map<int, int> all, Map<int, int> today});

/// One search hit: the message and how many of the typed words it
/// contains.
class SearchRow {
  const SearchRow({required this.message, required this.matched});

  final MessageRow message;
  final int matched;

  @override
  bool operator ==(Object other) =>
      other is SearchRow &&
      other.message == message &&
      other.matched == matched;

  @override
  int get hashCode => Object.hash(message, matched);
}

/// The words a search looks for: split on spaces, repeats
/// dropped (ignoring case), at most [SiftDb.maxSearchWords], each cut to
/// [SiftDb.maxWordLength] characters (a long paste stays cheap).
List<String> searchWords(String query) {
  final seen = <String>{};
  return [
    for (final raw in query.split(RegExp(r'\s+')))
      if (String.fromCharCodes(raw.runes.take(SiftDb.maxWordLength))
          case final w when w.isNotEmpty && seen.add(w.toLowerCase()))
        w,
  ].take(SiftDb.maxSearchWords).toList();
}

/// Trigram needs three characters; shorter words use a plain LIKE scan.
bool _usesIndex(String word) => word.runes.length >= 3;

/// [word] as one FTS5 phrase: quoted, so `"`, `*`, `-`, `OR`, `NEAR` typed
/// by the user are plain text, never query syntax.
String _ftsPhrase(String word) => '"${word.replaceAll('"', '""')}"';

/// [word] as a LIKE pattern matching it anywhere, `%` `_` `\` taken literally.
String _likeAnywhere(String word) =>
    '%${word.replaceAllMapped(RegExp(r'[%_\\]'), (m) => '\\${m[0]}')}%';

@DriftDatabase(tables: [Messages, Meta, Seen, Stars])
class SiftDb extends _$SiftDb {
  SiftDb(super.e);

  /// The app's database file, `sift.db`, in the app's private storage.
  SiftDb.onDevice() : super(driftDatabase(name: 'sift'));

  /// v1: indexes made by hand in onCreate.
  /// v2: indexes declared with @TableIndex (same names) +
  /// `messages_category_read`.
  /// v3: `messages_sender` → `messages_sender_date`.
  /// v4: `seen` table — "seen in Sift SMS" unread.
  /// v5: `stars` table.
  /// v6: `messages_fts` search index + the triggers that keep it in step.
  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createSearchIndex();
    },
    // Every step must be safe to run twice: Drift doesn't wrap onUpgrade in a
    // transaction and saves the new version only after it, so an upgrade
    // killed half-way runs again on the next start.
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        // v1 already has the four older indexes under the same names.
        await _createIndexIfMissing(messagesCategoryRead);
      }
      if (from < 3) {
        await customStatement('DROP INDEX IF EXISTS messages_sender');
        await _createIndexIfMissing(messagesSenderDate);
      }
      if (from < 4) {
        await m.createTable(seen); // CREATE TABLE IF NOT EXISTS
      }
      if (from < 5) {
        await m.createTable(stars);
      }
      if (from < 6) {
        await _createSearchIndex();
        // Fills the index from every message already stored; one statement,
        // so a kill part-way leaves the old index and the next start redoes it.
        final watch = Stopwatch()..start();
        await customStatement(
          "INSERT INTO messages_fts(messages_fts) VALUES ('rebuild')",
        );
        final took = watch.elapsedMilliseconds;
        // For Storage & sync: how long the build took, for how many.
        final n = await customSelect(
          'SELECT COUNT(*) AS n FROM messages',
        ).getSingle();
        await customStatement(
          'INSERT OR REPLACE INTO meta ("key", "value") VALUES (?, ?)',
          [ftsRebuildKey, '${n.read<int>('n')},$took'],
        );
      }
    },
  );

  /// The search index: an FTS5 table over each message's text,
  /// sender and contact name, matching any part of a word in any script
  /// (trigram). It stores no copy of the text — it reads `messages` — and the
  /// triggers keep it in step with every insert, upsert, re-sort and delete.
  /// Repeatable, like every upgrade step.
  Future<void> _createSearchIndex() async {
    await customStatement(
      'CREATE VIRTUAL TABLE IF NOT EXISTS messages_fts USING fts5('
      "body, address, contact_name, content='messages', content_rowid='id', "
      "tokenize='trigram')",
    );
    const insertNew =
        'INSERT INTO messages_fts(rowid, body, address, contact_name) '
        'VALUES (new.id, new.body, new.address, new.contact_name);';
    const deleteOld =
        'INSERT INTO messages_fts(messages_fts, rowid, body, address, '
        "contact_name) VALUES ('delete', old.id, old.body, old.address, "
        'old.contact_name);';
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS messages_fts_insert AFTER INSERT ON '
      'messages BEGIN $insertNew END',
    );
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS messages_fts_delete AFTER DELETE ON '
      'messages BEGIN $deleteOld END',
    );
    // Read/type updates (every sync) leave the index alone.
    await customStatement(
      'CREATE TRIGGER IF NOT EXISTS messages_fts_update AFTER UPDATE OF '
      'body, address, contact_name ON messages BEGIN $deleteOld $insertNew END',
    );
  }

  /// Drift's generated `CREATE INDEX`, made repeatable.
  Future<void> _createIndexIfMissing(Index index) {
    final sql = index.createStatementsByDialect.values.first;
    assert(sql.startsWith('CREATE INDEX '), sql);
    return customStatement(
      sql.replaceFirst('CREATE INDEX ', 'CREATE INDEX IF NOT EXISTS '),
    );
  }

  /// Inbox and sent messages, newest first — what the list shows.
  Stream<List<Message>> watchVisible() =>
      (select(messages)
            ..where((m) => m.type.isIn(const [1, 2]))
            ..orderBy([(m) => OrderingTerm.desc(m.date)]))
          .watch();

  /// One sender's inbox and sent messages, oldest first — the conversation
  /// screen. Sent rows carry the recipient's key, so both sides meet.
  /// Also messages still sending, failed or queued, so a reply
  /// shows at once with its state.
  /// With [threadId] (a sender with no usable address, which all share one
  /// key) only that phone thread is read.
  Stream<List<Message>> watchConversation(String senderKey, {int? threadId}) =>
      (select(messages)
            ..where(
              (m) =>
                  (threadId == null
                      ? m.senderKey.equals(senderKey)
                      : m.threadId.equals(threadId) &
                            m.senderKey.equals(senderKey)) &
                  m.type.isIn(const [1, 2, 4, 5, 6]),
            )
            ..orderBy([
              (m) => OrderingTerm.asc(m.date),
              (m) => OrderingTerm.asc(m.id),
            ]))
          .watch();

  /// Characters of the latest body a list row carries — never the full body.
  static const snippetLength = 120;

  /// The types the inbox list, All, Starred and search show: received, sent,
  /// and also sending, failed or queued — a chat whose only message failed
  /// must still be findable to retry it. Never drafts.
  static const shownTypes = '(1, 2, 4, 5, 6)';

  /// One row per conversation with messages in [category], newest first, at
  /// most [limit] rows. Ties on date are broken by key so
  /// the order is stable while the list grows a page at a time.
  Stream<List<ConversationRow>> watchConversations(
    int category, {
    required int limit,
  }) =>
      customSelect(
        // The grouping carries no bodies (cost grows with the tab); only the
        // LIMIT rows read their latest message. SQLite fills the bare `m.id`
        // from the row that gave MAX(date).
        'SELECT g.conv, g.last, g.unread, r.sender_key, r.thread_id, '
        'r.address, r.contact_name, r.type, r.otp_code, '
        'substr(r.body, 1, $snippetLength) AS snippet '
        'FROM (SELECT m.conv, MAX(m.date) AS last, m.id AS last_id, '
        'SUM(m.type = 1 AND m.read = 0 AND m.date > COALESCE(s.until_ms, 0)) '
        'AS unread '
        'FROM (SELECT x.id, x.date, x.type, x.read, ${_convSql('x')} AS conv '
        'FROM messages x WHERE x.category = ? AND x.type IN $shownTypes) m '
        'LEFT JOIN seen s ON s.conv_key = m.conv '
        'GROUP BY m.conv ORDER BY last DESC, m.conv ASC LIMIT ?) g '
        'JOIN messages r ON r.id = g.last_id '
        'ORDER BY g.last DESC, g.conv ASC',
        variables: [Variable.withInt(category), Variable.withInt(limit)],
        readsFrom: {messages, seen},
      ).watch().map(
        (rows) => [
          for (final r in rows)
            ConversationRow(
              convKey: r.read<String>('conv'),
              senderKey: r.read<String>('sender_key'),
              threadId: r.read<int>('thread_id'),
              address: r.read<String>('address'),
              contactName: r.readNullable<String>('contact_name'),
              snippet: r.read<String>('snippet'),
              lastDate: r.read<int>('last'),
              lastType: r.read<int>('type'),
              otpCode: r.readNullable<String>('otp_code'),
              unread: r.read<int>('unread'),
            ),
        ],
      );

  /// Received, unread on the phone and not seen here: what the lists, the
  /// tabs' counts and the All tab all mean by unread. For the `messages` row
  /// aliased `m`.
  static final _isUnread =
      'm.type = 1 AND m.read = 0 AND m.date > COALESCE('
      '(SELECT s.until_ms FROM seen s WHERE s.conv_key = ${_convSql('m')}), 0)';

  /// Unread messages per category: the tabs' counts and "3 unread today", today
  /// being from [todayMs] on. [except]: conversations left out, by
  /// [conversationKey].
  Stream<UnreadCounts> watchUnreadCounts({
    required int todayMs,
    Set<String> except = const {},
  }) =>
      customSelect(
        'SELECT m.category, COUNT(*) AS n, SUM(m.date >= ?) AS today '
        'FROM messages m WHERE $_isUnread '
        '${except.isEmpty ? '' : 'AND ${_convSql('m')} NOT IN '
                  '(${List.filled(except.length, '?').join(', ')}) '}'
        'GROUP BY m.category',
        variables: [
          Variable.withInt(todayMs),
          for (final key in except) Variable.withString(key),
        ],
        readsFrom: {messages, seen},
      ).watch().map(
        (rows) => (
          all: {
            for (final r in rows) r.read<int>('category'): r.read<int>('n'),
          },
          today: {
            for (final r in rows)
              if (r.read<int>('today') case final n when n > 0)
                r.read<int>('category'): n,
          },
        ),
      );

  /// Marks a conversation's messages up to [untilMs] as seen. Never moves
  /// the mark back, and writes nothing when it would not move — every write
  /// re-runs the list and count queries.
  Future<void> markSeen(String convKey, int untilMs) => transaction(() async {
    final now = await (select(
      seen,
    )..where((s) => s.convKey.equals(convKey))).getSingleOrNull();
    if (now != null && now.untilMs >= untilMs) return;
    await into(seen).insertOnConflictUpdate(
      SeenCompanion.insert(convKey: convKey, untilMs: untilMs),
    );
  });

  /// Characters of a message the Starred and All tabs carry.
  static const messageSnippetLength = 240;

  /// The [MessageRow] columns of the `messages` row aliased `m`, the body cut
  /// to [snippet] characters.
  static String _messageColumns(int snippet) =>
      'm.id, m.date, m.sender_key, m.thread_id, m.address, m.contact_name, '
      'm.type, substr(m.body, 1, $snippet) AS snippet';

  static const _isStarred =
      'EXISTS (SELECT 1 FROM stars s WHERE s.message_id = m.id '
      'AND s.date = m.date)';

  static MessageRow _messageRow(
    QueryRow r, {
    bool? starred,
    bool unread = false,
  }) => MessageRow(
    id: r.read<int>('id'),
    date: r.read<int>('date'),
    senderKey: r.read<String>('sender_key'),
    threadId: r.read<int>('thread_id'),
    address: r.read<String>('address'),
    contactName: r.readNullable<String>('contact_name'),
    snippet: r.read<String>('snippet'),
    type: r.read<int>('type'),
    starred: starred ?? r.read<bool>('starred'),
    unread: unread,
  );

  /// Starred messages that still exist, newest message first, at most
  /// [limit]. A star whose message is gone (deleted, or its id reused for a
  /// different message) matches nothing here.
  Stream<List<MessageRow>> watchStarred({required int limit}) =>
      customSelect(
        'SELECT ${_messageColumns(messageSnippetLength)} '
        // CROSS JOIN keeps SQLite from scanning every message and probing
        // stars for each: it walks the few stars (~40x).
        'FROM stars s CROSS JOIN messages m '
        'ON m.id = s.message_id AND m.date = s.date '
        'WHERE m.type IN $shownTypes '
        'ORDER BY m.date DESC, m.id DESC LIMIT ?',
        variables: [Variable.withInt(limit)],
        readsFrom: {stars, messages},
      ).watch().map(
        (rows) => [for (final r in rows) _messageRow(r, starred: true)],
      );

  /// Every message of [shownTypes], one row each, newest first, at most
  /// [limit] — the All tab.
  Stream<List<MessageRow>> watchAll({required int limit}) =>
      customSelect(
        'SELECT ${_messageColumns(messageSnippetLength)}, '
        '$_isStarred AS starred, ($_isUnread) AS unread '
        'FROM messages m WHERE m.type IN $shownTypes '
        'ORDER BY m.date DESC, m.id DESC LIMIT ?',
        variables: [Variable.withInt(limit)],
        readsFrom: {messages, stars, seen},
      ).watch().map(
        (rows) => [
          for (final r in rows) _messageRow(r, unread: r.read<bool>('unread')),
        ],
      );

  /// Characters of the body a search result carries — enough to show the
  /// text around a match far into a long message.
  static const searchBodyLength = 2000;

  /// Words of one query that are looked for; the rest are ignored.
  static const maxSearchWords = 8;

  /// Characters of one word that are looked for.
  static const maxWordLength = 64;

  /// Inbox and sent messages containing any of the [query]'s words: in the
  /// text, sender or contact name, any part of a word, any case. Most words
  /// matched first, then newest; at most [limit]. Narrowed to one [category] or
  /// to [starredOnly] when given. Empty for a blank query.
  Stream<List<SearchRow>> watchSearch(
    String query, {
    int? category,
    bool starredOnly = false,
    required int limit,
  }) {
    final words = searchWords(query);
    if (words.isEmpty) return Stream.value(const []);
    // In parentheses: the hits are added up, and `+` binds tighter than IN.
    const ftsHit =
        '(m.id IN (SELECT rowid FROM messages_fts WHERE messages_fts MATCH ?))';
    final hits = <String>[];
    final scoreVars = <Variable<Object>>[];
    for (final w in words) {
      if (_usesIndex(w)) {
        hits.add(ftsHit);
        scoreVars.add(Variable.withString(_ftsPhrase(w)));
      } else {
        hits.add(
          "(m.body LIKE ? ESCAPE '\\' OR m.address LIKE ? ESCAPE '\\' "
          "OR COALESCE(m.contact_name, '') LIKE ? ESCAPE '\\')",
        );
        final like = Variable.withString(_likeAnywhere(w));
        scoreVars.addAll([like, like, like]);
      }
    }
    final where = ['m.type IN $shownTypes'];
    final whereVars = <Variable<Object>>[];
    if (category != null) {
      where.add('m.category = ?');
      whereVars.add(Variable.withInt(category));
    }
    if (starredOnly) where.add(_isStarred);
    if (words.every(_usesIndex)) {
      // Only the index's candidates are read, not every message.
      where.add(ftsHit);
      whereVars.add(Variable.withString(words.map(_ftsPhrase).join(' OR ')));
    }
    return customSelect(
      'SELECT * FROM (SELECT ${_messageColumns(searchBodyLength)}, '
      '$_isStarred AS starred, (${hits.join(' + ')}) AS matched '
      'FROM messages m WHERE ${where.join(' AND ')}) '
      'WHERE matched > 0 ORDER BY matched DESC, date DESC, id DESC LIMIT ?',
      variables: [...scoreVars, ...whereVars, Variable.withInt(limit)],
      readsFrom: {messages, stars},
    ).watch().map(
      (rows) => [
        for (final r in rows)
          SearchRow(message: _messageRow(r), matched: r.read<int>('matched')),
      ],
    );
  }

  /// Ids of the starred messages in one conversation (same filter as
  /// [watchConversation]).
  Stream<Set<int>> watchStarredIds(String senderKey, {int? threadId}) =>
      customSelect(
        'SELECT m.id FROM stars s '
        'JOIN messages m ON m.id = s.message_id AND m.date = s.date '
        'WHERE ${threadId == null ? 'm.sender_key' : 'm.thread_id'} = ?',
        variables: [
          threadId == null
              ? Variable.withString(senderKey)
              : Variable.withInt(threadId),
        ],
        readsFrom: {stars, messages},
      ).watch().map((rows) => {for (final r in rows) r.read<int>('id')});

  /// Stars or unstars [message] (this exact message: id and date).
  Future<void> setStar(Message message, bool starred, {required int now}) =>
      starred
      ? into(stars).insertOnConflictUpdate(
          StarsCompanion.insert(
            messageId: message.id,
            date: message.date,
            starredAt: now,
          ),
        )
      : (delete(stars)..where(
              (s) =>
                  s.messageId.equals(message.id) & s.date.equals(message.date),
            ))
            .go();

  /// Drops stars whose message no longer exists — after a sync deleted or
  /// replaced messages. Returns how many went.
  Future<int> dropOrphanStars() => customUpdate(
    'DELETE FROM stars WHERE NOT EXISTS (SELECT 1 FROM messages m '
    'WHERE m.id = stars.message_id AND m.date = stars.date)',
    updates: {stars},
    updateKind: UpdateKind.delete,
  );

  Future<String?> metaValue(String key) async => (await (select(
    meta,
  )..where((m) => m.key.equals(key))).getSingleOrNull())?.value;

  Future<void> setMeta(String key, String value) => into(
    meta,
  ).insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));

  // ---- A sender's tab, chosen by you ----------------------------

  /// Meta keys of the sender rules: this, then the sender's key. The value is
  /// the `SmsCategory.index` you moved the sender to.
  static const senderTabPrefix = 'sender_tab.';

  /// Every rule: sender key to category.
  Future<Map<String, int>> senderTabs() async {
    final rows = await (select(
      meta,
    )..where((m) => m.key.like('$senderTabPrefix%'))).get();
    return {
      for (final r in rows)
        if (r.key.startsWith(senderTabPrefix))
          r.key.substring(senderTabPrefix.length): ?int.tryParse(r.value),
    };
  }

  /// Sets the rules in [tabs] and removes those that are null, all or nothing.
  /// The messages show in their new tab at once, and are marked to be sorted
  /// again (by the next sync at the latest), which sees to the rest of them.
  Future<void> setSenderTabs(Map<String, int?> tabs) => transaction(() async {
    for (final MapEntry(key: sender, value: category) in tabs.entries) {
      final key = '$senderTabPrefix$sender';
      if (category == null) {
        await (delete(meta)..where((m) => m.key.equals(key))).go();
      } else {
        await setMeta(key, '$category');
      }
      await (update(messages)..where((m) => m.senderKey.equals(sender))).write(
        MessagesCompanion(
          category: Value.absentIfNull(category),
          classifierVersion: const Value(0),
        ),
      );
    }
  });

  /// How many of a sender's shown messages sit in each category, the one with
  /// the latest message first.
  Future<Map<int, int>> tabCountsOf(String senderKey) async {
    final rows = await customSelect(
      'SELECT category, COUNT(*) AS n, MAX(date) AS last FROM messages '
      'WHERE sender_key = ? AND type IN $shownTypes '
      'GROUP BY category ORDER BY last DESC',
      variables: [Variable.withString(senderKey)],
      readsFrom: {messages},
    ).get();
    return {for (final r in rows) r.read<int>('category'): r.read<int>('n')};
  }

  /// A backup's stars and seen marks, all or none. A star already
  /// here stays as it is; of two seen marks the later one counts.
  Future<void> addBackup({
    required List<StarsCompanion> starRows,
    required List<SeenCompanion> seenRows,
  }) => batch((b) {
    b.insertAll(stars, starRows, mode: InsertMode.insertOrIgnore);
    b.insertAll(
      seen,
      seenRows,
      onConflict: DoUpdate.withExcluded(
        ($SeenTable old, $SeenTable excluded) =>
            SeenCompanion.custom(untilMs: excluded.untilMs),
        where: ($SeenTable old, $SeenTable excluded) =>
            old.untilMs.isSmallerThan(excluded.untilMs),
      ),
    );
  });

  /// The `WHERE` part for one conversation: by sender key, or by phone
  /// thread for a sender with no usable address (as [watchConversation]):
  /// only its nameless messages, should a known sender's share the thread
  /// (this also decides what a delete takes).
  static (String, Variable<Object>) _convWhere(
    String senderKey,
    int? threadId,
  ) => threadId == null
      ? ('m.sender_key = ?', Variable.withString(senderKey))
      : (
          "m.sender_key = '$unknownKey' AND m.thread_id = ?",
          Variable.withInt(threadId),
        );

  /// What "Delete chat" removes: every listed message of one
  /// conversation except the starred ones.
  Future<List<MessageKey>> conversationToDelete(
    String senderKey, {
    int? threadId,
  }) async => [
    for (final m in await conversationToDeleteByTab(
      senderKey,
      threadId: threadId,
    ))
      m.key,
  ];

  /// [conversationToDelete] with the category (tab) each message sits in, so
  /// the confirm can say how many go from other tabs.
  Future<List<({MessageKey key, int category})>> conversationToDeleteByTab(
    String senderKey, {
    int? threadId,
  }) async {
    final (where, v) = _convWhere(senderKey, threadId);
    final rows = await customSelect(
      'SELECT m.id, m.date, m.category FROM messages m WHERE $where '
      'AND m.type IN $shownTypes AND NOT $_isStarred',
      variables: [v],
      readsFrom: {messages, stars},
    ).get();
    return [
      for (final r in rows)
        (
          key: (id: r.read<int>('id'), date: r.read<int>('date')),
          category: r.read<int>('category'),
        ),
    ];
  }

  /// Drops deleted messages from Sift SMS's copy at once (the sync would, a
  /// moment later). Only rows whose id **and** date match.
  Future<void> removeMessages(List<MessageKey> keys) => transaction(() async {
    for (final k in keys) {
      await (delete(
        messages,
      )..where((m) => m.id.equals(k.id) & m.date.equals(k.date))).go();
    }
  });

  /// Unread received messages of one conversation, or of a whole tab when
  /// [category] is given — what "Mark read" sends to the phone.
  Future<List<int>> unreadIds({
    String? senderKey,
    int? threadId,
    int? category,
  }) async {
    final String where;
    final Variable<Object> v;
    if (category != null) {
      (where, v) = ('m.category = ?', Variable.withInt(category));
    } else {
      (where, v) = _convWhere(senderKey!, threadId);
    }
    final rows = await customSelect(
      'SELECT m.id FROM messages m WHERE $where AND m.type = 1 AND m.read = 0',
      variables: [v],
      readsFrom: {messages},
    ).get();
    return [for (final r in rows) r.read<int>('id')];
  }

  /// Seen in Sift SMS up to the newest received message — for one conversation,
  /// or every conversation with messages in [category] ("Mark all read").
  /// Never moves a mark back. Clears the unread dots even when Sift SMS isn't
  /// the SMS app and the phone's read flags stay as they are.
  Future<void> markSeenToLatest({
    String? senderKey,
    int? threadId,
    int? category,
  }) {
    final String where;
    final Variable<Object> v;
    if (category != null) {
      (where, v) = ('m.category = ?', Variable.withInt(category));
    } else {
      (where, v) = _convWhere(senderKey!, threadId);
    }
    return customUpdate(
      'INSERT INTO seen (conv_key, until_ms) '
      'SELECT ${_convSql('m')} AS conv, MAX(m.date) FROM messages m '
      'WHERE $where AND m.type = 1 GROUP BY conv '
      'ON CONFLICT (conv_key) DO UPDATE '
      'SET until_ms = MAX(until_ms, excluded.until_ms)',
      variables: [v],
      updates: {seen},
      updateKind: UpdateKind.update,
    );
  }

  /// Received messages with a code Sift SMS found (the Copy chip's OTPs) that
  /// arrived before [beforeMs], starred ones never — with
  /// the body and code, for the strict check the repository makes before
  /// anything is deleted. Newest first.
  Future<List<({MessageRow row, String body, String code})>> oldOtpCandidates({
    required int beforeMs,
  }) async {
    final rows = await customSelect(
      'SELECT ${_messageColumns(messageSnippetLength)}, '
      'm.body AS full_body, m.otp_code FROM messages m '
      'WHERE m.type = 1 AND m.otp_code IS NOT NULL AND m.date < ? '
      'AND NOT $_isStarred ORDER BY m.date DESC, m.id DESC',
      variables: [Variable.withInt(beforeMs)],
      readsFrom: {messages, stars},
    ).get();
    return [
      for (final r in rows)
        (
          row: _messageRow(r, starred: false),
          body: r.read<String>('full_body'),
          code: r.read<String>('otp_code'),
        ),
    ];
  }

  /// The stored messages among [keys] (id **and** date match; a reused id
  /// is not the same message), newest first (the flash list).
  Future<List<MessageRow>> messagesByKeys(List<MessageKey> keys) async {
    // An id may be listed twice (a stale mark, then a reused id): keep both.
    final datesOf = <int, Set<int>>{};
    for (final k in keys) {
      (datesOf[k.id] ??= {}).add(k.date);
    }
    final ids = datesOf.keys.toList();
    final out = <MessageRow>[];
    for (var i = 0; i < ids.length; i += 500) {
      final chunk = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
      final rows = await customSelect(
        'SELECT ${_messageColumns(messageSnippetLength)}, $_isStarred AS starred '
        'FROM messages m WHERE m.id IN (${chunk.map((_) => '?').join(',')})',
        variables: [for (final id in chunk) Variable.withInt(id)],
        readsFrom: {messages, stars},
      ).get();
      for (final r in rows) {
        final row = _messageRow(r);
        if (datesOf[row.id]?.contains(row.date) ?? false) out.add(row);
      }
    }
    out.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.id.compareTo(a.id);
    });
    return out;
  }

  /// Meta key: "count,ms" of the v6 search-index build.
  static const ftsRebuildKey = 'fts_rebuild';

  /// Inbox and sent messages per `SmsCategory.index` (Storage & sync).
  Future<Map<int, int>> countsByCategory() async {
    final rows = await customSelect(
      'SELECT category, COUNT(*) AS n FROM messages WHERE type IN (1, 2) '
      'GROUP BY category',
      readsFrom: {messages},
    ).get();
    return {for (final r in rows) r.read<int>('category'): r.read<int>('n')};
  }

  /// The database's size on disk, in bytes (its pages, not the WAL file).
  Future<int> sizeBytes() async {
    final r = await customSelect(
      'SELECT page_count * page_size AS b '
      'FROM pragma_page_count(), pragma_page_size()',
    ).getSingle();
    return r.read<int>('b');
  }
}

/// What a list row puts before the text of a message of [type]: nothing for
/// one you received, "You: " for one you sent, "Sending: " for one on its
/// way (or queued), "Not sent: " for one that failed.
String outgoingPrefix(int type) => switch (type) {
  1 => '',
  4 || 6 => 'Sending: ',
  5 => 'Not sent: ',
  _ => 'You: ',
};

/// "count,ms" as stored in meta; null when missing or unreadable.
({int count, int ms})? parseCountMs(String? value) {
  final parts = value?.split(',');
  if (parts == null || parts.length != 2) return null;
  final count = int.tryParse(parts[0]);
  final ms = int.tryParse(parts[1]);
  return count == null || ms == null ? null : (count: count, ms: ms);
}
