import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/db.dart';
import '../../data/sms_repository.dart';
import '../app_name.dart';
import '../conversation/conversation_screen.dart';
import '../inbox/inbox_tabs.dart';
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';
import 'search_tile.dart';

/// Search every message: results with the matches bolded, most words
/// matched first, then newest. Tapping one opens its conversation there.
///
/// All of it is by the thumb: [SearchButton] stretches into the box
/// at the bottom, on the keyboard, and the inbox's own tab bar, moved up to
/// make room, narrows the search to one tab.
class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.repository,
    this.debounce = const Duration(milliseconds: 250),
  });

  final SmsRepository repository;

  /// How long typing must pause before the query runs.
  final Duration debounce;

  /// Results read at a time; the next page loads near the end.
  static const pageSize = 50;

  /// Opens over the inbox, which fades while the button becomes the box. At
  /// once where the phone's animations are off.
  static Route<void> route(BuildContext context, SmsRepository repository) {
    final still = MediaQuery.disableAnimationsOf(context);
    Duration ms(int n) => still ? Duration.zero : Duration(milliseconds: n);
    return PageRouteBuilder<void>(
      transitionDuration: ms(300),
      reverseTransitionDuration: ms(250),
      pageBuilder: (_, _, _) => SearchScreen(repository: repository),
    );
  }

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _field = TextEditingController();
  Timer? _wait;

  /// The query being shown (the field, once typing paused).
  String _query = '';
  InboxTab _filter = InboxTab.all;
  int _limit = SearchScreen.pageSize;
  int? _moreFor;

  /// Made once per (query, filter, limit): a new query per rebuild would
  /// search again each time.
  Stream<List<SearchRow>>? _results;

  @override
  void dispose() {
    _wait?.cancel();
    _opening?.dispose();
    _field.dispose();
    super.dispose();
  }

  void _typed(String text) {
    setState(() {}); // the clear button
    _wait?.cancel();
    _wait = Timer(widget.debounce, () => _run(text));
  }

  void _run(String text) {
    if (!mounted || text == _query) return;
    setState(() {
      _query = text;
      _reset();
    });
  }

  void _clear() {
    _wait?.cancel();
    _field.clear();
    setState(() {
      _query = '';
      _reset();
    });
  }

  void _narrow(InboxTab tab) {
    if (tab == _filter) return;
    setState(() {
      _filter = tab;
      _reset();
    });
  }

  void _reset() {
    _limit = SearchScreen.pageSize;
    _moreFor = null;
    _results = null;
  }

  void _more(int shown) {
    if (shown < _limit || _moreFor == _limit) return;
    final at = _moreFor = _limit;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _limit != at) return;
      setState(() {
        _limit += SearchScreen.pageSize;
        _results = null;
      });
    });
  }

  void _open(SearchRow row) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ConversationScreen.forMessage(widget.repository, row.message),
      ),
    );
  }

  /// The page's own way in and out, bent like the box's.
  CurvedAnimation? _opening;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    if (_opening?.parent == route) return;
    _opening?.dispose();
    _opening = CurvedAnimation(
      parent: route,
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.fastOutSlowIn.flipped,
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final opening = _opening!;
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // A phone on its side, or a small one with large text, typing: the room is
    // the box's and the results', which grow with the text. The tabs are back
    // when the keyboard goes.
    final text = MediaQuery.textScalerOf(context).scale(16) / 16;
    final noTabs = keyboard > 0 && size.height - keyboard < 100 + 180 * text;
    // The bar is under the Scaffold, not in it: "Deleted · Undo" from the
    // screen before would lie over the box.
    final results = MediaQuery(
      data: MediaQuery.of(
        context,
      ).removePadding(removeBottom: true).removeViewInsets(removeBottom: true),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(child: _body(noTabs: noTabs)),
      ),
    );
    // No top bar here to do it.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      child: AnimatedBuilder(
        animation: opening,
        child: results,
        builder: (context, results) {
          final open = opening.value;
          return ColoredBox(
            // First the inbox goes, then this comes: never one over the other.
            color: look.page.withValues(alpha: math.min(1, 2 * open)),
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboard),
              child: Column(
                children: [
                  Expanded(
                    child: Opacity(
                      opacity: math.max(0, 2 * open - 1),
                      child: results,
                    ),
                  ),
                  // On the keyboard it has no bar to become as it closes.
                  Opacity(
                    opacity:
                        keyboard > 0 &&
                            opening.status == AnimationStatus.reverse
                        ? open
                        : 1,
                    child: noTabs ? _bareBar(open) : _bar(open),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The inbox's bar, grown by the box.
  Widget _bar(double open) => InboxTabs(
    selected: _filter,
    unread: const {},
    onSelected: _narrow,
    under: ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: open,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: _box(open),
        ),
      ),
    ),
  );

  Widget _bareBar(double open) => Material(
    color: Look.of(context).bar,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: _box(open),
    ),
  );

  /// The way back and the field. While it opens and closes the button on its
  /// way to it ([_Stretch]) is seen in its place; it takes the typing already.
  /// Its text stops growing where [_Stretch]'s does.
  Widget _box(double open) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.5,
    child: Row(
      key: _boxKey,
      children: [
        const BackButton(),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: _FlyingBox(text: _field, child: const SizedBox.expand()),
              ),
              Opacity(
                opacity: open == 1 ? 1 : 0,
                alwaysIncludeSemantics: true,
                child: PillField(
                  fieldKey: const ValueKey('search-field'),
                  controller: _field,
                  icon: Icons.search,
                  hint: 'Search messages',
                  autofocus: true,
                  action: TextInputAction.search,
                  onChanged: _typed,
                  onSubmitted: (text) {
                    _wait?.cancel();
                    _run(text);
                  },
                  onClear: _clear,
                  sides: 0,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
      ],
    ),
  );

  /// The field keeps its focus, and the button its way, when the tabs come or
  /// go.
  final _boxKey = GlobalKey();

  Widget _page(Widget card) => ListView(
    padding: const EdgeInsets.symmetric(vertical: 16),
    children: [card],
  );

  /// With [noTabs] the page says itself what the search is narrowed to.
  Widget _body({required bool noTabs}) {
    final words = searchWords(_query);
    if (words.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(pageSide + 4),
          child: Text(
            'Words, numbers or names. Any part of a word matches.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Look.of(context).ink2),
          ),
        ),
      );
    }
    final filter = _filter;
    final pattern = wordsPattern(words);
    return StreamBuilder<List<SearchRow>>(
      key: ValueKey((_query, filter)),
      stream: _results ??= widget.repository.watchSearch(
        _query,
        category: filter.category,
        starredOnly: filter == InboxTab.starred,
        limit: _limit,
      ),
      builder: (context, snap) {
        if (snap.hasError) {
          return _page(
            const EmptyCard(
              icon: Icons.storage_outlined,
              title: 'Search can’t run',
              line: '$siftSms’s message store could not be read.',
            ),
          );
        }
        final list = snap.data;
        if (list == null) return const SizedBox.expand();
        if (list.isEmpty) {
          return _page(
            EmptyCard(
              icon: Icons.search_off,
              title: 'No messages match',
              line: filter == InboxTab.all
                  ? 'Try another word, or part of one.'
                  : noTabs
                  ? 'Nothing in ${filter.label}. Close the keyboard and tap '
                        '${InboxTab.all.label} to search everything.'
                  : 'Nothing in ${filter.label}. Tap ${InboxTab.all.label} to '
                        'search everything.',
            ),
          );
        }
        final n = list.length;
        final where = noTabs && filter != InboxTab.all
            ? ' in ${filter.label}'
            : '';
        return ListView.builder(
          key: ValueKey(('results', _query, filter)),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: n + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return GroupLabel(
                // More may be there than were read so far.
                n >= _limit
                    ? '$n+ messages$where'
                    : n == 1
                    ? '1 message$where'
                    : '$n messages$where',
              );
            }
            final at = i - 1;
            if (at == n - 1) _more(n);
            final row = list[at];
            return CardRow(
              first: at == 0,
              last: at == n - 1,
              child: SearchTile(
                key: ValueKey(('hit', row.message.id, row.message.date)),
                row: row,
                pattern: pattern,
                onTap: () => _open(row),
              ),
            );
          },
        );
      },
    );
  }
}

