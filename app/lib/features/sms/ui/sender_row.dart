import 'package:flutter/material.dart';
import 'package:sms_classifier/sms_classifier.dart'
    show SenderKind, parseSender, unknownKey;

import '../../../shell/look/look.dart';
import '../../../shell/look/parts.dart';
import '../../../shell/look/when.dart' as times;

/// One row about a sender: tile, name, time, text. The chat list,
/// All, Starred, search and Old OTPs are all made of these.
class SenderRow extends StatelessWidget {
  const SenderRow({
    super.key,
    required this.contactName,
    required this.senderKey,
    required this.title,
    required this.text,
    required this.date,
    this.leading,
    this.fresh = false,
    this.lines = 2,
    this.end,
    this.selected,
    this.onTap,
    this.onLongPress,
  });

  final String? contactName;
  final String senderKey;
  final InlineSpan title;
  final InlineSpan text;

  /// Milliseconds since epoch.
  final int date;

  /// In place of the sender's tile: a tick box while picking chats.
  final Widget? leading;

  /// Unread: a bold name, and the time in teal.
  final bool fresh;

  /// Lines of [text]; null for all of it.
  final int? lines;

  /// After the text: a count, a star.
  final Widget? end;

  /// Ticked or not while picking chats; null otherwise.
  final bool? selected;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  static final _space = RegExp(r'\s+');

  /// A message's start on as few lines as it needs.
  static String oneLine(String body) => body.replaceAll(_space, ' ').trim();

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final theme = Theme.of(context).textTheme;
    final name = Text.rich(
      title,
      maxLines: largeText(context) ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: theme.titleMedium?.copyWith(
        color: look.ink,
        fontWeight: fresh ? FontWeight.w700 : null,
      ),
    );
    final time = Text(
      times.when(date),
      style: TextStyle(
        color: fresh ? look.act : look.ink2,
        fontWeight: fresh ? FontWeight.w700 : null,
      ),
    );
    final row = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading ??
                SenderTile(contactName: contactName, senderKey: senderKey),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The time goes under a name it doesn't fit beside.
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: [name, time],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text.rich(
                          text,
                          maxLines: lines,
                          overflow: lines == null
                              ? null
                              : TextOverflow.ellipsis,
                          style: TextStyle(color: look.ink2),
                        ),
                      ),
                      if (end case final end?) ...[
                        const SizedBox(width: 8),
                        end,
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    // One stop for TalkBack: the name with its tick, its text and its count.
    return MergeSemantics(
      child: Semantics(selected: selected, button: onTap != null, child: row),
    );
  }
}

/// A star after a starred message.
class StarMark extends StatelessWidget {
  const StarMark({super.key});

  @override
  Widget build(BuildContext context) => Icon(
    Icons.star,
    size: 18,
    color: Look.of(context).act,
    semanticLabel: 'Starred',
  );
}

/// A sender: round for a person, a rounded square for a business, lettered by
/// name (AX-HDFCBK-T is H); a person where there is no letter.
class SenderTile extends StatelessWidget {
  const SenderTile({
    super.key,
    required this.contactName,
    required this.senderKey,
  });

  final String? contactName;
  final String senderKey;

  @override
  Widget build(BuildContext context) => LetterTile(
    contactName ?? (senderKey == unknownKey ? '' : senderKey),
    person:
        contactName != null ||
        senderKey == unknownKey ||
        parseSender(senderKey).kind == SenderKind.phone,
  );
}
