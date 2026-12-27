import 'package:flutter/material.dart';

/// Sift SMS's look: its colours by what they are for, light and dark.
@immutable
class Look extends ThemeExtension<Look> {
  const Look._({
    required this.page,
    required this.card,
    required this.ink,
    required this.ink2,
    required this.edge,
    required this.line,
    required this.act,
    required this.onAct,
    required this.actDeep,
    required this.tonal,
    required this.open,
    required this.onOpen,
    required this.note,
    required this.noteInk,
    required this.fold,
    required this.stop,
    required this.stopInk,
    required this.stopAct,
    required this.onStopAct,
    required this.stopFold,
    required this.frame,
    required this.bar,
    required this.snack,
    required this.onSnack,
    required this.snackAct,
    required this.phone,
    required this.phoneInk,
    required this.phoneInk2,
    required this.phoneAct,
    required this.tiles,
  });

  /// The mint paper every page sits on, and the white cards on it.
  final Color page, card;

  /// Text; quieter text; the edge of an outlined shape; a hairline.
  final Color ink, ink2, edge, line;

  /// What a tap does (links, the filled button), and the selected fill. A
  /// selected thing always has an [act] edge too, so it never rests on colour.
  final Color act, onAct, actDeep, tonal;

  /// The shape behind the open tab's icon, and the icon on it: stronger than
  /// [tonal], which is nearly [bar]. Its icon is filled in and its name bold,
  /// so it doesn't rest on colour either.
  final Color open, onOpen;

  /// The mint note, and the red one for when the app can't do its job.
  final Color note, noteInk, fold;
  final Color stop, stopInk, stopAct, onStopAct, stopFold;

  /// The frame round an Example picture; the tab bar.
  final Color frame, bar;
  final Color snack, onSnack, snackAct;

  /// The phone's own page, inside an Example picture.
  final Color phone, phoneInk, phoneInk2, phoneAct;

  /// Six (fill, letter) pairs, picked by a name's [tileHue].
  final List<(Color, Color)> tiles;

  static const _t = [
    (Color(0xFFC8EEA8), Color(0xFF314F1A)),
    (Color(0xFFD2E4FF), Color(0xFF1B4975)),
    (Color(0xFFFFD9DF), Color(0xFF713342)),
    (Color(0xFFF1DAFF), Color(0xFF573A70)),
    (Color(0xFFFFDDB2), Color(0xFF624000)),
    (Color(0xFFE3EAE6), Color(0xFF3F4946)),
  ];

  static const light = Look._(
    page: Color(0xFFEFF5F1),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF171D1B),
    ink2: Color(0xFF3F4946),
    edge: Color(0xFF6F7976),
    line: Color(0xFFE3EAE6),
    act: Color(0xFF066B5B),
    onAct: Color(0xFFFFFFFF),
    actDeep: Color(0xFF005144),
    tonal: Color(0xFFCDE8E0),
    open: Color(0xFFA9D8CB),
    onOpen: Color(0xFF00201A),
    note: Color(0xFFA0F2DE),
    noteInk: Color(0xFF005144),
    fold: Color(0xFF5FC4AC),
    stop: Color(0xFFFFDAD6),
    stopInk: Color(0xFF410002),
    stopAct: Color(0xFFBA1A1A),
    onStopAct: Color(0xFFFFFFFF),
    stopFold: Color(0xFFEDA49D),
    frame: Color(0xFFC0C9C5),
    bar: Color(0xFFE3EAE6),
    snack: Color(0xFF2D3130),
    onSnack: Color(0xFFEEF3F0),
    snackAct: Color(0xFF84D6C2),
    phone: Color(0xFFFFFFFF),
    phoneInk: Color(0xFF1A1C1C),
    phoneInk2: Color(0xFF454747),
    phoneAct: Color(0xFF0B57D0),
    tiles: _t,
  );

  static final dark = Look._(
    page: const Color(0xFF0F1513),
    card: const Color(0xFF1B2321),
    ink: const Color(0xFFDEE4E1),
    ink2: const Color(0xFFBFC9C5),
    edge: const Color(0xFF899390),
    line: const Color(0xFF2E3734),
    act: const Color(0xFF84D6C2),
    onAct: const Color(0xFF00382F),
    actDeep: const Color(0xFFA0F2DE),
    tonal: const Color(0xFF22413A),
    open: const Color(0xFF2F5D52),
    onOpen: const Color(0xFFEAFBF5),
    note: const Color(0xFF0B4F43),
    noteInk: const Color(0xFFA0F2DE),
    fold: const Color(0xFF2C7A6A),
    stop: const Color(0xFF93000A),
    stopInk: const Color(0xFFFFDAD6),
    stopAct: const Color(0xFFFFB4AB),
    onStopAct: const Color(0xFF690005),
    stopFold: const Color(0xFFC4454B),
    frame: const Color(0xFF3F4946),
    bar: const Color(0xFF252E2B),
    snack: const Color(0xFFDEE4E1),
    onSnack: const Color(0xFF2D3130),
    snackAct: const Color(0xFF066B5B),
    phone: const Color(0xFF1D2020),
    phoneInk: const Color(0xFFE2E3E3),
    phoneInk2: const Color(0xFFC4C7C7),
    phoneAct: const Color(0xFFA8C7FA),
    // The same six hues, turned round; the grey pair keeps its own dark pair.
    tiles: [
      for (final (fill, letter) in _t.take(5)) (letter, fill),
      (const Color(0xFF3F4946), const Color(0xFFDEE4E1)),
    ],
  );

  static Look of(BuildContext context) =>
      Theme.of(context).extension<Look>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  Look copyWith() => this;

  /// Light or dark, nothing between: the phone switches at once.
  @override
  Look lerp(Look? other, double t) => other == null || t < 0.5 ? this : other;
}