/// The inbox's search button, beside New message; tapped, it stretches into the
/// search box.
class SearchButton extends StatelessWidget {
  const SearchButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => _FlyingBox(
    // While the box is on its way back a quick tap lands here, not on the chat
    // under it.
    empty: (_, size, _) => AbsorbPointer(child: SizedBox.fromSize(size: size)),
    child: FloatingActionButton(
      key: const ValueKey('search'),
      heroTag: null,
      onPressed: onPressed,
      tooltip: 'Search',
      child: const Icon(Icons.search),
    ),
  );
}

/// One end of the way between the button and the box. The box's end has the
/// field's [text], and draws the thing on its way in both directions.
///
/// It lies behind the field, not around it: what flies leaves its page until it
/// lands, and the field would lose its keyboard.
class _FlyingBox extends StatelessWidget {
  const _FlyingBox({this.text, this.empty, required this.child});

  final TextEditingController? text;

  /// Its place while the thing is on its way.
  final HeroPlaceholderBuilder? empty;
  final Widget child;

  @override
  Widget build(BuildContext context) => Hero(
    tag: _FlyingBox,
    createRectTween: (begin, end) => RectTween(begin: begin, end: end),
    placeholderBuilder: empty,
    flightShuttleBuilder: text == null
        ? null
        : (_, animation, _, _, _) => _Stretch(at: animation, text: text!.text),
    child: child,
  );
}

/// The button (0) on its way to being the box (1).
class _Stretch extends StatelessWidget {
  const _Stretch({required this.at, required this.text});

  final Animation<double> at;
  final String text;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final style = Theme.of(context).textTheme.bodyLarge;
    return AnimatedBuilder(
      animation: at,
      builder: (context, _) {
        final t = at.value.clamp(0.0, 1.0);
        return Material(
          color: Color.lerp(look.tonal, look.card, t),
          elevation: 3 * (1 - t),
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(16 + 12 * t),
          // Longer than there is room for until it has landed.
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: double.infinity,
            child: Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search, color: Color.lerp(look.ink, look.ink2, t)),
                  const SizedBox(width: 12),
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.5,
                    child: Text(
                      text.isEmpty ? 'Search messages' : text,
                      style: style?.copyWith(
                        color: (text.isEmpty ? look.ink2 : look.ink).withValues(
                          alpha: t,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
