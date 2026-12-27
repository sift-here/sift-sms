import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../../data/sms_app.dart';
import '../../data/sms_permissions.dart';
import '../../data/sms_repository.dart';
import '../app_name.dart';
import '../compose/compose_screen.dart';
import '../conversation/conversation_screen.dart';
import '../delete_undo.dart';
import '../info/flash_screen.dart';
import '../info/sync_info_screen.dart';
import '../../../../shell/format.dart';
import '../../../../shell/look/look.dart' show largeText, largerText;
import '../../../../shell/look/parts.dart';
import '../../../../shell/look/when.dart' show startOfToday;
import '../move_sender.dart';
import '../search/search_screen.dart';
import '../sms_permissions_screen.dart';
import 'conversation_tile.dart';
import 'inbox_notes.dart';
import 'inbox_tabs.dart';
import 'message_tile.dart';
import 'selection_bar.dart';

/// Messages: one row per conversation in the chosen tab, today's first, and
/// the tabs at the bottom, reopening on the last one used.
/// Also owns asking for SMS access and keeping Sift SMS's copy in step with
/// the phone.
class InboxScreen extends StatefulWidget {
  const InboxScreen({
    super.key,
    required this.repository,
    required this.permissions,
  });

  final SmsRepository repository;
  final SmsPermissions permissions;

  /// Conversations read at a time; the next page loads near the end.
  static const pageSize = 50;

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

enum _Phase { checking, needsAccess, blocked, ready }

class _InboxScreenState extends State<InboxScreen> with WidgetsBindingObserver {
  _Phase _phase = _Phase.checking;

  /// True while a permission dialog is up: the resume that follows it must
  /// not start a second check.
  bool _asking = false;

  bool _syncing = false;
  bool _syncFailed = false;

  /// Sift SMS is the phone's SMS app; null until asked or without one.
  bool? _isDefault;

  /// Whether [_isDefault] was asked: it stays null when Android can't say.
  bool _roleRead = false;

  /// Sift SMS's notification state; null until read or when unreadable.
  SmsNotifState? _notif;

  StreamSubscription<void>? _changes;

  /// Null until the saved tab is read, so the list never flashes Personal
  /// before switching to the tab you left.
  InboxTab? _tab;

  /// Rows the list query asks for; grows by a page near the end.
  int _limit = InboxScreen.pageSize;

  /// The limit a next page is already on its way for (the last row can build
  /// more than once in a frame).
  int? _moreFor;

  /// Made once per (tab, limit): a new query per rebuild would re-read the
  /// tab each time.
  Stream<List<ConversationRow>>? _rows;
  Stream<List<MessageRow>>? _messages;

  /// Unread messages per category, and since midnight of [_countsFrom].
  UnreadCounts _counts = (all: const {}, today: const {});
  StreamSubscription<UnreadCounts>? _countsSub;
  int? _countsFrom;

  /// Messages here, for the note that offers the switch; null until counted.
  int? _total;

  /// What that note says; null until read, so it never flashes.
  SwitchAsk? _switchAsk;

  /// Runs at midnight: "today" starts again while Sift SMS is open.
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.repository.synced.addListener(_onSynced);
    unawaited(_loadTab());
    _check();
  }