/// Which of the six tile colours [name] has: FNV-1a over its code units, so the
/// same name always gets the same one, unlike `String.hashCode`'s contract.
int tileHue(String name) {
  var h = 0x811c9dc5;
  for (final c in name.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h % Look.light.tiles.length;
}

/// The one serif line a screen has, in the phone's own serif (Noto Serif on
/// Android). Georgia stands in where a machine has no `serif`, as drawn.
TextStyle serif(
  double size,
  double line, {
  FontWeight weight = FontWeight.w600,
}) => TextStyle(
  fontFamily: 'serif',
  fontFamilyFallback: const ['Noto Serif', 'Georgia'],
  fontSize: size,
  height: line / size,
  fontWeight: weight,
  letterSpacing: 0,
);

/// Large text, Android's 1.5 and up: a row puts its time on a line of its own,
/// so no name is cut short to make room for it. Android 14 grows big text less
/// than small, so its 1.5 gives 23 for 16, not 24.
bool largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) >= 22.4;

/// Android's 1.3 and up (20.2 for 16 on Android 14).
bool largerText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(16) >= 20;

/// Material's theme, built from [Look].
abstract final class LookTheme {
  static ThemeData light() => _build(Brightness.light, Look.light);
  static ThemeData dark() => _build(Brightness.dark, Look.dark);

  static ThemeData _build(Brightness brightness, Look c) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: Look.light.act,
          brightness: brightness,
        ).copyWith(
          primary: c.act,
          onPrimary: c.onAct,
          primaryContainer: c.tonal,
          onPrimaryContainer: c.ink,
          secondary: c.act,
          onSecondary: c.onAct,
          secondaryContainer: c.tonal,
          onSecondaryContainer: c.ink,
          tertiary: c.act,
          onTertiary: c.onAct,
          tertiaryContainer: c.note,
          onTertiaryContainer: c.noteInk,
          error: c.stopAct,
          onError: c.onStopAct,
          errorContainer: c.stop,
          onErrorContainer: c.stopInk,
          surface: c.page,
          onSurface: c.ink,
          onSurfaceVariant: c.ink2,
          surfaceTint: Colors.transparent,
          surfaceContainerLowest: c.card,
          surfaceContainerLow: c.card,
          surfaceContainer: c.card,
          surfaceContainerHigh: c.card,
          surfaceContainerHighest: c.line,
          outline: c.edge,
          outlineVariant: c.line,
          inverseSurface: c.snack,
          onInverseSurface: c.onSnack,
          inversePrimary: c.snackAct,
        );
    // The font by name: buttons and bars take these styles as they are, and
    // without one would use the phone's own font beside Roboto elsewhere.
    TextStyle t(double size, double line, [FontWeight? w]) => TextStyle(
      fontFamily: 'Roboto',
      fontSize: size,
      height: line / size,
      fontWeight: w ?? FontWeight.w400,
      letterSpacing: 0,
    );
    final text = TextTheme(
      headlineSmall: t(24, 32),
      titleLarge: t(22, 28),
      titleMedium: t(16, 24, FontWeight.w500),
      titleSmall: t(14, 20, FontWeight.w500),
      bodyLarge: t(16, 24),
      bodyMedium: t(14, 20),
      bodySmall: t(14, 20),
      labelLarge: t(16, 24, FontWeight.w500),
      labelMedium: t(14, 20, FontWeight.w500),
      labelSmall: t(13, 18, FontWeight.w700),
    );
    const pill = StadiumBorder();
    const button = Size(48, 48);
    return ThemeData(
      colorScheme: scheme,
      textTheme: text,
      extensions: [c],
      scaffoldBackgroundColor: c.page,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        toolbarHeight: 64,
        backgroundColor: c.page,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: c.ink2),
        actionsIconTheme: IconThemeData(color: c.ink2),
      ),
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: button,
          shape: pill,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: button,
          shape: pill,
          backgroundColor: c.card,
          foregroundColor: c.actDeep,
          side: BorderSide(color: c.act, width: 1.5),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: button,
          foregroundColor: c.act,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: text.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.tonal,
        foregroundColor: c.ink,
        elevation: 3,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        extendedTextStyle: text.labelLarge,
        extendedIconLabelSpacing: 12,
        extendedPadding: const EdgeInsets.only(left: 16, right: 20),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.card,
        elevation: 4,
        textStyle: text.bodyLarge?.copyWith(color: c.ink),
        labelTextStyle: WidgetStatePropertyAll(
          text.bodyLarge?.copyWith(color: c.ink),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.card,
        titleTextStyle: text.headlineSmall?.copyWith(color: c.ink),
        contentTextStyle: text.bodyLarge?.copyWith(color: c.ink2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.card,
        modalBackgroundColor: c.card,
        dragHandleColor: c.edge,
        dragHandleSize: const Size(32, 4),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.snack,
        actionTextColor: c.snackAct,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.onSnack),
      ),
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: c.edge, width: 2),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.act,
        linearTrackColor: c.line,
      ),
    );
  }
}
