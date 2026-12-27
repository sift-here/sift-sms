import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'look.dart';

/// Space at a page's sides, and between its cards.
const double pageSide = 16;

/// Where a row's words start: past a 40 px tile and its margins.
const double pastTile = 72;

const _corner = Radius.circular(12);

/// One row of a white card in a long list, which can't be one widget: the
/// first rounds the top, the last the bottom, a hairline between.
class CardRow extends StatelessWidget {
  const CardRow({
    super.key,
    required this.child,
    this.first = true,
    this.last = true,
    this.selected = false,
    this.indent = pastTile,
    bool? line,
  }) : line = line ?? !first;

  final Widget child;
  final bool first;
  final bool last;

  /// A hairline above; none under the count a card opens with.
  final bool line;

  /// Picked: tonal, and its tick says so too.
  final bool selected;

  /// Where the hairline above starts; 0 for rows without a tile.
  final double indent;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageSide),
      child: Material(
        color: look.card,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.vertical(
          top: first ? _corner : Radius.zero,
          bottom: last ? _corner : Radius.zero,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (line) Divider(indent: indent),
            selected ? Ink(color: look.tonal, child: child) : child,
          ],
        ),
      ),
    );
  }
}

/// A short white card with all its rows, on hairlines.
class WhiteCard extends StatelessWidget {
  const WhiteCard({super.key, required this.children, this.indent = 0});

  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed)
        CardRow(
          first: i == 0,
          last: i == children.length - 1,
          indent: indent,
          child: child,
        ),
    ],
  );
}

/// "Today", "Earlier": a list's header, on the paper.
class GroupLabel extends StatelessWidget {
  const GroupLabel(this.text, {super.key, this.top = false});

  final String text;

  /// The first thing on the page: less room above.
  final bool top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pageSide + 4, top ? 4 : 20, pageSide + 4, 16),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(
          context,
        ).textTheme.titleSmall?.copyWith(color: Look.of(context).act),
      ),
    ),
  );
}

/// "3 unread today": the count large, its words after it, in the serif; with
/// [under], on a line of their own.
class SerifCount extends StatelessWidget {
  const SerifCount(this.count, this.words, {super.key, this.under = false});

  final String count;
  final String words;
  final bool under;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: count, style: serif(48, 56)),
          TextSpan(
            text: '${under ? '\n' : ' '}$words',
            style: serif(22, 28, weight: FontWeight.w500),
          ),
        ],
      ),
      style: TextStyle(color: Look.of(context).ink),
    ),
  );
}

/// A person's round tile, or a business's rounded square, lettered and coloured
/// by [name]; a person's sign where there is no letter.
class LetterTile extends StatelessWidget {
  const LetterTile(this.name, {super.key, this.person = false, this.size = 40});

  final String name;
  final bool person;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.characters.firstWhere(
      (c) => c.toUpperCase() != c.toLowerCase(),
      orElse: () => '',
    );
    final (fill, letter) = Look.of(context).tiles[tileHue(name)];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(size * (person ? 0.5 : 0.3)),
        ),
        child: initial.isEmpty
            ? Icon(Icons.person_outline, size: size * 0.6, color: letter)
            // The tile doesn't grow, so its letter doesn't either.
            : Text(
                initial.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: letter,
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
      ),
    );
  }
}

/// How wide [text] is on one line at the text size in use.
double textWidth(BuildContext context, String text, TextStyle? style) {
  final line = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = line.width;
  line.dispose();
  return width;
}

/// How many, in a pill: white on the tab bar, teal in a row.
class CountPill extends StatelessWidget {
  const CountPill(this.count, {super.key, this.strong = false});

  final int count;
  final bool strong;

  static String label(int count) => count > 99 ? '99+' : '$count';

  static const _least = 23.0;
  static const _side = 6.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme.labelSmall;
    return Container(
      constraints: BoxConstraints(
        minWidth: MediaQuery.textScalerOf(context).scale(_least),
      ),
      padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 1),
      decoration: ShapeDecoration(
        color: strong ? look.act : look.card,
        shape: const StadiumBorder(),
      ),
      child: Text(
        label(count),
        semanticsLabel: '${label(count)} unread',
        textAlign: TextAlign.center,
        style: text?.copyWith(color: strong ? look.onAct : look.ink),
      ),
    );
  }
}

