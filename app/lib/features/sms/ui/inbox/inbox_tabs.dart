import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';

/// How the bar shows a tab's unread messages: their count,
/// a dot that says only that there are some, or nothing.
enum TabCount { number, dot, none }

/// The Messages tabs, in their order on the bar.
/// [category] is `SmsCategory.index`; All and Starred have none.
///
/// The names in code are saved as the last tab used, so they stay; people see
/// [label]. "Transactional", not "Money": OTPs and government messages are
/// there too.
enum InboxTab {
  personal('Personal', 0, Icons.person_outline, Icons.person),
  transactions(
    'Transactional',
    1,
    Icons.receipt_long_outlined,
    Icons.receipt_long,
    short: 'Transc.',
  ),
  promotions(
    'Offers',
    2,
    Icons.local_offer_outlined,
    Icons.local_offer,
    count: TabCount.dot,
  ),

  /// Every message one by one, never grouped by sender. Its count
  /// would only repeat the others'.
  all('All', null, Icons.forum_outlined, Icons.forum, count: TabCount.none),
  starred(
    'Starred',
    null,
    Icons.star_outline,
    Icons.star,
    count: TabCount.none,
  );

  const InboxTab(
    this.label,
    this.category,
    this.icon,
    this.openIcon, {
    String? short,
    this.count = TabCount.number,
  }) : short = short ?? label;

  final String label;

  /// Its name on the bar where the names in full don't fit.
  final String short;
  final int? category;

  /// On the bar and on the tab's empty state; filled ([openIcon]) on the bar
  /// while the tab is open.
  final IconData icon, openIcon;
  final TabCount count;

  /// The tabs a sender can be moved to.
  static const sorted = [personal, transactions, promotions];

  /// The saved tab, Personal on first run or for an unknown name.
  static InboxTab fromName(String? name) =>
      values.firstWhere((t) => t.name == name, orElse: () => InboxTab.personal);

  static InboxTab ofCategory(int category) =>
      sorted.firstWhere((t) => t.category == category);
}

/// The bar at the bottom: five tabs on one line, each an icon over
/// its small name, the open one filled in. The icon is over the middle of the
/// name with a count or without, and every count starts at the same corner of
/// its icon, so nothing moves when one comes or goes.
///
/// The tabs are equally wide, with the names in full where the longest has room
/// and the short ones where it doesn't; on a small phone with large
/// text each is as wide as its name and an equal share of what is left. Their
/// text stops growing at 1.3, as Android's own bars do.
///
/// In search the same bar is the filter, with the box [under] it.
class InboxTabs extends StatelessWidget {
  const InboxTabs({
    super.key,
    required this.selected,
    required this.unread,
    required this.onSelected,
    this.under,
  });

  final InboxTab selected;

  /// Unread messages per tab; a tab with none is left out or 0.
  final Map<InboxTab, int> unread;
  final ValueChanged<InboxTab> onSelected;

  /// In the bar, below the tabs.
  final Widget? under;

  /// A tab is at least this wide, for a finger.
  static const _least = 48.0;

  static const maxText = 1.3;

  /// Of the tabs, without the bar's own padding. SelectionBar takes their place
  /// at the same height. In a context with the text held at [maxText].
  static double height(BuildContext context) =>
      2 * _Tab.pad + _Tab.shape.height + _Tab.gap + _Tab.nameHeight(context);

