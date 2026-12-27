import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sms_classifier/sms_classifier.dart'
    show SenderKind, isStatedOtp, parseSender, unknownKey;
import 'package:url_launcher/url_launcher.dart';

import '../../../../shell/linkify.dart';
import '../../data/db.dart';
import '../../data/sms_app.dart';
import '../../data/sms_repository.dart';
import '../../data/sms_source.dart' show ContactBook, ContactEntry;
import '../app_name.dart';
import '../compose/compose_screen.dart';
import '../compose/reply_bar.dart';
import '../contact_card.dart';
import '../delete_undo.dart';
import '../inbox/inbox_notes.dart' show SwitchLine;
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';
import '../../../../shell/look/when.dart' as times;
import '../move_sender.dart';

/// Opens a tapped link, number or address in another app. Tests pass a fake.
typedef LinkOpener = Future<bool> Function(Uri uri);

Future<bool> openExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Hands a message's text to Android's share sheet. Tests pass a fake.
typedef TextSharer = Future<void> Function(String text);

Future<void> shareText(String text) async {
  await SharePlus.instance.share(ShareParams(text: text));
}

/// Every message with one sender, oldest at the top, each shown in full. Text
/// can be selected and copied; links and e-mail addresses open in the matching
/// app, a number opens what can be done with it; tapping a message shows Star ·
/// Copy all · Share under it.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.repository,
    required this.senderKey,
    required this.title,
    this.address,
    this.threadId,
    this.anchorId,
    this.openLink = openExternally,
    this.share = shareText,
  });

  /// The conversation behind a list row: its sender — or, for a sender with
  /// no usable address (they all share one key), only its phone thread.
  factory ConversationScreen.forRow(
    SmsRepository repository,
    ConversationRow row, {
    LinkOpener openLink = openExternally,
  }) => ConversationScreen(
    repository: repository,
    senderKey: row.senderKey,
    threadId: row.senderKey == unknownKey ? row.threadId : null,
    title: row.title,
    address: row.address,
    openLink: openLink,
  );

  /// The conversation of one message — starred, in All, a search hit —
  /// opened at that message.
  factory ConversationScreen.forMessage(
    SmsRepository repository,
    MessageRow row,
  ) => ConversationScreen(
    repository: repository,
    senderKey: row.senderKey,
    threadId: row.senderKey == unknownKey ? row.threadId : null,
    title: row.title,
    address: row.address,
    anchorId: row.id,
  );

  final SmsRepository repository;
  final String senderKey;
  final String title;

  /// The number as the messages have it — the contact card's fallback, never
  /// the title, which can be a cached name.
  final String? address;

  /// Set only for the unknown-sender key; see [ConversationScreen.forRow].
  final int? threadId;

  /// Open with this message in view, briefly highlighted, instead of at the
  /// newest one.
  final int? anchorId;
  final LinkOpener openLink;
  final TextSharer share;

  /// How long the message opened at stays highlighted.
  static const highlightFor = Duration(seconds: 2);

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen>
    with WidgetsBindingObserver {
  /// Made once: a new query per rebuild would re-read the thread each time.
  late final Stream<List<Message>> _rows = widget.repository
      .watchConversation(widget.senderKey, threadId: widget.threadId)
      .map((rows) {
        _last = rows;
        final at = _anchorIn(rows);
        // Opened at an older message: the newer ones below are not shown
        // yet, so they stay unread until scrolled to.
        _markSeen(rows, upTo: at < 0 || _reachedEnd ? null : rows[at].date);
        _loadDelivery(rows);
        _loadFlash(rows);
        return rows;
      });

  /// Sift SMS is the phone's SMS app: reply box, ticks, read state.
  bool get _isDefault => _role ?? false;

  /// Null until Android has said.
  bool? _role;

  /// Sent / delivered times of this conversation's sent messages.
  Map<int, DeliveryState> _delivery = const {};

  /// Received messages here that arrived as flash SMS.
  Set<int> _flash = const {};

  /// Id **and** date must match: a reused id is a different message.
  Future<void> _loadFlash(List<Message> rows) async {
    final app = widget.repository.app;
    if (app == null) return;
    try {
      final keys = await app.flashKeys();
      if (!mounted) return;
      final dateOf = {
        for (final m in rows)
          if (m.type == 1) m.id: m.date,
      };
      final ids = {
        for (final k in keys)
          if (dateOf[k.id] == k.date) k.id,
      };
      if (ids.length != _flash.length || !ids.containsAll(_flash)) {
        setState(() => _flash = ids);
      }
    } on Object {
      // no marks: plain messages
    }
  }

  /// Received messages already sent to the phone as read.
  final _readAsked = <int>{};

  Future<void> _loadDefault() async {
    final app = widget.repository.app;
    if (app == null) return;
    try {
      final yes = await app.isDefault();
      if (mounted && yes != _role) setState(() => _role = yes);
    } on Object {
      // unknown: no reply box
    }
    try {
      final sims = await app.sims();
      if (mounted && sims.length > 1) {
        setState(
          // Slot first: two SIMs of one carrier stay apart ("1 Jio", "2 Jio").
          () => _simLabels = {
            for (final s in sims) s.subId: '${s.slot + 1} ${s.label}',
          },
        );
      }
    } on Object {
      // no SIM list: no SIM labels
    }
  }

  /// Carrier name per SIM, shown on each message when the phone has
  /// two. Empty with one SIM or no access.
  Map<int, String> _simLabels = const {};

  /// Opening a conversation reads its messages — on the phone too, now that
  /// Sift SMS may write there. Best effort; 0 changed when not default.
  /// Only what counts as seen: opened at an older message, the newer ones
  /// stay unread until scrolled to.
  void _markRead(List<Message> rows, {int? upTo}) {
    final app = widget.repository.app;
    if (app == null) return;
    final ids = [
      for (final m in rows)
        if (m.type == 1 &&
            !m.read &&
            (upTo == null || m.date <= upTo) &&
            _readAsked.add(m.id))
          m.id,
    ];
    if (ids.isEmpty) return;
    unawaited(app.markRead(ids).then((_) {}, onError: (Object _) {}));
  }

  Future<void> _loadDelivery(List<Message> rows) async {
    final app = widget.repository.app;
    if (app == null) return;
    final sent = {
      for (final m in rows)
        if (m.type == 2) m.id: m.date,
    };
    if (sent.isEmpty) return;
    try {
      final states = await app.deliveryStates(sent.keys.toList());
      if (!mounted) return;
      setState(() {
        _delivery = {
          for (final s in states)
            if (sent[s.id] == s.date) s.id: s,
        };
      });
    } on Object {
      // no times: plain ticks
    }
  }

  Future<void> _retry(Message m) async {
    final sending = widget.repository.resend(m);
    setState(() => _actionsFor = null); // and "Sending…" in Retry's place
    try {
      await sending;
    } on Object {
      if (!mounted) return;
      setState(() {}); // Retry again
      _say('Could not send. Is $siftSms your SMS app?');
    }
  }

  late final Stream<Set<int>> _starred = widget.repository.watchStarredIds(
    widget.senderKey,
    threadId: widget.threadId,
  );

  /// The latest received message already marked seen.
  int _seenUntil = 0;

  /// The message whose action row is open.
  int? _actionsFor;

  /// The message opened at, while it is highlighted.
  late int? _highlight = widget.anchorId;
  Timer? _unhighlight;

  /// Marks the first sliver after the centre of the anchored view.
  final _centerKey = UniqueKey();

  /// Whether the screen is centred on [ConversationScreen.anchorId]. It
  /// starts centred; if the first layout shows the newer messages fit on one
  /// screen (a centred view would leave blank space under the newest), it
  /// switches once to the usual bottom-up list, which then shows the message
  /// opened at and everything after it. Never flipped back,
  /// so a message arriving later does not move the layout under the finger.
  bool _centred = true;
  bool _measured = false;

  /// Scrolls the centred view; read once after its first layout.
  final _centredScroll = ScrollController();

  /// The rows last read, to mark the rest seen once the end is reached.
  List<Message> _last = const [];

  /// The centred view was scrolled to its newest message.
  bool _reachedEnd = false;

  /// Where the message opened at sits in [rows] (oldest first), or -1 when
  /// the screen shows the usual list: no anchor, it is gone, or the newer
  /// messages fit on one screen.
  int _anchorIn(List<Message> rows) {
    final id = widget.anchorId;
    if (id == null || !_centred) return -1;
    return rows.indexWhere((m) => m.id == id);
  }

  /// After the centred view's first layout: nothing to scroll below the
  /// message opened at means the newer messages fit — use the usual list.
  void _measureCentred() {
    if (_measured || !mounted || !_centredScroll.hasClients) return;
    _measured = true;
    final p = _centredScroll.position;
    if (p.maxScrollExtent - p.pixels >= 1) return;
    setState(() => _centred = false);
    _markSeen(_last); // all of them are on screen in the usual list
  }

  /// A centred view scrolled (or laid out) to its newest message has shown
  /// everything: the rest counts as seen.
  bool _onScroll(Notification n) {
    final metrics = switch (n) {
      ScrollNotification(:final metrics, :final depth) when depth == 0 =>
        metrics,
      ScrollMetricsNotification(:final metrics, :final depth) when depth == 0 =>
        metrics,
      _ => null,
    };
    if (metrics != null && !_reachedEnd && metrics.extentAfter < 1) {
      _reachedEnd = true;
      _markSeen(_last);
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadDefault());
    unawaited(_loadContacts());
    WidgetsBinding.instance.addObserver(this);
    if (widget.anchorId != null) {
      _unhighlight = Timer(ConversationScreen.highlightFor, () {
        if (mounted) setState(() => _highlight = null);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unhighlight?.cancel();
    _centredScroll.dispose();
    super.dispose();
  }

  /// Everything shown here counts as read in Sift SMS — also a
  /// message that arrives while the screen is open. With [upTo], only the
  /// messages up to that date.
  void _markSeen(List<Message> rows, {int? upTo}) {
    _markRead(rows, upTo: upTo);
    var until = 0;
    for (final m in rows) {
      if (m.type == 1 && m.date > until && (upTo == null || m.date <= upTo)) {
        until = m.date;
      }
    }
    if (until <= _seenUntil || rows.isEmpty) return;
    _seenUntil = until;
    final key = conversationKey(
      widget.threadId == null ? widget.senderKey : unknownKey,
      widget.threadId ?? 0,
    );
    // Best effort: a failed write only leaves the unread count up.
    unawaited(widget.repository.markSeen(key, until).catchError((Object _) {}));
  }

  void _toggleActions(int id) =>
      setState(() => _actionsFor = _actionsFor == id ? null : id);

  // ---- The contact card ------------------------------------------

  /// A phone number's chat gets the card; a business sender doesn't.
  bool get _isPhoneChat =>
      parseSender(widget.senderKey).kind == SenderKind.phone;

  /// Null until read; the card shows the number alone meanwhile.
  ContactBook? _book;

  /// Whether [_book] reflects the contacts (access on, the read worked).
  bool _contactsRead = false;

  /// Add contact was tapped: read the contacts again when Sift SMS is back.
  bool _reloadOnResume = false;

  Future<void> _loadContacts() async {
    if (!_isPhoneChat) return;
    var book = ContactBook.empty();
    var read = false;
    try {
      if (await widget.repository.contactsAllowed()) {
        book = await widget.repository.source.contactBook();
        read = true;
      }
    } on Object {
      // access off or the read failed: the card says so
    }
    if (mounted) {
      setState(() {
        _book = book;
        _contactsRead = read;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Switched in Android's settings meanwhile: the box or its line.
    unawaited(_loadDefault());
    if (_reloadOnResume) {
      _reloadOnResume = false;
      unawaited(_loadContacts());
    }
  }

  /// The person's other number: its chat, or New message when it has none
  /// yet.
  Future<void> _openOther(ContactEntry other) async {
    final nav = Navigator.of(context);
    final rows = await widget.repository.watchConversation(other.key).first;
    if (!mounted) return;
    unawaited(
      nav.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => rows.isEmpty
              ? ComposeScreen(repository: widget.repository, to: other.number)
              : ConversationScreen(
                  repository: widget.repository,
                  senderKey: other.key,
                  title: senderTitle(
                    other.name.isEmpty ? null : other.name,
                    other.number,
                  ),
                  address: other.number,
                ),
        ),
      ),
    );
  }

  Future<void> _hand(Future<void> Function(SmsApp app) act) async {
    final app = widget.repository.app;
    if (app == null) return;
    try {
      await act(app);
    } on Object {
      if (mounted) _say('No app on the phone can do that');
    }
  }

  Widget? _card() {
    if (!_isPhoneChat) return null;
    // Shown at once (a card arriving late made the list jump),
    // filled in when the contacts are read.
    final book = _book;
    final entry = book?.forKey(widget.senderKey);
    final number = entry?.number ?? widget.address ?? widget.senderKey;
    final app = widget.repository.app;
    return ContactCard(
      number: number,
      entry: entry,
      // The bar above has the name: never the same thing twice.
      named: false,
      unknownNote: book == null
          ? ''
          : _contactsRead
          ? 'Not in contacts'
          : 'Contacts access off',
      others: book?.othersOf(widget.senderKey) ?? const [],
      onOtherNumber: _openOther,
      onCall: app == null ? null : () => _hand((a) => a.openDialer(number)),
      onAddContact: app == null ? null : () => _addContact(number),
    );
  }

  void _addContact(String number) {
    _reloadOnResume = true;
    unawaited(_hand((a) => a.addContact(number)));
  }

  /// A number tapped inside a message: call it, copy it, save it.
  Future<void> _numberSheet(
    String number,
    Uri uri, {
    required bool mine,
  }) async {
    final canHand = widget.repository.app != null;
    final act = await showModalBottomSheet<VoidCallback>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => _NumberSheet(
        from: mine ? 'your' : '${widget.title}’s',
        number: number,
        onCall: canHand
            ? () => _hand((a) => a.openDialer(number))
            : () => _openLink(uri),
        onCopy: () => _copyText(number, 'Number copied'),
        onAddContact: canHand ? () => _addContact(number) : null,
      ),
    );
    if (mounted) act?.call();
  }

  Future<void> _openLink(Uri uri) async {
    final ok = await widget.openLink(uri).catchError((Object _) => false);
    if (!ok && mounted) _say('No app on this phone can open that');
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _star(Message m, bool starred) async {
    setState(() => _actionsFor = null);
    try {
      await widget.repository.setStar(m, !starred);
    } on Object {
      if (mounted) _say('Could not save the star');
    }
  }

  Future<void> _copy(Message m) async {
    setState(() => _actionsFor = null);
    await _copyText(m.body, 'Message copied');
  }

  Future<void> _copyText(String text, String done) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _say(done);
    } on Object {
      if (mounted) _say('Could not copy');
    }
  }

  /// Messages deleted but still inside their Undo window.
  /// By id **and** date: the store reuses ids, and a new message under a
  /// deleted one's id must show.
  final Set<(int, int)> _hidden = {};

  void _deleteKeys(List<MessageKey> keys, String label, {bool leave = false}) {
    final ids = {for (final k in keys) (k.id, k.date)};
    final nav = Navigator.of(context);
    deleteWithUndo(
      messenger: ScaffoldMessenger.of(context),
      repository: widget.repository,
      keys: keys,
      label: label,
      hide: () => setState(() {
        _actionsFor = null;
        _hidden.addAll(ids);
      }),
      unhide: () {
        if (mounted) setState(() => _hidden.removeAll(ids));
      },
    );
    if (leave) nav.maybePop();
  }

  void _delete(Message m) =>
      _deleteKeys([(id: m.id, date: m.date)], deletedLabel(1));

  /// A rule can hold this sender: one with no usable address shares its key
  /// with every other such sender.
  bool get _movable => widget.senderKey != unknownKey;

  /// Moves the sender, then leaves with the tab it went to, so the list it
  /// was opened from can show it there.
  Future<void> _move() async {
    final nav = Navigator.of(context);
    final moved = await moveWithUndo(
      context,
      repository: widget.repository,
      senders: {widget.senderKey},
      who: widget.title,
    );
    // Something of its own opened on top meanwhile (a number's sheet): stay.
    if (!mounted || moved == null) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) nav.pop(moved.tab);
  }

  Future<void> _becomeSmsApp() async {
    try {
      await widget.repository.becomeSmsApp();
    } on Object {
      if (mounted) _say('Android didn’t offer the switch');
    }
    if (mounted) await _loadDefault();
  }

  /// Everything but starred messages, after a confirm.
  Future<void> _deleteChat() async {
    final keys = await widget.repository.conversationToDelete(
      widget.senderKey,
      threadId: widget.threadId,
    );
    if (!mounted) return;
    if (keys.isEmpty) {
      _say('Only starred messages here, nothing to delete');
      return;
    }
    final yes = await confirmDeleteChat(context, keys.length, widget.title);
    if (!yes || !mounted) return;
    _deleteKeys(keys, deletedLabel(keys.length), leave: true);
  }

  Future<void> _share(Message m) async {
    setState(() => _actionsFor = null);
    try {
      await widget.share(m.body);
    } on Object {
      if (mounted) _say('Could not open sharing');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 240 at the usual text size. By a size text has: Android 14 doesn't grow
    // what is large already, so scale(240) stayed 240.
    final roomy = MediaQuery.textScalerOf(context).scale(16) * 15;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, overflow: TextOverflow.ellipsis),
        actions: [
          if (_isDefault || _movable)
            PopupMenuButton<void>(
              key: const ValueKey('chat-menu'),
              tooltip: 'More',
              itemBuilder: (_) => [
                if (_movable)
                  PopupMenuItem<void>(
                    onTap: _move,
                    child: const Text('Move to another tab'),
                  ),
                if (_isDefault)
                  PopupMenuItem<void>(
                    onTap: _deleteChat,
                    child: const Text('Delete chat'),
                  ),
              ],
            ),
        ],
      ),
      body: StreamBuilder<Set<int>>(
        stream: _starred,
        builder: (context, starSnap) => StreamBuilder<List<Message>>(
          stream: _rows,
          builder: (context, snap) {
            final rows = _hidden.isEmpty
                ? snap.data
                : snap.data
                      ?.where((m) => !_hidden.contains((m.id, m.date)))
                      .toList();
            if (rows == null) {
              return const Center(child: CircularProgressIndicator());
            }
            final app = widget.repository.app;
            final last = rows.isEmpty ? null : rows.last;
            final address = last?.address ?? '';
            final reply = app != null && _isDefault && canReply(address);
            // Nowhere to type, and why.
            final toReply = app != null && _role == false && canReply(address);
            final list = rows.isEmpty
                ? const EmptyPage(
                    EmptyCard(
                      icon: Icons.chat_bubble_outline,
                      title: 'No messages from this sender',
                    ),
                  )
                : _list(rows, starSnap.data ?? const {});
            Widget chat({required bool card}) => Column(
              children: [
                if (card) ?_card(),
                Expanded(
                  child: reply || toReply
                      ? list
                      : SafeArea(top: false, bottom: true, child: list),
                ),
                if (reply)
                  ReplyBar(
                    key: const ValueKey('reply-bar'),
                    app: app,
                    address: address,
                    // The SIM this conversation last used.
                    subId: rows.reversed
                        .map((m) => m.subId)
                        .firstWhere((s) => s != null, orElse: () => null),
                  ),
                if (toReply)
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: SwitchLine(
                        text: 'To reply, make $siftSms your SMS app',
                        onSwitch: _becomeSmsApp,
                      ),
                    ),
                  ),
              ],
            );
            return LayoutBuilder(
              // Typing on a small phone in large text, or with the phone
              // sideways: the messages need the card's room.
              builder: (context, box) => chat(card: box.maxHeight >= roomy),
            );
          },
        ),
      ),
    );
  }

  /// The ticks: sending · failed · ✓ sent · ✓✓ delivered.
  _SendState? _sendState(Message m) => switch (m.type) {
    1 => null,
    _ when widget.repository.isResending(m) => _SendState.sending,
    // Still "sending" after 10 minutes (a reboot mid-send): offer Retry.
    4 || 6
        when DateTime.now().millisecondsSinceEpoch - m.date >
            const Duration(minutes: 10).inMilliseconds =>
      _SendState.failed,
    4 || 6 => _SendState.sending,
    5 => _SendState.failed,
    _ =>
      _delivery[m.id]?.deliveredAt != null
          ? _SendState.delivered
          : _SendState.sent,
  };

  /// Under a message, always: "Delivered 11:21 AM", or the time it came.
  String _line(Message m) {
    final d = _delivery[m.id];
    return switch (_sendState(m)) {
      null => times.clock(m.date),
      _SendState.sending => 'Sending…',
      _SendState.failed => 'Not sent',
      _SendState.sent => 'Sent ${times.clock(d?.sentAt ?? m.date)}',
      // Delivered on a later day than its header says: with the day.
      _SendState.delivered =>
        times.day(d!.deliveredAt!) == times.day(m.date)
            ? 'Delivered ${times.clock(d.deliveredAt!)}'
            : 'Delivered ${times.day(d.deliveredAt!)}, '
                  '${times.clock(d.deliveredAt!)}',
    };
  }

  /// Once a message is tapped, what its line doesn't say.
  String? _more(Message m) {
    if (_flash.contains(m.id)) {
      return 'Flash message. $siftSms keeps these quiet, unless one has a '
          'code.';
    }
    if (_sendState(m) != _SendState.delivered) return null;
    return 'Sent ${times.clock(_delivery[m.id]?.sentAt ?? m.date)}';
  }

  Widget _list(List<Message> rows, Set<int> starred) {
    final items = _withDividers(rows, DateTime.now()); // oldest first
    Widget item(_Item it) => switch (it) {
      _Day(:final label, :final key) => _DayDivider(key: key, label: label),
      _Msg(:final message, :final key) => _Bubble(
        key: key,
        message: message,
        sendState: _sendState(message),
        line: _line(message),
        more: _more(message),
        simLabel: _simLabels[message.subId],
        flash: _flash.contains(message.id),
        onRetry: _isDefault ? () => _retry(message) : null,
        starred: starred.contains(message.id),
        highlighted: _highlight == message.id,
        showActions: _actionsFor == message.id,
        openLink: _openLink,
        onNumber: (number, uri) =>
            _numberSheet(number, uri, mine: message.type != 1),
        onCopyCode: (code) => _copyText(code, 'Code copied'),
        onTap: () => _toggleActions(message.id),
        onStar: () => _star(message, starred.contains(message.id)),
        onCopy: () => _copy(message),
        onShare: () => _share(message),
        onDelete: _isDefault ? () => _delete(message) : null,
      ),
    };
    // A new message shifts every index by one; the key lookups let Flutter
    // find each bubble and keep its state (selection, links).
    int? Function(Key) lookup(List<_Item> list) {
      final indexOf = {for (final (i, it) in list.indexed) it.key: i};
      return (key) => indexOf[key];
    }

    final at = _anchorIn(rows) < 0
        ? -1
        : items.indexWhere(
            (it) => it is _Msg && it.message.id == widget.anchorId,
          );
    if (at < 0) {
      // Newest first: the list is reversed so it opens at the bottom, like
      // any chat. Also when the message opened at is gone or is among the
      // newest few (then it is in view here anyway).
      final newestFirst = items.reversed.toList();
      return ListView.builder(
        reverse: true,
        padding: const EdgeInsets.only(bottom: 16),
        itemCount: newestFirst.length,
        findChildIndexCallback: lookup(newestFirst),
        itemBuilder: (context, i) => item(newestFirst[i]),
      );
    }
    // Open at a message: the view is centred on it (with its day label), the
    // older messages grow upwards from there and the newer ones downwards —
    // no need to lay out everything above it to find it.
    final split = at > 0 && items[at - 1] is _Day ? at - 1 : at;
    final older = items.sublist(0, split).reversed.toList(); // nearest first
    final newer = items.sublist(split);
    if (!_measured) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureCentred());
    }
    return NotificationListener<Notification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        controller: _centredScroll,
        center: _centerKey,
        // The message opened at (with its day label) starts at the top. A
        // non-zero anchor would put it lower, but Flutter's reveal offsets
        // ignore the anchor, so scrolling a row into view would miss.
        slivers: [
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => item(older[i]),
              childCount: older.length,
              findChildIndexCallback: lookup(older),
            ),
          ),
          SliverList(
            key: _centerKey,
            delegate: SliverChildBuilderDelegate(
              (context, i) => item(newer[i]),
              childCount: newer.length,
              findChildIndexCallback: lookup(newer),
            ),
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 16)),
        ],
      ),
    );
  }
}