/// A tab's unread count, small, at its icon's corner.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key, this.rim});

  final int count;

  /// A line round it, where it lies over the edge of something.
  final Color? rim;

  static const _style = TextStyle(
    fontSize: 11,
    height: 16 / 11,
    fontWeight: FontWeight.w700,
  );
  static const _side = 4.0;

  static double height(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(11) * 16 / 11;

  static double width(BuildContext context, int count) => math.max(
    height(context),
    textWidth(
          context,
          CountPill.label(count),
          Theme.of(context).textTheme.labelSmall?.merge(_style),
        ) +
        2 * _side,
  );

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Container(
      width: width(context, count),
      height: height(context),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: look.act,
        shape: StadiumBorder(
          side: rim == null
              ? BorderSide.none
              : BorderSide(
                  color: rim!,
                  width: 2,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
        ),
      ),
      child: Text(
        CountPill.label(count),
        maxLines: 1,
        softWrap: false,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.merge(_style).copyWith(color: look.onAct),
      ),
    );
  }
}

/// In [CountBadge]'s place where only that there are some matters.
class CountDot extends StatelessWidget {
  const CountDot({super.key});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 9,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Look.of(context).act,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// A sheet of paper with its corner folded: mint for news, red ([stop]) only
/// when the app can't do its job. One on a screen, at the top.
class Note extends StatelessWidget {
  const Note({
    super.key,
    required this.from,
    required this.children,
    this.time,
    this.stop = false,
  });

  /// Who wrote it: "Note from Sift SMS", with a [time] where one is known.
  final String from;
  final String? time;
  final List<Widget> children;
  final bool stop;