  @override
  void dispose() {
    widget.repository.synced.removeListener(_onSynced);
    _changes?.cancel();
    _countsSub?.cancel();
    _midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadTab() async {
    String? saved;
    try {
      saved = await widget.repository.lastTab();
    } on Object {
      saved = null; // unreadable store: the list shows its own error
    }
    if (mounted) setState(() => _tab ??= InboxTab.fromName(saved));
  }

  void _select(InboxTab tab) {
    if (tab == _tab) return;
    setState(() {
      _tab = tab;
      _limit = InboxScreen.pageSize;
      _moreFor = null;
      _rows = null;
      _messages = null;
    });
    unawaited(
      widget.repository.saveLastTab(tab.name).catchError((Object _) {}),
    );
  }

  /// Asks for the next page once the current one is fully on screen.
  void _more(int shown) {
    if (shown < _limit || _moreFor == _limit) return; // no more, or asked
    final at = _moreFor = _limit;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _limit != at) return; // the tab changed meanwhile
      setState(() {
        _limit += InboxScreen.pageSize;
        _rows = null;
        _messages = null;
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _asking) return;
    if (_phase == _Phase.needsAccess || _phase == _Phase.blocked) {
      _check(); // back from system settings
    } else if (_phase == _Phase.ready) {
      _sync(); // changes made while we were away are not observed
      unawaited(_checkDefault()); // switched in Settings meanwhile?
    }
  }

  Future<void> _check() async {
    final access = await widget.permissions.smsStatus();
    // A dialog or the list took over while we waited: that path owns the
    // screen.
    if (!mounted || _asking || _phase == _Phase.ready) return;
    if (access == Access.granted) return _start();
    _show(access);
  }

  void _show(Access access) => setState(
    () => _phase = access == Access.permanentlyDenied
        ? _Phase.blocked
        : _Phase.needsAccess,
  );

  Future<void> _grant() async {
    if (_asking) return;
    _asking = true;
    try {
      final access = await widget.permissions.requestSms();
      if (!mounted) return;
      if (access != Access.granted) return _show(access);
      await widget.permissions.requestContacts();
    } finally {
      _asking = false;
    }
    if (mounted) _start();
  }

  /// The red note's button: App info, every time, as its steps say. Coming back
  /// checks again.
  Future<void> _openAppInfo() async {
    try {
      await widget.permissions.openSettings();
    } on Object {
      if (mounted) _tell('Couldn’t open that setting');
    }
  }

  Future<void> _checkDefault() async {
    final app = widget.repository.app;
    if (app == null) {
      _roleRead = true;
      return;
    }
    try {
      final yes = await app.isDefault();
      if (mounted && yes != _isDefault) setState(() => _isDefault = yes);
      unawaited(_checkSwitchNote(isDefault: yes));
      if (yes && !widget.repository.askedPermissions) {
        widget.repository.askedPermissions = true;
        unawaited(app.ensurePermissions().catchError((Object _) {}));
      }
    } on Object {
      // unknown: no card, no ✎
    }
    if (mounted && !_roleRead) setState(() => _roleRead = true);
    try {
      final state = await app.notificationState();
      if (mounted && state != _notif) setState(() => _notif = state);
    } on Object {
      // unknown: no card
      if (mounted && _notif != null) setState(() => _notif = null);
    }
  }

  /// Sift SMS's notifications, or a channel a new message rings on, are
  /// off. Only read while Sift SMS is the SMS app.
  bool get _quiet {
    final n = _notif;
    return n != null && !ringsOn(n);
  }

  /// What the note that offers the switch says, and how many messages are
  /// here. While Sift SMS is the SMS app a "Not now" is forgotten: if it stops
  /// being that, the note is news again.
  Future<void> _checkSwitchNote({required bool isDefault}) async {
    try {
      final ask = await widget.repository.switchAsk();
      if (isDefault) {
        if (ask != SwitchAsk.again) {
          await widget.repository.setSwitchAsk(SwitchAsk.again);
        }
        if (mounted) _switchAsk = SwitchAsk.again;
        return;
      }
      final info = await widget.repository.syncInfo();
      if (!mounted) return;
      // "All here" is true once a sync got to its end, not after a first read
      // that was cut short.
      final total = info.lastSyncAt == null ? null : info.total;
      setState(() {
        // A "Not now" tapped while this was reading stands.
        if (_switchAsk != SwitchAsk.later) _switchAsk = ask;
        _total = total;
      });
    } on Object {
      // no note
    }
  }

  void _notNow() {
    setState(() => _switchAsk = SwitchAsk.later);
    unawaited(
      widget.repository.setSwitchAsk(SwitchAsk.later).catchError((Object _) {}),
    );
  }

  /// "Turn on" is running: a second tap waits (one dialog at a time).
  bool _turningOn = false;

  /// The red note's button while Android can still ask in a box of its own.
  Future<void> _turnOnNotifications() async {
    final app = widget.repository.app;
    final n = _notif;
    if (app == null || n == null || _turningOn) return;
    _turningOn = true;
    try {
      await turnOnRinging(n, app, widget.permissions);
    } on Object {
      if (mounted) _tell('Couldn’t open that setting');
    } finally {
      _turningOn = false;
    }
    if (mounted) unawaited(_checkDefault());
  }

  void _permissionsScreen() {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => SmsPermissionsScreen(
              permissions: widget.permissions,
              app: widget.repository.app,
              becomeSmsApp: widget.repository.becomeSmsApp,
            ),
          ),
        )
        // Back from Permissions: whatever was granted there shows here too
        // (not only through a dialog's resume).
        .then((_) {
          if (!mounted) return;
          unawaited(_phase == _Phase.ready ? _checkDefault() : _check());
        });
  }

  /// Android's own prompt to make Sift SMS the SMS app.
  Future<void> _makeDefault() async {
    final app = widget.repository.app;
    if (app == null) return;
    try {
      final yes = await widget.repository.becomeSmsApp();
      if (mounted) setState(() => _isDefault = yes);
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Android didn’t offer the switch')),
      );
    }
    // Read the notification state for the new role too.
    if (mounted) unawaited(_checkDefault());
  }

  void _compose() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ComposeScreen(repository: widget.repository),
      ),
    );
  }

  /// Show what the database already has, then bring it up to date.
  void _start() {
    if (_phase == _Phase.ready) return;
    unawaited(_checkDefault());
    _watchCounts();
    setState(() => _phase = _Phase.ready);
    _changes ??= widget.repository.changes.listen((_) {
      // In the background the resume sync covers it — no work while away.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) _sync();
    });
    _sync();
  }

  /// Counts from this morning on; again when the day has changed since.
  void _watchCounts() {
    final now = widget.repository.now();
    _midnight?.cancel();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1, 0, 0, 1).difference(now),
      () {
        _watchCounts();
        setState(() {}); // the rows' groups too
      },
    );
    final from = startOfToday(now);
    if (from == _countsFrom) return;
    _countsFrom = from;
    unawaited(_countsSub?.cancel());
    _countsSub = widget.repository
        .watchUnreadCounts(todayMs: from, except: {..._hiddenConvs})
        .listen(
          (counts) {
            if (mounted) setState(() => _counts = counts);
          },
          onError: (Object _) {}, // the list shows its own error
        );
  }

  /// Chats deleted but inside their Undo window leave the lists and their
  /// counts at once, and come back to both.
  void _hideChats(Set<String> chats, Set<MessageKey> messages, bool hide) {
    if (!mounted) return;
    setState(() {
      if (hide) {
        _hiddenConvs.addAll(chats);
        _hiddenMessages.addAll(messages);
      } else {
        _hiddenConvs.removeAll(chats);
        _hiddenMessages.removeAll(messages);
      }
    });
    _countsFrom = null;
    _watchCounts();
  }

  /// A sync someone else ran (Storage → Refresh) went through: the "couldn't
  /// read" line goes.
  void _onSynced() {
    if (!mounted) return;
    if (_syncFailed) setState(() => _syncFailed = false);
    if (_isDefault == false) unawaited(_checkSwitchNote(isDefault: false));
  }

  Future<void> _sync() async {
    if (!mounted) return;
    _watchCounts();
    setState(() => _syncing = true);
    try {
      await widget.repository.sync();
      if (mounted) setState(() => _syncFailed = false);
      if (_isDefault == false) unawaited(_checkSwitchNote(isDefault: false));
      // Old OTPs, when you turned that on; at most hourly.
      unawaited(widget.repository.clearOldOtpsIfDue());
      unawaited(_checkFlash());
    } on Object {
      if (mounted) setState(() => _syncFailed = true);
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// Whether Sift SMS has kept any flash SMS: the menu offers the list only
  /// then.
  bool _hasFlash = false;

  Future<void> _checkFlash() async {
    try {
      final any = (await widget.repository.flashMessages()).isNotEmpty;
      if (mounted && any != _hasFlash) setState(() => _hasFlash = any);
    } on Object {
      // no list offered
    }
  }

  void _flashList() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FlashScreen(
          repository: widget.repository,
          openMessage: _openMessage,
        ),
      ),
    );
  }

  /// The whole conversation, every message in full; seen once shown.
  Future<void> _open(ConversationRow row) async {
    final movedTo = await Navigator.of(context).push(
      MaterialPageRoute<InboxTab>(
        builder: (_) => ConversationScreen.forRow(widget.repository, row),
      ),
    );
    // Moved from inside the chat: back to the list where it is now.
    if (mounted && movedTo != null) _select(movedTo);
  }

  /// One message's conversation, opened at that message.
  void _openMessage(MessageRow row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen.forMessage(widget.repository, row),
      ),
    );
  }

  /// How many messages, how long the first read took.
  void _storage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SyncInfoScreen(repository: widget.repository),
      ),
    );
  }

  // ---- Mark read, delete chat from the list ---------------------

  /// Chats deleted but still inside their Undo window.
  final Set<String> _hiddenConvs = {};

  /// Their messages, for All, which lists messages: starred ones stay.
  final Set<MessageKey> _hiddenMessages = {};

  Future<void> _markAllRead(int category) async {
    try {
      await widget.repository.markAllRead(category);
    } on Object {
      if (mounted) _tell('Could not mark them read');
    }
  }

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  // ---- Pick several chats ---------------------------------------

  /// The ticked chats by [ConversationRow.convKey]; empty when not picking.
  final _picked = <String, ConversationRow>{};

  bool get _picking => _picked.isNotEmpty;

  /// Held while something is ticked, so Back lets the ticks go and stays here
  /// ([ModuleApp] asks the route before it leaves).
  LocalHistoryEntry? _back;

  /// Delete is collecting what would go, or asking: a second tap waits.
  bool _acting = false;

  /// Ticks a chat, or unticks it; the last one unticked ends the picking.
  void _pick(ConversationRow row) {
    if (_acting) return;
    setState(() {
      if (_picked.remove(row.convKey) == null) _picked[row.convKey] = row;
    });
    _holdBack();
  }

  void _stopPicking() {
    setState(_picked.clear);
    _holdBack();
  }

  void _holdBack() {
    if (!_picking) {
      _back?.remove();
    } else if (_back == null) {
      final back = LocalHistoryEntry(
        impliesAppBarDismissal: false,
        onRemove: () {
          _back = null;
          if (mounted) setState(_picked.clear);
        },
      );
      _back = back;
      ModalRoute.of(context)?.addLocalHistoryEntry(back);
    }
  }

  /// A ticked chat that left the list (its last message here went, or was
  /// sorted elsewhere) is let go: the count and the actions cover only what
  /// you can see.
  void _keepListed(List<ConversationRow> rows) {
    if (!mounted || !_picking) return;
    final listed = {for (final r in rows) r.convKey};
    if (_picked.keys.every(listed.contains)) return;
    setState(() => _picked.removeWhere((key, _) => !listed.contains(key)));
    _holdBack();
  }

  Future<void> _markPickedRead() async {
    final chats = _picked.values.toList();
    _stopPicking();
    try {
      await widget.repository.markChatsRead(chats);
    } on Object {
      if (!mounted) return;
      _tell(
        chats.length == 1
            ? 'Could not mark it read'
            : 'Could not mark them read',
      );
    }
  }

  /// The ticked chats a rule can hold: a sender with no usable address shares
  /// its key with every other such sender.
  List<ConversationRow> get _movable => [
    for (final c in _picked.values)
      if (c.ownThread == null) c,
  ];

  Future<void> _movePicked() async {
    if (_acting) return;
    final chats = _movable;
    setState(() => _acting = true);
    final ({InboxTab? tab})? moved;
    try {
      moved = await moveWithUndo(
        context,
        repository: widget.repository,
        senders: {for (final c in chats) c.senderKey},
        who: chats.length == 1 ? chats.single.title : '${chats.length} chats',
      );
    } finally {
      if (mounted) setState(() => _acting = false);
    }
    if (!mounted || moved == null) return; // closing the sheet keeps the ticks
    _stopPicking();
    if (moved.tab case final tab?) _select(tab);
  }

  Future<void> _deletePicked(int category) async {
    if (_acting) return;
    final chats = _picked.values.toList();
    setState(() => _acting = true);
    try {
      await _askAndDelete(chats, category);
    } on Object {
      if (mounted) _tell('Could not delete. Try again');
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _askAndDelete(List<ConversationRow> chats, int category) async {
    final found = await widget.repository.chatsToDelete(
      chats,
      category: category,
    );
    // Back, or another app's link, ended the picking meanwhile: ask nothing.
    if (!mounted || !_picking) return;
    if (found.keys.isEmpty) {
      _tell('Only starred messages here, nothing to delete');
      return;
    }
    final elsewhere = elsewhereLine({
      for (final t in InboxTab.values) t.label: ?found.elsewhere[t.category],
    });
    final ask = found.chats.length == 1
        ? confirmDeleteChat(
            context,
            found.keys.length,
            found.chats.single.title,
            elsewhere: elsewhere,
          )
        : confirmDeleteChats(
            context,
            count: found.keys.length,
            titles: [for (final c in found.chats) c.title],
            elsewhere: elsewhere,
          );
    if (!await ask || !mounted) return; // Cancel keeps the ticks
    _stopPicking();
    // Fixed here: the ticks are gone by the time Undo or the delete runs.
    final gone = {for (final c in found.chats) c.convKey};
    final messages = found.keys.toSet();
    void show() => _hideChats(gone, messages, false);

    deleteWithUndo(
      messenger: ScaffoldMessenger.of(context),
      repository: widget.repository,
      keys: found.keys,
      label: deletedLabel(found.keys.length),
      hide: () => _hideChats(gone, messages, true),
      unhide: show,
      // Shown again once the list has caught up: what's left (starred
      // messages) or a new SMS from that sender must appear.
      onDone: () => Future<void>.delayed(const Duration(seconds: 1), show),
    );
  }

  /// Search every message.
  void _search() => Navigator.of(
    context,
  ).push(SearchScreen.route(context, widget.repository));

  /// While picking: ✕ and the count.
  AppBar _pickingBar() => AppBar(
    leading: IconButton(
      tooltip: 'Close',
      icon: const Icon(Icons.close),
      onPressed: _stopPicking,
    ),
    title: Text('${_picked.length} selected'),
  );

  /// The inbox's own bar; [tab] is null until the inbox is ready.
  AppBar _inboxBar(InboxTab? tab) => AppBar(
    title: Text(_phase == _Phase.needsAccess ? siftSms : 'Messages'),
    actions: [
      // In every phase, so SMS access can be fixed from here;
      // the rest of the menu needs the inbox.
      PopupMenuButton<void>(
        tooltip: 'More',
        itemBuilder: (_) => [
          if (tab != null) ...[
            if (tab.category case final category?)
              PopupMenuItem<void>(
                onTap: () => _markAllRead(category),
                child: const Text('Mark all read'),
              ),
            if (_hasFlash)
              PopupMenuItem<void>(
                onTap: _flashList,
                child: const Text('Flash messages'),
              ),
          ],
          PopupMenuItem<void>(
            onTap: _permissionsScreen,
            child: const Text('Permissions'),
          ),
          if (tab != null)
            PopupMenuItem<void>(onTap: _storage, child: const Text('Storage')),
        ],
      ),
    ],
  );

  /// Search is offered: there is a list, and no chats are being picked. Not
  /// before Android said whose the SMS are: New message would push it aside
  /// under a finger.
  bool get _canSearch =>
      _phase == _Phase.ready && _tab != null && _roleRead && !_picking;

  /// "New message" too: only the phone's SMS app can send.
  bool get _canWrite => _canSearch && _isDefault == true;

  @override
  Widget build(BuildContext context) {
    final tab = _tab;
    final ready = _phase == _Phase.ready && tab != null;
    return Scaffold(
      appBar: _picking ? _pickingBar() : _inboxBar(ready ? tab : null),
      body: switch (_phase) {
        _Phase.checking => const Center(child: CircularProgressIndicator()),
        _Phase.needsAccess => AskAccess(onAllow: _grant),
        _Phase.blocked => AccessOff(onOpen: _openAppInfo),
        _Phase.ready when tab == null => const Center(
          child: CircularProgressIndicator(),
        ),
        _Phase.ready => ValueListenableBuilder<(int, int)?>(
          valueListenable: widget.repository.progress,
          builder: (context, reading, _) => Column(
            children: [
              SizedBox(
                height: 2,
                child: _syncing && reading == null
                    ? const LinearProgressIndicator(
                        backgroundColor: Colors.transparent,
                      )
                    : null,
              ),
              Expanded(child: _list(tab!, reading)),
            ],
          ),
        ),
      },
      // Never null: a Scaffold spins in what isn't one plain button.
      floatingActionButton: !_canSearch
          ? const SizedBox.shrink()
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 150),
              builder: (_, shown, buttons) =>
                  Opacity(opacity: shown, child: buttons),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  SearchButton(onPressed: _search),
                  if (_canWrite)
                    largerText(context)
                        // In words it would lie over most of a chat's row.
                        ? FloatingActionButton(
                            onPressed: _compose,
                            tooltip: 'New message',
                            child: const Icon(Icons.edit_outlined),
                          )
                        : FloatingActionButton.extended(
                            onPressed: _compose,
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('New message'),
                          ),
                ],
              ),
            ),
      bottomNavigationBar: !ready
          ? null
          : _picking
          ? SelectionBar(
              canMove: _movable.isNotEmpty,
              canDelete: _isDefault == true,
              onMarkRead: _acting ? null : _markPickedRead,
              onMove: _acting ? null : _movePicked,
              onDelete: _acting ? null : () => _deletePicked(tab.category!),
            )
          : InboxTabs(
              selected: tab,
              unread: {
                for (final t in InboxTab.sorted) t: _count(t, _counts.all),
              },
              onSelected: _select,
            ),
    );
  }

  /// [by] category for [tab]: All has every category's, Starred none.
  static int _count(InboxTab tab, Map<int, int> by) => switch (tab) {
    InboxTab.all => by.values.fold(0, (a, b) => a + b),
    InboxTab.starred => 0,
    _ => by[tab.category] ?? 0,
  };

  /// Above the list, at most one: how far the first read is; the switch to
  /// Sift SMS, once the messages are here; or what keeps it from ringing.
  Widget? _note((int, int)? reading) {
    if (reading != null) {
      return ReadingCard(done: reading.$1, total: reading.$2);
    }
    if (_isDefault == false) {
      final ask = _switchAsk;
      final total = _total;
      if (ask == null || total == null) return null;
      return ask == SwitchAsk.later || (total == 0 && ask == SwitchAsk.first)
          ? SwitchLine(onSwitch: _makeDefault)
          : SwitchNote(
              total: total,
              again: ask == SwitchAsk.again,
              onSwitch: _makeDefault,
              onLater: _notNow,
            );
    }
    if (_isDefault == true && _quiet) {
      return QuietNote(
        state: _notif!,
        onTurnOn: _turnOnNotifications,
        onFix: _permissionsScreen,
      );
    }
    return null;
  }

  Widget _list(InboxTab tab, (int, int)? reading) {
    final note = _note(reading);
    final top = [
      if (note != null) ...[
        note,
        if (note is! SwitchLine) const SizedBox(height: 16),
      ],
      if (_syncFailed && reading == null) SyncFailedLine(onRetry: _sync),
    ];
    // One large line on a screen: under a note, or at large text, where it
    // pushed the newest message off, the small label says it.
    final counted = (note == null || note is SwitchLine) && !largeText(context);
    final category = tab.category;
    if (category == null) {
      final starred = tab == InboxTab.starred;
      return _paged<MessageRow>(
        tab,
        _messages ??= starred
            ? widget.repository.watchStarred(limit: _limit)
            : widget.repository.watchAll(limit: _limit),
        top: top,
        empty: starred
            ? const EmptyCard(
                icon: Icons.star_outline,
                title: 'Nothing starred yet',
                line: 'Tap a message, then Star.',
              )
            : _emptyTab(tab, reading),
        hidden: starred
            ? null
            : (row) => _hiddenMessages.contains((id: row.id, date: row.date)),
        counted: counted,
        date: (row) => row.date,
        tile: (row) => MessageTile(
          key: ValueKey(('message', row.id, row.date)),
          row: row,
          onTap: () => _openMessage(row),
        ),
      );
    }
    return _paged<ConversationRow>(
      tab,
      _rows ??= widget.repository
          .watchConversations(category, limit: _limit)
          .map((rows) {
            _keepListed(rows);
            return rows;
          }),
      top: top,
      empty: _emptyTab(tab, reading),
      hidden: (row) => _hiddenConvs.contains(row.convKey),
      counted: counted,
      date: (row) => row.lastDate,
      picked: (row) => _picked.containsKey(row.convKey),
      tile: (row) => ConversationTile(
        key: ValueKey(row.convKey),
        row: row,
        ticked: _picking ? _picked.containsKey(row.convKey) : null,
        onTap: () => _picking ? _pick(row) : unawaited(_open(row)),
        onLongPress: _picking ? null : () => _pick(row),
      ),
    );
  }

  /// What an empty tab says: still reading, the read failed, or none.
  Widget _emptyTab(InboxTab tab, (int, int)? reading) => reading != null
      ? const SizedBox.shrink() // the card above says how far it is
      : _syncing
      ? EmptyCard(icon: tab.icon, title: 'Reading your messages')
      : _syncFailed
      ? const EmptyCard(
          icon: Icons.sync_problem_outlined,
          title: 'Could not read messages',
        )
      : EmptyCard(
          icon: tab.icon,
          title: switch (tab) {
            InboxTab.all => 'No messages',
            InboxTab.promotions => 'No offers',
            _ => 'No ${tab.label.toLowerCase()} messages',
          },
        );

  /// A tab's rows, a page at a time, on white cards: today's, under how many
  /// are unread (when [counted]), then the earlier ones. [top] scrolls with
  /// them; [empty] shows when there are none. A [hidden] row (deleted, inside
  /// its Undo window) is left out.
  Widget _paged<T>(
    InboxTab tab,
    Stream<List<T>> rows, {
    required List<Widget> top,
    required Widget empty,
    required bool counted,
    required int Function(T row) date,
    required Widget Function(T row) tile,
    bool Function(T row)? hidden,
    bool Function(T row)? picked,
  }) {
    return StreamBuilder<List<T>>(
      // A new tab starts empty instead of showing the old tab's rows.
      key: ValueKey(tab),
      stream: rows,
      builder: (context, snap) {
        if (snap.hasError) {
          return const EmptyPage(
            EmptyCard(
              icon: Icons.storage_outlined,
              title: 'Messages can’t be opened',
              line:
                  '$siftSms’s message store could not be opened. Clearing '
                  'storage for $siftSms in the app settings brings them back '
                  'from the phone, without your stars and moved senders.',
            ),
          );
        }
        final read = snap.data;
        if (read == null) return const SizedBox.shrink();
        final shown = hidden == null
            ? read
            : [
                for (final row in read)
                  if (!hidden(row)) row,
              ];
        // Every row read so far is inside its Undo window: go on reading.
        if (shown.isEmpty) _more(read.length);
        final from = startOfToday(widget.repository.now());
        // Starred is one list: what you kept has no "today".
        final grouped = tab != InboxTab.starred;
        final today = grouped
            ? shown.takeWhile((row) => date(row) >= from).length
            : 0;
        final ofToday = _count(tab, _counts.today);
        final unread = counted ? ofToday : 0;
        final entries = <Object>[
          ...top,
          if (shown.isEmpty) empty,
          if (today > 0)
            unread > 0
                ? CardRow(
                    last: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: SerifCount(formatCount(unread), 'unread today'),
                    ),
                  )
                : GroupLabel(
                    ofToday > 0
                        ? 'Today · ${formatCount(ofToday)} unread'
                        : 'Today',
                    top: top.isEmpty,
                  ),
          for (var i = 0; i < today; i++)
            _Entry(
              shown[i],
              first: i == 0 && unread == 0,
              last: i == today - 1,
              line: i > 0,
            ),
          if (grouped && today < shown.length)
            GroupLabel('Earlier', top: top.isEmpty && today == 0),
          for (var i = today; i < shown.length; i++)
            _Entry(
              shown[i],
              first: i == today,
              last: i == shown.length - 1,
              line: i > today,
            ),
        ];
        return ListView.builder(
          // Each tab opens at the top: a saved offset would point past the
          // first page, which is all a re-opened tab has.
          key: ValueKey(('list', tab)),
          padding: EdgeInsets.only(
            top: 4,
            bottom: _canSearch
                ? 32 + MediaQuery.textScalerOf(context).scale(56)
                : 16,
          ),
          itemCount: entries.length,
          itemBuilder: (context, i) {
            final entry = entries[i];
            if (entry is! _Entry<T>) return entry as Widget;
            if (i == entries.length - 1) _more(read.length);
            return CardRow(
              first: entry.first,
              last: entry.last,
              line: entry.line,
              selected: picked?.call(entry.row) ?? false,
              child: tile(entry.row),
            );
          },
        );
      },
    );
  }
}

/// A row and its place in its white card.
class _Entry<T> {
  const _Entry(
    this.row, {
    required this.first,
    required this.last,
    required this.line,
  });

  final T row;
  final bool first;
  final bool last;
  final bool line;
}
