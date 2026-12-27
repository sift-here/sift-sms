import 'package:flutter/material.dart';

import '../../../../shell/look/look.dart';
import 'inbox_tabs.dart';

/// What you can do with the ticked chats, in words, where the tabs
/// are: the tabs step aside while you pick, so no tick is on a tab you can't
/// see. As tall as they are, and its text stops growing where theirs does, so
/// nothing jumps. A null action is off.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.canMove,
    required this.canDelete,
    required this.onMarkRead,
    required this.onMove,
    required this.onDelete,
  });

  /// False when none of the ticked chats has a sender a rule can hold.
  final bool canMove;

  /// Only the phone's SMS app may delete.
  final bool canDelete;
  final VoidCallback? onMarkRead;
  final VoidCallback? onMove;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: InboxTabs.maxText,
    child: Builder(builder: _bar),
  );

  Widget _bar(BuildContext context) {
    final look = Look.of(context);
    Widget action(Key key, IconData icon, String label, VoidCallback? onTap) =>
        Expanded(
          child: TextButton(
            key: key,
            onPressed: onTap,
            style: TextButton.styleFrom(
              minimumSize: Size(48, InboxTabs.height(context)),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: Theme.of(context).textTheme.labelMedium,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 24),
                const SizedBox(height: 4),
                // On one line, so that the bar keeps its height.
                FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              ],
            ),
          ),
        );
    return Material(
      color: look.bar,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
          child: Row(
            children: [
              action(
                const ValueKey('picked-read'),
                Icons.mark_chat_read_outlined,
                'Mark read',
                onMarkRead,
              ),
              if (canMove)
                action(
                  const ValueKey('picked-move'),
                  Icons.drive_file_move_outlined,
                  'Move',
                  onMove,
                ),
              if (canDelete)
                action(
                  const ValueKey('picked-delete'),
                  Icons.delete_outline,
                  'Delete',
                  onDelete,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