  static const _fold = 28.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ink = stop ? look.stopInk : look.noteInk;
    final text = Theme.of(context).textTheme;
    final button = FilledButton.styleFrom(
      minimumSize: const Size.fromHeight(48),
      backgroundColor: stop ? look.stopAct : look.act,
      foregroundColor: stop ? look.onStopAct : look.onAct,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pageSide),
      child: ClipPath(
        clipper: const _FoldedCorner(_fold),
        child: Material(
          color: stop ? look.stop : look.note,
          child: FilledButtonTheme(
            data: FilledButtonThemeData(
              style: button.merge(Theme.of(context).filledButtonTheme.style),
            ),
            child: Stack(
              children: [
                Positioned(
                  top: 0,
                  right: 0,
                  child: ClipPath(
                    clipper: const _Fold(),
                    child: Container(
                      width: _fold,
                      height: _fold,
                      decoration: BoxDecoration(
                        color: stop ? look.stopFold : look.fold,
                        borderRadius: const BorderRadius.only(
                          bottomLeft: Radius.circular(6),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: DefaultTextStyle.merge(
                    style: text.titleMedium?.copyWith(color: ink),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 24),
                          child: Text.rich(
                            TextSpan(
                              text: from,
                              children: [
                                if (time case final time?)
                                  TextSpan(
                                    text: ' · $time',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                            style: text.titleSmall?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        for (final child in children) ...[
                          const SizedBox(height: 12),
                          child,
                        ],
                      ],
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

/// A red note's title: what is wrong, beside its sign.
class StopTitle extends StatelessWidget {
  const StopTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(Icons.error_outline, size: 30, color: look.stopAct),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(text, style: serif(28, 36).copyWith(color: look.ink)),
          ),
        ),
      ],
    );
  }
}

class _FoldedCorner extends CustomClipper<Path> {
  const _FoldedCorner(this.fold);

  final double fold;

  @override
  Path getClip(Size size) => Path()
    ..moveTo(12, 0)
    ..lineTo(size.width - fold, 0)
    ..lineTo(size.width, fold)
    ..lineTo(size.width, size.height - 12)
    ..arcToPoint(Offset(size.width - 12, size.height), radius: _corner)
    ..lineTo(12, size.height)
    ..arcToPoint(Offset(0, size.height - 12), radius: _corner)
    ..lineTo(0, 12)
    ..arcToPoint(const Offset(12, 0), radius: _corner)
    ..close();

  @override
  bool shouldReclip(_FoldedCorner old) => old.fold != fold;
}

class _Fold extends CustomClipper<Path> {
  const _Fold();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_Fold old) => false;
}

/// The filled button at the thumb, on the paper, with a line over it if any.
class Foot extends StatelessWidget {
  const Foot({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Look.of(context).page,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pageSide, 12, pageSide, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

/// An empty list: a sign, a short serif title, one line, and a button where
/// there is something to do about it.
class EmptyCard extends StatelessWidget {
  const EmptyCard({
    super.key,
    required this.icon,
    required this.title,
    this.line,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? line;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    return CardRow(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          children: [
            Icon(icon, size: 32, color: look.ink2),
            const SizedBox(height: 8),
            Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: serif(22, 30).copyWith(color: look.ink),
              ),
            ),
            if (line case final line?) ...[
              const SizedBox(height: 8),
              Text(
                line,
                textAlign: TextAlign.center,
                style: TextStyle(color: look.ink2),
              ),
            ],
            if (action case final action?) ...[
              const SizedBox(height: 16),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// A page that is only an [EmptyCard].
class EmptyPage extends StatelessWidget {
  const EmptyPage(this.card, {super.key});

  final EmptyCard card;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
    child: card,
  );
}

/// A line of a white list: words left; a state, value or switch right. At
/// large text what is on the right goes under the words.
class SetRow extends StatelessWidget {
  const SetRow({
    super.key,
    required this.title,
    this.line,
    this.trailing,
    this.onTap,
  });

  final String title;
  final String? line;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: text.titleMedium),
        if (line case final line?) ...[
          const SizedBox(height: 2),
          Text(line, style: TextStyle(color: look.ink2)),
        ],
      ],
    );
    final right = trailing;
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: right == null
                ? Align(alignment: Alignment.centerLeft, child: words)
                : largeText(context)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [words, const SizedBox(height: 4), right],
                  )
                : Row(
                    children: [
                      Expanded(child: words),
                      const SizedBox(width: 12),
                      right,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// A white pill to type in: search, and who a new message goes to.
class PillField extends StatelessWidget {
  const PillField({
    super.key,
    required this.controller,
    required this.icon,
    required this.onChanged,
    this.fieldKey,
    this.label,
    this.hint,
    this.autofocus = false,
    this.action,
    this.onSubmitted,
    this.onClear,
    this.sides = pageSide,
  });

  final TextEditingController controller;
  final IconData icon;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  /// What TalkBack calls it, when the words over it say so on screen.
  final String? label;
  final String? hint;
  final bool autofocus;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;

  /// Empties it; the button shows only while there is something to clear.
  final VoidCallback? onClear;
  final double sides;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme.bodyLarge;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sides),
      child: Material(
        color: look.card,
        shape: const StadiumBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: Row(
              children: [
                Icon(icon, color: look.ink2),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    label: label,
                    child: TextField(
                      key: fieldKey,
                      controller: controller,
                      autofocus: autofocus,
                      textInputAction: action,
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      style: text,
                      decoration: InputDecoration(
                        hintText: hint,
                        hintStyle: text?.copyWith(color: look.ink2),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                if (onClear != null && controller.text.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear',
                    icon: Icon(Icons.close, color: look.ink2),
                    onPressed: onClear,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A value on the right of a [SetRow].
class RowValue extends StatelessWidget {
  const RowValue(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.labelMedium?.copyWith(color: Look.of(context).act),
  );
}

/// "On" with a tick, or "Needed" in red with a sign: never colour alone.
class StateMark extends StatelessWidget {
  const StateMark({super.key, required this.on, this.words});

  final bool on;

  /// In place of "On" or "Needed".
  final String? words;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final color = on ? look.act : look.stopAct;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(on ? Icons.check : Icons.error_outline, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          words ?? (on ? 'On' : 'Needed'),
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// A picture of the phone's own page, framed and tagged, so nobody taps it.
class ExamplePicture extends StatelessWidget {
  const ExamplePicture({
    super.key,
    required this.label,
    required this.head,
    required this.rows,
  });

  /// What TalkBack says in place of the picture.
  final String label;
  final String head;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final small = Theme.of(context).textTheme.labelSmall;
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Column(
            children: [
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: look.card,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 2,
                  ),
                  child: Text(
                    'Example',
                    style: small?.copyWith(color: look.ink2),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: look.phone,
                  border: Border.all(color: look.frame, width: 6),
                  borderRadius: BorderRadius.circular(24),
                ),
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    color: look.phoneInk,
                    fontSize: 16,
                    height: 22 / 16,
                    fontWeight: FontWeight.w500,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.arrow_back,
                            size: 16,
                            color: look.phoneInk2,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              head,
                              style: small?.copyWith(color: look.phoneInk2),
                            ),
                          ),
                        ],
                      ),
                      for (final row in rows) ...[
                        const SizedBox(height: 8),
                        row,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A step's number, on the picture and in the list under it.
class StepRing extends StatelessWidget {
  const StepRing(this.number, {super.key, this.stop = false});

  final int number;

  /// On the red note.
  final bool stop;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final size = MediaQuery.textScalerOf(context).scale(24);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: stop ? look.stopInk : look.act,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: stop ? look.stop : look.onAct),
      ),
    );
  }
}

/// What to do on the phone's own page, one numbered line each.
class Steps extends StatelessWidget {
  const Steps(this.steps, {super.key, this.stop = false});

  final List<String> steps;
  final bool stop;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.titleMedium;
    return Column(
      children: [
        for (final (i, step) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 10),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StepRing(i + 1, stop: stop),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      step,
                      style: text?.copyWith(color: Look.of(context).ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
