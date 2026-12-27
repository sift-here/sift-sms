import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../sender_row.dart';

/// One message in a one-row-per-message list (All, Starred, Flash, Old OTPs):
/// sender, the message's first lines, its time, a star when starred. Tapping
/// opens the conversation at it; without [onTap] it only shows.
class MessageTile extends StatelessWidget {
  const MessageTile({super.key, required this.row, this.onTap});

  final MessageRow row;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SenderRow(
    contactName: row.contactName,
    senderKey: row.senderKey,
    title: TextSpan(text: row.title),
    text: TextSpan(
      text: '${outgoingPrefix(row.type)}${SenderRow.oneLine(row.snippet)}',
    ),
    date: row.date,
    fresh: row.unread,
    end: row.starred ? const StarMark() : null,
    onTap: onTap,
  );
}
