import 'package:flutter/material.dart';
import 'package:sms_classifier/sms_classifier.dart'
    show SenderKind, parseSender;

import '../../data/db.dart' show senderTitle;
import '../../data/sms_app.dart' show canReply;
import '../../data/sms_repository.dart';
import '../../data/sms_app.dart' show SmsApp;
import '../../data/sms_source.dart' show ContactBook, ContactEntry;
import '../contact_card.dart';
import '../conversation/conversation_screen.dart';
import '../sender_row.dart' show SenderTile;
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';
import 'reply_bar.dart';

/// A new message: a number or a contact, then the text. After
/// sending, the conversation with that number opens in its place.
class ComposeScreen extends StatefulWidget {
  const ComposeScreen({
    super.key,
    required this.repository,
    this.to = '',
    this.body = '',
  });

  final SmsRepository repository;

  /// Prefilled from an `sms:` link.
  final String to;
  final String body;

  @override
  State<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends State<ComposeScreen> {
  late final _to = TextEditingController(text: widget.to);

  /// Saved numbers with their person and label; empty until read
  /// (or without access).
  ContactBook _book = ContactBook.empty();

  /// Whether [_book] reflects the contacts (access on, the read worked).
  bool _contactsRead = false;

  /// Contacts access is off: a name can't find anyone.
  bool _contactsOff = false;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    try {
      if (!await widget.repository.contactsAllowed()) {
        if (mounted) setState(() => _contactsOff = true);
        return;
      }
      final book = await widget.repository.source.contactBook();
      if (mounted) {
        setState(() {
          _book = book;
          _contactsRead = true;
        });
      }
    } on Object {
      // no contacts: typing a number still works
    }
  }

  List<ContactEntry> _matches() {
    final q = _to.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    return _book.entries
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              (digits.length >= 3 && c.number.contains(digits)),
        )
        .take(8)
        .toList();
  }

  void _opened(int _) {
    final to = _to.text.trim();
    final key = parseSender(to).key;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ConversationScreen(
          repository: widget.repository,
          senderKey: key,
          title: senderTitle(_book.forKey(key)?.name, to),
        ),
      ),
    );
  }

  /// The card under To once a phone number is there: which
  /// number this goes to; another of that person's numbers puts it in To.
  Widget? _card(SmsApp? app) {
    final to = _to.text.trim();
    if (!canReply(to) || parseSender(to).kind != SenderKind.phone) return null;
    final key = parseSender(to).key;
    final entry = _book.forKey(key);
    // Still typing a name or a short number: no card yet.
    if (entry == null && to.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      return null;
    }
    Future<void> hand(Future<void> Function(SmsApp a) act) async {
      if (app == null) return;
      try {
        await act(app);
      } on Object {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No app on the phone can do that')),
          );
        }
      }
    }

    return ContactCard(
      number: to,
      entry: entry,
      unknownNote: _contactsRead ? 'Not in contacts' : 'Contacts access off',
      others: _book.othersOf(key),
      onOtherNumber: (o) => setState(() => _to.text = o.number),
      onCall: app == null ? null : () => hand((a) => a.openDialer(to)),
      onAddContact: app == null ? null : () => hand((a) => a.addContact(to)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.repository.app;
    final card = _card(app);
    final to = _to.text.trim();
    final matches = [
      for (final c in _matches())
        // The one in To is on the card above already.
        if (card == null || c.number != to) c,
    ];
    // A name that finds nobody: say why Send stays grey.
    final nobody =
        matches.isEmpty && RegExp(r'\p{L}', unicode: true).hasMatch(to)
        ? _contactsOff
              ? 'Contacts access is off, so type a number'
              : _contactsRead
              ? 'No number saved under that name'
              : null
        : null;
    return Scaffold(
      appBar: AppBar(title: const Text('New message')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 4, 16, 4),
                  child: Text(
                    'Name or number',
                    style: TextStyle(color: Look.of(context).ink2),
                  ),
                ),
                PillField(
                  fieldKey: const ValueKey('compose-to'),
                  controller: _to,
                  icon: Icons.person_outline,
                  label: 'Name or number',
                  autofocus: widget.to.isEmpty,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                if (card != null) ...[card, const SizedBox(height: 16)],
                if (nobody != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      nobody,
                      style: TextStyle(color: Look.of(context).ink2),
                    ),
                  ),
                WhiteCard(
                  indent: pastTile,
                  children: [
                    for (final c in matches)
                      ContactRow(
                        contact: c,
                        // The number as saved, country code included, never
                        // the 10-digit key.
                        onTap: () => setState(() => _to.text = c.number),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (app != null)
            ReplyBar(
              app: app,
              address: canReply(_to.text) ? _to.text.trim() : null,
              initialText: widget.body,
              autofocus: widget.to.isNotEmpty,
              onSent: _opened,
            ),
        ],
      ),
    );
  }
}

/// A contact's number to pick: one row per number, its label telling them
/// apart.
class ContactRow extends StatelessWidget {
  const ContactRow({super.key, required this.contact, required this.onTap});

  final ContactEntry contact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = contact;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SenderTile(contactName: c.name, senderKey: c.key),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    c.label == null ? c.number : '${c.number} · ${c.label}',
                    style: TextStyle(color: Look.of(context).ink2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