  @override
  Widget build(BuildContext context) => Material(
    color: Look.of(context).bar,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: maxText,
              child: LayoutBuilder(
                // Drawn from the right: on a narrow phone "99+" reaches over
                // the next tab, and lies on its shape, not under it.
                builder: (context, box) => Row(
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (:tab, :name, :width, :room) in _tabs(
                      context,
                      box.maxWidth,
                    ).reversed)
                      SizedBox(
                        width: width,
                        child: _Tab(
                          key: ValueKey(tab),
                          tab: tab,
                          name: name,
                          width: width,
                          room: room,
                          open: tab == selected,
                          unread: unread[tab] ?? 0,
                          onTap: () => onSelected(tab),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ?under,
          ],
        ),
      ),
    ),
  );

  static List<({InboxTab tab, String name, double width, double room})> _tabs(
    BuildContext context,
    double room,
  ) {
    const tabs = InboxTab.values;
    final style = _Tab.nameStyle(context);
    final each = room / tabs.length;
    double wide(String name) => textWidth(context, name, style);
    for (final name in [(InboxTab t) => t.label, (InboxTab t) => t.short]) {
      final w = [for (final t in tabs) wide(name(t))];
      // A long name may reach over its short neighbours' room, not to them.
      final clear = [
        for (var i = 1; i < w.length; i++) (w[i - 1] + w[i]) / 2 + 6 <= each,
      ];
      if (w.first <= each && w.last <= each && !clear.contains(false)) {
        return [
          for (final (i, t) in tabs.indexed)
            (tab: t, name: name(t), width: each, room: w[i]),
        ];
      }
    }
    final need = [for (final t in tabs) math.max(_least, wide(t.short) + 4)];
    final left = room - need.fold(0.0, (a, b) => a + b);
    return [
      for (final (i, t) in tabs.indexed)
        // Narrower than any phone: the names shrink ([_Tab]).
        if (left < 0)
          (tab: t, name: t.short, width: each, room: each - 2)
        else
          (
            tab: t,
            name: t.short,
            width: need[i] + left / tabs.length,
            room: need[i],
          ),
    ];
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    super.key,
    required this.tab,
    required this.name,
    required this.width,
    required this.room,
    required this.open,
    required this.unread,
    required this.onTap,
  });

  final InboxTab tab;

  /// As drawn; read aloud in full.
  final String name;
  final double width;

  /// For the name, which shrinks to it; it may be wider than the tab.
  final double room;
  final bool open;
  final int unread;
  final VoidCallback onTap;

  /// The shape round the open tab's icon, at its widest: it stays clear of the
  /// tab's sides, so that a "99+" beside it has room.
  static const shape = Size(72, 32);

  /// Above and below, and between the shape and the name.
  static const pad = 2.0, gap = 4.0;

  /// The name's line, whole as text is laid out; a shrunk name keeps it.
  static double nameHeight(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(12) * 16 / 12).ceilToDouble();

  /// From the middle of the icon to where a count starts: the icon's edge.
  static const _corner = 9.0;

  /// The open tab's name; the others' are no wider.
  static TextStyle nameStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .labelMedium!
      .copyWith(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final wide = math.min(shape.width, width - 8);
    final ink = open ? look.onOpen : look.ink2;
    final counted = unread > 0 && tab.count != TabCount.none;
    return Semantics(
      button: true,
      selected: open,
      // The dot too says how many.
      label: counted
          ? '${tab.label}, ${CountPill.label(unread)} unread'
          : tab.label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: pad),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: wide,
                  height: shape.height,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      if (open)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              color: look.open,
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ),
                      Icon(
                        open ? tab.openIcon : tab.icon,
                        size: 24,
                        color: ink,
                      ),
                      if (counted && tab.count == TabCount.dot)
                        Positioned(
                          left: wide / 2 + _corner + 2,
                          top: 3,
                          child: const CountDot(),
                        )
                      else if (counted)
                        Positioned(
                          left: wide / 2 + _corner,
                          top: -2,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.15,
                            child: CountBadge(
                              unread,
                              // It lies over the shape's edge.
                              rim: open ? look.open : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: gap),
                SizedBox(
                  height: nameHeight(context),
                  child: OverflowBox(
                    maxWidth: room,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        maxLines: 1,
                        softWrap: false,
                        style: nameStyle(context).copyWith(
                          color: open ? look.ink : look.ink2,
                          fontWeight: open ? null : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