sealed class _Item {
  Key get key;
}

class _Day extends _Item {
  _Day(this.label, DateTime day)
    : key = ValueKey('day ${day.year}-${day.month}-${day.day}');
  final String label;
  @override
  final Key key;
}

class _Msg extends _Item {
  _Msg(this.message) : key = ValueKey(message.id);
  final Message message;
  @override
  final Key key;
}

/// Messages, oldest first, with a day label before each day's first message.
List<_Item> _withDividers(List<Message> rows, DateTime now) {
  final out = <_Item>[];
  DateTime? lastDay;
  for (final m in rows) {
    final t = DateTime.fromMillisecondsSinceEpoch(m.date);
    final day = DateTime(t.year, t.month, t.day);
    if (day != lastDay) {
      out.add(_Day(times.day(m.date, now: now), day));
      lastDay = day;
    }
    out.add(_Msg(m));
  }
  return out;
}

class _DayDivider extends StatelessWidget {
  const _DayDivider({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(pageSide, 12, pageSide, 0),
    child: Semantics(
      header: true,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(color: Look.of(context).ink2),
      ),
    ),
  );
}

/// One message in full, and its action row when open. Stateful to own the
/// tap recognizers of its links and to read a plain tap on the bubble.
enum _SendState { sending, failed, sent, delivered }

