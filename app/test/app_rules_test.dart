// What the README and PRIVACY.md promise, and the app's own name.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml');

  test('no INTERNET permission: messages can’t leave the phone', () {
    final text = manifest.readAsStringSync();
    expect(text, contains('android.permission.READ_SMS'));
    expect(text, isNot(contains('"android.permission.INTERNET"')));
  });

  test('exactly the permissions PRIVACY.md explains', () {
    final asked = RegExp(r'<uses-permission android:name="([\w.]+)"')
        .allMatches(manifest.readAsStringSync())
        .map((m) => m[1]!.replaceFirst('android.permission.', ''))
        .toSet();
    final explained = RegExp(r'^\| `(\w+)`', multiLine: true)
        .allMatches(File('../PRIVACY.md').readAsStringSync())
        .map((m) => m[1]!)
        .toSet();
    expect(asked, isNotEmpty);
    expect(explained, asked);
  });

  test('messages stay out of cloud backup', () {
    expect(
      manifest.readAsStringSync(),
      contains('android:allowBackup="false"'),
    );
  });

  test('the screen that copies a code is private, and in no recent apps', () {
    final text = manifest.readAsStringSync();
    final start = text.indexOf('.sms.CopyCodeActivity');
    expect(start, greaterThan(0));
    final entry = text.substring(start, text.indexOf('/>', start));
    expect(entry, contains('android:exported="false"'));
    expect(entry, contains('android:excludeFromRecents="true"'));
    expect(entry, contains('android:noHistory="true"'));
    expect(entry, contains('android:taskAffinity=""'));
  });

  // "Sift" alone is another app. In Dart the name comes from `siftSms`
  // (ui/app_name.dart), whose no-break space keeps it on one line, so a plain
  // "Sift SMS" is flagged too.
  test('the app calls itself Sift SMS, never Sift alone', () {
    final found = <String>[];
    void look(String dir, String end, RegExp literal, RegExp wrong) {
      for (final f in Directory(dir).listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith(end)) continue;
        if (f.path.contains('.g.')) continue;
        for (final line in f.readAsLinesSync()) {
          final t = line.trimLeft();
          if (t.startsWith('//') || t.startsWith('*') || t.startsWith('/*')) {
            continue;
          }
          for (final m in literal.allMatches(line)) {
            if (wrong.hasMatch(m[0]!)) found.add('${f.path}: ${m[0]}');
          }
        }
      }
    }

    look(
      'lib/features',
      '.dart',
      RegExp(r"'(?:[^'\\\n]|\\.)*'"),
      RegExp(r'\bSift\b(?!\\u00A0SMS)'),
    );
    look(
      'android/app/src/main/kotlin',
      '.kt',
      RegExp(r'"(?:[^"\\\n]|\\.)*"'),
      RegExp(r'\bSift\b(?! SMS)'),
    );
    expect(found, isEmpty);
  });
}
