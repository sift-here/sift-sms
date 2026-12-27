// Pictures of a screen, to look at before and after a change.
//
// Runs only when asked: flutter test test/ui_shots --dart-define=UI_SHOTS=<dir>
// Without UI_SHOTS every shot test is skipped, so normal test runs are
// unchanged. Made-up messages only.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/shell/look/look.dart';

const shotsDir = String.fromEnvironment('UI_SHOTS');

/// Skip reason when no output folder was given.
String? get shotsSkip =>
    shotsDir.isEmpty ? 'UI shots run only with --dart-define=UI_SHOTS' : null;

/// The phones a screen is pictured on.
class ShotSize {
  const ShotSize(this.name, this.size, {this.text = 1.0, this.dark = false});
  final String name;
  final Size size;
  final double text;
  final bool dark;
}

const shotSizes = [
  ShotSize('small-large-text', Size(360, 640), text: 1.3),
  ShotSize('normal', Size(411, 891)),
  ShotSize('normal-dark', Size(411, 891), dark: true),
];

/// As small and as large as it gets: nothing may be cut off or out of reach.
const largestText = ShotSize('small-200', Size(360, 640), text: 2);

bool _fontsLoaded = false;

/// Real Roboto + Material icons from the Flutter SDK, so text isn't boxes.
Future<void> loadShotFonts() async {
  if (_fontsLoaded) return;
  // flutter_tester sits in <root>/bin/cache/artifacts/engine/<platform>/:
  // six folders up is the SDK root.
  var root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) {
    var d = File(Platform.resolvedExecutable).parent;
    for (var i = 0; i < 5; i++) {
      d = d.parent;
    }
    root = d.path;
  }
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      final file = File('$dir/$f');
      // A missing font would draw boxes: stop instead.
      if (!file.existsSync()) fail('UI shots: font not found: ${file.path}');
      loader.addFont(
        Future.value(ByteData.view(file.readAsBytesSync().buffer)),
      );
    }
    await loader.load();
  }

  await load('Roboto', [
    'roboto-regular.ttf',
    'roboto-medium.ttf',
    'roboto-bold.ttf',
  ]);
  await load('MaterialIcons', ['materialicons-regular.otf']);
  // Sift SMS's counts and titles use the phone's own serif. Here
  // Georgia stands in for it (Windows only).
  final serifs = FontLoader('serif');
  for (final f in ['georgia.ttf', 'georgiab.ttf']) {
    final file = File('C:/Windows/Fonts/$f');
    if (!file.existsSync()) fail('UI shots: font not found: ${file.path}');
    serifs.addFont(Future.value(ByteData.view(file.readAsBytesSync().buffer)));
  }
  await serifs.load();
  _fontsLoaded = true;
}

final _boundary = GlobalKey();

/// Wraps [home] in the app's look at [s], ready to picture.
Widget shotApp(Widget home, ShotSize s) => RepaintBoundary(
  key: _boundary,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: LookTheme.light(),
    darkTheme: LookTheme.dark(),
    themeMode: s.dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(s.text)),
      child: child!,
    ),
    home: home,
  ),
);

/// Sets the test view to [s].
void setShotView(WidgetTester tester, ShotSize s) {
  tester.view.physicalSize = s.size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

/// Writes the current frame to `<UI_SHOTS>/<name>-<size>.png`, when all is
/// still; as it is right now without [settle].
Future<void> takeShot(
  WidgetTester tester,
  String name,
  ShotSize s, {
  bool settle = true,
}) async {
  if (settle) await tester.pumpAndSettle();
  // Tests draw a shadow as a solid black edge; a phone draws it soft.
  debugDisableShadows = false;
  _repaint(tester);
  await tester.pump();
  final boundary =
      _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final out = File('$shotsDir/$name-${s.name}.png');
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(bytes!.buffer.asUint8List());
  });
  debugDisableShadows = true;
  _repaint(tester);
  await tester.pump();
}

void _repaint(WidgetTester tester) {
  void mark(RenderObject o) {
    o.markNeedsPaint();
    o.visitChildren(mark);
  }

  mark(_boundary.currentContext!.findRenderObject()!);
}
