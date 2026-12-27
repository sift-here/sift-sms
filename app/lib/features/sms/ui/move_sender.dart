import 'package:flutter/material.dart';

import '../data/sms_repository.dart';
import 'app_name.dart';
import 'delete_undo.dart' show undoWindow;
import 'inbox/inbox_tabs.dart';
import '../../../shell/format.dart';
import '../../../shell/look/look.dart';

/// Moves [senders] to a tab you pick: their old messages, and the
/// ones still to come; or lets Sift SMS sort them again. [who] names them
/// ("AD-ASNPNT", "3 chats"). Says it is done with an Undo, on the app's
/// messenger, so leaving the screen keeps it.
///
/// Null when nothing changed, else the tab to look in: null for several
/// senders sorted again, which may be anywhere.
Future<({InboxTab? tab})?> moveWithUndo(
  BuildContext context, {
  required SmsRepository repository,
  required Set<String> senders,
  required String who,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  try {
    final now = [for (final s in senders) await repository.tabsOf(s)];
    if (!context.mounted) return null;
    // One tab ticked only when everything of theirs is in it.
    final tabs = {
      for (final s in now)
        s.chosen ?? (s.counts.length == 1 ? s.counts.keys.single : null),
    };
    final current = tabs.length == 1 ? tabs.single : null;
    final counts = <int, int>{};
    for (final s in now) {
      s.counts.forEach((c, n) => counts[c] = (counts[c] ?? 0) + n);
    }
    final pick = await showModalBottomSheet<({InboxTab? tab})>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _MoveSheet(
        who: who,
        several: senders.length > 1,
        current: current == null ? null : InboxTab.ofCategory(current),
        spread: current == null && counts.length > 1 ? counts : const {},
        chosen: now.any((s) => s.chosen != null),
      ),
    );
    if (pick == null) return null;
    final category = pick.tab?.category;
    if (category != null && category == current) return null;
    final before = await repository.moveSenders({
      for (final s in senders) s: category,
    });
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            pick.tab == null
                ? '$siftSms sorts $who again'
                : 'Moved $who to ${pick.tab!.label}',
          ),
          duration: undoWindow,
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              try {
                await repository.moveSenders(before);
              } on Object {
                say('Could not undo the move');
              }
            },
          ),
        ),
      );
    if (pick.tab != null || senders.length > 1) return pick;
    final sorted = await repository.tabsOf(senders.single);
    final first = sorted.counts.keys.firstOrNull; // none: all deleted since
    return (tab: first == null ? null : InboxTab.ofCategory(first));
  } on Object {
    say('Could not move. Try again');
    return null;
  }
}

/// "Move AD-ASNPNT to which tab?": the three tabs, today's one ticked, and the
/// way back to the sorting once you have chosen one.
class _MoveSheet extends StatelessWidget {
  const _MoveSheet({
    required this.who,
    required this.several,
    required this.current,
    required this.spread,
    required this.chosen,
  });

  final String who;
  final bool several;
  final InboxTab? current;

  /// Messages per category when they sit in more than one tab, so none is
  /// ticked (one bank can send both its SMS and its offers).
  final Map<int, int> spread;

  /// You chose the tab of at least one of them.
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final style = Theme.of(context).textTheme.bodyLarge!;
    final quiet = TextStyle(color: look.ink2);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Move '),
                    // A sender's name is theirs, not ours: never in the serif.
                    TextSpan(
                      text: who,
                      style: const TextStyle(
                        fontFamily: 'Roboto',
                        fontFamilyFallback: [],
                      ),
                    ),
                    const TextSpan(text: ' to which tab?'),
                  ],
                ),
                style: serif(22, 30).copyWith(color: look.ink),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${several ? 'Their' : 'Its'} messages from now on, and the old '
              'ones. What rings stays the same.',
              style: quiet,
            ),
            if (spread.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Now: ${[for (final MapEntry(key: c, value: n) in spread.entries) '${formatCount(n)} in ${InboxTab.ofCategory(c).label}'].join(', ')}.',
                style: quiet,
              ),
            ],
            const SizedBox(height: 12),
            for (final tab in InboxTab.sorted)
              _Choice(
                key: ValueKey(('move-to', tab)),
                label: tab.label,
                on: tab == current,
                style: style,
                onTap: () => Navigator.of(context).pop((tab: tab)),
              ),
            if (chosen)
              TextButton(
                key: const ValueKey('move-sort'),
                style: TextButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () => Navigator.of(context).pop((tab: null)),
                child: const Text('Let $siftSms sort'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.on,
    required this.style,
    required this.onTap,
  });

  final String label;
  final bool on;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: on ? BorderSide(color: look.act, width: 1.5) : BorderSide.none,
    );
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: on,
      child: Material(
        color: on ? look.tonal : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: style.copyWith(
                        color: look.ink,
                        fontWeight: on ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                  if (on) Icon(Icons.check, color: look.act),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