class _Bubble extends StatefulWidget {
  const _Bubble({
    super.key,
    required this.message,
    this.sendState,
    required this.line,
    this.more,
    this.onRetry,
    this.simLabel,
    this.flash = false,
    required this.starred,
    required this.highlighted,
    required this.showActions,
    required this.openLink,
    required this.onNumber,
    required this.onCopyCode,
    required this.onTap,
    required this.onStar,
    required this.onCopy,
    required this.onShare,
    this.onDelete,
  });

  final Message message;

  /// Null for a received message.
  final _SendState? sendState;

  /// Its time, or how its sending went, under it.
  final String line;

  /// More about it, shown with the actions.
  final String? more;
  final VoidCallback? onRetry;

  /// The SIM it came in on / went out from, e.g. "Jio"; null with one SIM.
  final String? simLabel;

  /// Arrived as a flash SMS: "Flash" before the time.
  final bool flash;
  final bool starred;
  final bool highlighted;
  final bool showActions;
  final void Function(Uri uri) openLink;

  /// A phone number in the text was tapped.
  final void Function(String number, Uri uri) onNumber;
  final void Function(String code) onCopyCode;
  final VoidCallback onTap;
  final VoidCallback onStar;
  final VoidCallback onCopy;
  final VoidCallback onShare;

