// Sift SMS's own look.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/shell/look/look.dart';
import 'package:sift_sms/shell/look/when.dart' as times;
import 'package:sift_sms/shell/launch_targets.dart';
import 'package:sift_sms/shell/module_app.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

class _NoLaunch extends LaunchTargets {
  @override
  Future<String?> take() async => null;
  @override
  void listen(void Function(String target) onOpen) {}
  @override
  void stop(void Function(String target) onOpen) {}
}

void main() {
  for (final (mode, c) in [('light', Look.light), ('dark', Look.dark)]) {
    test('$mode: every text on its fill reads (≥ 4.5 : 1)', () {
      final pairs = {
        'ink on paper': (c.ink, c.page),
        'quiet on paper': (c.ink2, c.page),
        'ink on card': (c.ink, c.card),
        'quiet on card': (c.ink2, c.card),
        'action on card': (c.act, c.card),
        'action on paper': (c.act, c.page),
        'on a button': (c.onAct, c.act),
        'ink on yours': (c.ink, c.tonal),
        'link on yours': (c.actDeep, c.tonal),
        'ink on the bar': (c.ink, c.bar),
        'quiet on the bar': (c.ink2, c.bar),
        'the open tab': (c.onOpen, c.open),
        'note': (c.noteInk, c.note),
        'ink on a note': (c.ink, c.note),
        'red note': (c.stopInk, c.stop),
        'ink on the red note': (c.ink, c.stop),
        'red button': (c.onStopAct, c.stopAct),
        'not sent, on paper': (c.stopAct, c.page),
        'needed, on card': (c.stopAct, c.card),
        'bar message': (c.onSnack, c.snack),
        'bar action': (c.snackAct, c.snack),
        'old code': (c.ink2, c.line),
        for (final (i, t) in c.tiles.indexed) 'tile $i': (t.$2, t.$1),
      };
      for (final MapEntry(key: name, value: (ink, fill)) in pairs.entries) {
        expect(
          _contrast(ink, fill),
          greaterThanOrEqualTo(4.5),
          reason: '$name ${_contrast(ink, fill).toStringAsFixed(2)}',
        );
      }
    });
  }

  test(
    'the unread dot stands out on the bar and at the open tab (≥ 3 : 1)',
    () {
      for (final c in [Look.light, Look.dark]) {
        expect(_contrast(c.act, c.bar), greaterThanOrEqualTo(3));
        expect(_contrast(c.act, c.open), greaterThanOrEqualTo(3));
      }
    },
  );

  test('a name always gets the same tile colour, and colours vary', () {
    expect(Look.dark.tiles, hasLength(Look.light.tiles.length));
    expect(tileHue('HDFCBK'), tileHue('HDFCBK'));
    final hues = {
      for (final n in ['HDFCBK', 'Asha', 'AMAZON', 'Ravi', 'JIO', 'SBIINB'])
        tileHue(n),
    };
    expect(hues.length, greaterThan(1));
  });

  testWidgets('the app has its look', (tester) async {
    await tester.pumpWidget(
      ModuleApp(
        title: 'x',
        home: (_) => const SizedBox(),
        onTarget: (_, _) {},
        launch: _NoLaunch(),
      ),
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.extension<Look>(), Look.light);
    expect(app.darkTheme!.extension<Look>(), Look.dark);
  });

  test('times: 12-hour, with noon and midnight', () {
    int at(int h, int m) => DateTime(2026, 11, 21, h, m).millisecondsSinceEpoch;
    expect(times.clock(at(0, 5)), '12:05 AM');
    expect(times.clock(at(9, 30)), '9:30 AM');
    expect(times.clock(at(12, 0)), '12:00 PM');
    expect(times.clock(at(23, 59)), '11:59 PM');
  });

  test('days: today, yesterday, this year, before', () {
    final now = DateTime(2026, 11, 21, 8);
    int at(DateTime d) => d.millisecondsSinceEpoch;
    expect(times.day(at(DateTime(2026, 11, 21, 0, 1)), now: now), 'Today');
    expect(times.day(at(DateTime(2026, 11, 20, 23)), now: now), 'Yesterday');
    expect(times.day(at(DateTime(2026, 1, 1)), now: now), 'Thu 1 Jan');
    expect(times.day(at(DateTime(2025, 12, 31)), now: now), 'Wed 31 Dec 2025');
    expect(times.when(at(DateTime(2026, 11, 21, 7, 5)), now: now), '7:05 AM');
    expect(times.when(at(DateTime(2026, 11, 20, 7)), now: now), 'Yesterday');
    // Calendar dates, so a 23-hour day (daylight saving) is still one day.
    expect(
      times.day(at(DateTime(2026, 3, 29, 12)), now: DateTime(2026, 3, 30, 9)),
      'Yesterday',
    );
  });
}
