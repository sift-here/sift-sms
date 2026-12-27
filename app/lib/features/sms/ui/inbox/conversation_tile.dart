import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../../../../shell/look/parts.dart';
import '../sender_row.dart';

/// One conversation in a tab: its sender, the latest message, its
/// time, and how many are unread.
class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.row,
    required this.onTap,
    this.onLongPress,
    this.ticked,
  });

  final ConversationRow row;
  final VoidCallback onTap;

  /// Starts picking chats with this one.
  final VoidCallback? onLongPress;

  /// While picking chats: whether this one is ticked, shown as a tick box in
  /// place of the letter. Null when not picking.
  final bool? ticked;

  @override
  Widget build(BuildContext context) => SenderRow(
    contactName: row.contactName,
    senderKey: row.senderKey,
    title: TextSpan(text: row.title),
    text: TextSpan(
      text: '${outgoingPrefix(row.lastType)}${SenderRow.oneLine(row.snippet)}',
    ),
    date: row.lastDate,
    fresh: row.unread > 0,
    end: row.unread > 0 ? CountPill(row.unread, strong: true) : null,
    selected: ticked,
    leading: ticked == null
        ? null
        // As wide as the tile, so the names don't move.
        : SizedBox.square(
            dimension: 40,
            child: Checkbox(value: ticked, onChanged: (_) => onTap()),
          ),
    onTap: onTap,
    onLongPress: onLongPress,
  );
}