  /// Null when Sift SMS isn't the SMS app (only it may delete).
  final VoidCallback? onDelete;

  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  late List<LinkPart> _parts;

  /// One per part; null for plain text. Rebuilt only when the body changes.
  List<TapGestureRecognizer?> _taps = const [];

  /// The pointer of a possible plain tap, where and when it went down.
  int? _pointer;
  Offset _downAt = Offset.zero;

  /// Runs out when the finger has stayed down long enough to be a long
  /// press (text selection) — a timer, not event timestamps, so it is the
  /// same clock the gesture recognizers use.
  Timer? _holding;
  bool _held = false;

  /// A link took this tap.
  bool _innerTap = false;

  /// A tap waiting out the double-tap window before it opens the row: a
  /// double-tap selects a word, and the row appearing between its two taps
  /// would move the bubble and put a button under the second.
  Timer? _pendingTap;
  Offset _lastUpAt = Offset.zero;

  /// This pointer is the second tap of a double-tap.
  bool _secondTap = false;

  @override
  void initState() {
    super.initState();
    _parse();
  }

  @override
  void didUpdateWidget(_Bubble old) {
    super.didUpdateWidget(old);
    if (old.message.body != widget.message.body) _parse();
  }

  @override
  void dispose() {
    _pendingTap?.cancel();
    _holding?.cancel();
    _disposeTaps();
    super.dispose();
  }

