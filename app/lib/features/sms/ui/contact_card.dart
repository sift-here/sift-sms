import 'package:flutter/material.dart';

import '../data/sms_source.dart' show ContactEntry;
import '../../../shell/look/look.dart';
import '../../../shell/look/parts.dart';

/// The contact and the exact number an SMS goes to: a
/// white card under a chat's bar and under New message's field.
///
/// Saved number: name · number · label, "N more numbers" when the person
/// has others, a call button. Not saved: the number, a note
/// ("Not in contacts" / "Contacts access off") and Add contact.
/// Callbacks left null hide their button.
class ContactCard extends StatelessWidget {
  const ContactCard({
    super.key,
    required this.number,
    required this.entry,
    this.named = true,
    this.unknownNote = 'Not in contacts',
    this.others = const [],
    this.onOtherNumber,
    this.onCall,
    this.onAddContact,
  });

  /// The number this chat or message uses, as shown when it isn't saved.
  final String number;

  /// The saved number behind it; null when it isn't in the contacts.
  final ContactEntry? entry;

  /// False in a chat, whose bar already has the name: the number leads.
  final bool named;

  /// Under an unsaved number: "Not in contacts", "Contacts access off" (an
  /// empty book isn't "not saved"), or "" while still reading — then there is
  /// no Add contact either.
  final String unknownNote;

  /// The same person's other numbers.
  final List<ContactEntry> others;

  final ValueChanged<ContactEntry>? onOtherNumber;
  final VoidCallback? onCall;
  final VoidCallback? onAddContact;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme;
    final e = entry;
    // Saved: the name over its number, or in a chat the number over its
    // label. Not saved: the number over the note; in a chat, whose bar shows
    // the number, the note alone.
    final (lead, detail) = switch ((e, named)) {
      (null, true) => (number, unknownNote),
      (null, false) => (unknownNote.isEmpty ? number : unknownNote, ''),
      (final e?, true) => (
        e.name,
        e.label == null ? e.number : '${e.number} · ${e.label}',
      ),
      (final e?, false) => (e.number, e.label ?? ''),
    };
    final style = TextButton.styleFrom(
      textStyle: text.labelMedium,
      padding: const EdgeInsets.symmetric(horizontal: 8),
    );
    return CardRow(
      key: const ValueKey('contact-card'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
        // The buttons go under the words when they don't fit beside them.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(lead, style: text.titleSmall),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      key: const ValueKey('contact-card-number'),
                      style: TextStyle(color: look.ink2),
                    ),
                ],
              ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (others.isNotEmpty && onOtherNumber != null)
                  TextButton(
                    key: const ValueKey('contact-card-more'),
                    style: style,
                    onPressed: () => _pickOther(context),
                    child: Text(
                      others.length == 1
                          ? '1 more number'
                          : '${others.length} more numbers',
                    ),
                  ),
                if (e == null && unknownNote.isNotEmpty && onAddContact != null)
                  TextButton(
                    key: const ValueKey('contact-card-add'),
                    style: style,
                    onPressed: onAddContact,
                    child: const Text('Add contact'),
                  ),
                if (onCall != null)
                  IconButton(
                    key: const ValueKey('contact-card-call'),
                    tooltip: 'Call',
                    color: look.act,
                    icon: const Icon(Icons.call_outlined),
                    onPressed: onCall,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickOther(BuildContext context) async {
    final picked = await showModalBottomSheet<ContactEntry>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                'Other numbers of ${entry?.name ?? number}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final o in others)
              ListTile(
                key: ValueKey(('other-number', o.key)),
                leading: const Icon(Icons.sms_outlined),
                title: Text(o.number),
                subtitle: o.label == null ? null : Text(o.label!),
                onTap: () => Navigator.of(context).pop(o),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onOtherNumber?.call(picked);
  }
}