  void _parse() {
    _disposeTaps();
    _parts = linkify(widget.message.body);
    _taps = [
      for (final p in _parts)
        p.uri == null ? null : (TapGestureRecognizer()..onTap = () => _open(p)),
    ];
  }

  void _disposeTaps() {
    for (final r in _taps) {
      r?.dispose();
    }
    _taps = const [];
  }

  void _open(LinkPart part) {
    _innerTap = true;
    part.kind == LinkKind.phone
        ? widget.onNumber(part.text, part.uri!)
        : widget.openLink(part.uri!);
  }

  // A plain tap is read from raw pointer events: the text's SelectionArea
  // wins every tap in the gesture arena, so an outer GestureDetector would
  // never hear one (checked in a widget test).
  void _down(PointerDownEvent e) {
    if (_pointer != null) return; // a second finger: not a tap
    _secondTap =
        (_pendingTap?.isActive ?? false) &&
        (e.position - _lastUpAt).distance <= kDoubleTapSlop;
    if (_secondTap) _pendingTap!.cancel(); // a double-tap: select, no row
    _pointer = e.pointer;
    _downAt = e.position;
    _held = false;
    _holding?.cancel();
    _holding = Timer(kLongPressTimeout, () => _held = true);
    _innerTap = false;
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _holding?.cancel();
    final moved = (e.position - _downAt).distance > kTouchSlop;
    if (moved || _held || _secondTap) return; // drag, selection, double-tap
    _lastUpAt = e.position;
    // Links claim the tap in the gesture arena right after
    // this event; only an unclaimed tap, not followed by a second one,
    // opens the action row.
    _pendingTap?.cancel();
    _pendingTap = Timer(kDoubleTapTimeout, () {
      if (mounted && !_innerTap) widget.onTap();
    });
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _holding?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final look = Look.of(context);
    final mine = m.type != 1;
    final linkStyle = TextStyle(
      color: mine || widget.highlighted ? look.actDeep : look.act,
      decoration: TextDecoration.underline,
      decorationColor: mine || widget.highlighted ? look.actDeep : look.act,
    );
    final spans = [
      for (final (i, p) in _parts.indexed)
        _taps[i] == null
            ? TextSpan(text: p.text)
            : TextSpan(text: p.text, style: linkStyle, recognizer: _taps[i]),
    ];

    // Theirs white on the paper, yours tonal; the corner nearest its side is
    // the sharp one. As wide as its text, never wider.
    final bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: widget.highlighted
            ? look.note
            : mine
            ? look.tonal
            : look.card,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(mine ? 16 : 4),
          topRight: Radius.circular(mine ? 4 : 16),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        ),
      ),
      // Drawn over the fill, so opening it moves no word.
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: widget.showActions ? look.act : Colors.transparent,
          width: 1.5,
        ),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(mine ? 16 : 4),
          topRight: Radius.circular(mine ? 4 : 16),
          bottomLeft: const Radius.circular(16),
          bottomRight: const Radius.circular(16),
        ),
      ),
      child: SelectionArea(
        child: Text.rich(
          TextSpan(children: spans),
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: look.ink),
        ),
      ),
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pageSide, 12, pageSide, 0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width - 2 * pageSide) * 0.85,
          ),
          child: Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                onTapHint: 'show actions',
                onTap: widget.onTap,
                child: Listener(
                  onPointerDown: _down,
                  onPointerUp: _up,
                  onPointerCancel: _cancel,
                  child: bubble,
                ),
              ),
              _under(look),
              if (widget.showActions && widget.more != null)
                Text(
                  widget.more!,
                  key: const ValueKey('more-line'),
                  style: TextStyle(color: look.ink2),
                ),
              if (widget.showActions)
                _Actions(
                  starred: widget.starred,
                  onStar: widget.onStar,
                  onCopy: widget.onCopy,
                  onShare: widget.onShare,
                  onDelete: widget.onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The line under a bubble: its code, star, SIM and time, or how the
  /// sending went. "Not sent" has Retry beside it, always.
  Widget _under(Look look) {
    final m = widget.message;
    final state = widget.sendState;
    final failed = state == _SendState.failed;
    final retry =
        failed && widget.onRetry != null && (widget.showActions || _fresh);
    final color = failed ? look.stopAct : look.ink2;
    Widget icon(IconData icon) => Icon(icon, size: 16, color: color);
    final code = m.otpCode;
    final old = code != null && _isOldCode(m, code);
    return Padding(
      padding: EdgeInsets.only(top: failed || code != null ? 0 : 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: m.type == 1 ? WrapAlignment.start : WrapAlignment.end,
        spacing: 6,
        children: [
          if (code != null)
            _CodeChip(
              code: code,
              old: old,
              onTap: () => widget.onCopyCode(code),
            ),
          if (widget.starred)
            Icon(
              Icons.star,
              size: 16,
              color: look.act,
              semanticLabel: 'Starred',
            ),
          if (widget.flash) ...[
            icon(Icons.flash_on),
            Text(
              'Flash ·',
              key: const ValueKey('flash-label'),
              style: TextStyle(color: color),
            ),
          ],
          if (widget.simLabel case final sim?) ...[
            icon(Icons.sim_card_outlined),
            Text('$sim ·', style: TextStyle(color: look.ink2)),
          ],
          if (state != null)
            icon(switch (state) {
              _SendState.sending => Icons.schedule,
              _SendState.failed => Icons.error_outline,
              _SendState.sent => Icons.done,
              _SendState.delivered => Icons.done_all,
            }),
          Text(
            retry
                ? '${widget.line} ·'
                : old
                ? 'Old OTP · ${widget.line}'
                : widget.line,
            style: TextStyle(
              color: color,
              fontWeight: failed ? FontWeight.w700 : null,
            ),
          ),
          if (retry)
            TextButton(
              onPressed: widget.onRetry,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }

  /// Retry shows without a tap for a day; after that it takes one, so that a
  /// stray tap can't send an old message again.
  bool get _fresh =>
      DateTime.now().millisecondsSinceEpoch - widget.message.date <
      const Duration(days: 1).inMilliseconds;

  /// "Old OTP": the message states this is its code (a bank alert's number may
  /// only look like one) and for how long, and that time has passed. A code
  /// with no time stated, such as a delivery's, is never called old.
  static bool _isOldCode(Message m, String code) {
    final valid = m.otpValidMs;
    return valid != null &&
        DateTime.now().millisecondsSinceEpoch > m.date + valid &&
        isStatedOtp(m.body, code);
  }
}

/// The code in a message, a tap copies it: white with an edge while it can
/// still be used, grey once it is [old].
class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.code, required this.old, required this.onTap});

  final String code;
  final bool old;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: old ? BorderSide.none : BorderSide(color: look.edge),
    );
    final ink = old ? look.ink2 : look.ink;
    return Semantics(
      button: true,
      label: 'Copy $code',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          // 48 to tap; the chip itself is as drawn.
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: old ? look.line : look.card,
              shape: shape,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!old) ...[
                    Icon(Icons.copy, size: 18, color: look.act),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    code,
                    style: TextStyle(
                      color: ink,
                      fontSize: 20,
                      height: 28 / 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What to do with a number found in a message. Each button closes the
/// sheet with its action, which then runs on the chat.
class _NumberSheet extends StatelessWidget {
  const _NumberSheet({
    required this.from,
    required this.number,
    required this.onCall,
    required this.onCopy,
    this.onAddContact,
  });

  /// Whose message: "your", "Asha’s".
  final String from;
  final String number;
  final VoidCallback onCall;
  final VoidCallback onCopy;
  final VoidCallback? onAddContact;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    void close(VoidCallback act) => Navigator.of(context).pop(act);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('From $from message', style: TextStyle(color: look.ink2)),
            const SizedBox(height: 12),
            Semantics(
              header: true,
              child: Text(
                number,
                style: TextStyle(
                  color: look.ink,
                  fontSize: 22,
                  height: 30 / 22,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => close(onCall),
                    child: const Text('Call'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => close(onCopy),
                    child: const Text('Copy'),
                  ),
                ),
              ],
            ),
            if (onAddContact case final add?) ...[
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(48, 56)),
                onPressed: () => close(add),
                child: const Text('Add contact'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Star · Copy all · Share under a tapped message.
class _Actions extends StatefulWidget {
  const _Actions({
    required this.starred,
    required this.onStar,
    required this.onCopy,
    required this.onShare,
    this.onDelete,
  });

  final bool starred;
  final VoidCallback onStar;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback? onDelete;

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  /// The buttons take taps only after a moment: the row pushes the bubble
  /// up and takes its place, so a second tap on the bubble (a user who
  /// thought the first missed) would otherwise land on a button.
  bool _armed = false;
  Timer? _arming;

  @override
  void dispose() {
    _arming?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _arming = Timer(kDoubleTapTimeout, () {
      if (mounted) setState(() => _armed = true);
    });
    // A row opened at the screen's edge is scrolled into view: to the nearest
    // offset that shows it whole. Worked out from both reveal offsets, so it
    // holds for the bottom-up list as well as the top-down centred one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final row = context.findRenderObject();
      final position = Scrollable.maybeOf(context)?.position;
      // Never take over a scroll the user has started.
      if (row == null || position == null) return;
      if (position.isScrollingNotifier.value) return;
      final viewport = RenderAbstractViewport.of(row);
      final a = viewport.getOffsetToReveal(row, 0).offset;
      final b = viewport.getOffsetToReveal(row, 1).offset;
      final target = clampDouble(
        clampDouble(position.pixels, math.min(a, b), math.max(a, b)),
        position.minScrollExtent,
        position.maxScrollExtent,
      );
      if ((target - position.pixels).abs() < 0.5) return;
      unawaited(
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final starred = widget.starred;
    return IgnorePointer(
      ignoring: !_armed,
      child: TextButtonTheme(
        data: TextButtonThemeData(
          style: TextButton.styleFrom(
            textStyle: Theme.of(context).textTheme.labelMedium,
          ).merge(Theme.of(context).textButtonTheme.style),
        ),
        child: Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              onPressed: widget.onStar,
              icon: Icon(starred ? Icons.star : Icons.star_outline),
              label: Text(starred ? 'Unstar' : 'Star'),
            ),
            TextButton.icon(
              onPressed: widget.onCopy,
              icon: const Icon(Icons.copy_all),
              label: const Text('Copy all'),
            ),
            TextButton.icon(
              onPressed: widget.onShare,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share'),
            ),
            if (widget.onDelete case final onDelete?)
              TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
              ),
          ],
        ),
      ),
    );
  }
}
