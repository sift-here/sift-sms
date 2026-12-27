// Back up and Restore. Synthetic messages only.
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart' show DeliveryState;
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_backup.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/info/sync_info_screen.dart';
import 'package:sift_sms/shell/backup.dart';
import 'package:sms_classifier/sms_classifier.dart'
    show SmsCategory, unknownKey;

import 'support/fakes.dart';

/// Android's file screens: what was asked, and what you chose.
class _Files implements BackupFiles {
  _Files(this.where);

  final String where;

  /// The name you gave it; null = you went back.
  String? savedAs = 'mine.zip';

  /// The file you chose; null = you went back.
  String? chosen;
  String? fails;
  final saved = <({String path, String name, String type})>[];
  int cleaned = 0;

  @override
  Future<String> dir() async => where;

  @override
  Future<String?> save(
    String path, {
    required String name,
    required String type,
  }) async {
    if (fails case final code?) throw PlatformException(code: code);
    saved.add((path: path, name: name, type: type));
    return savedAs;
  }

  @override
  Future<String?> pick() async {
    if (fails case final code?) throw PlatformException(code: code);
    return chosen;
  }

  @override
  Future<void> clean() async => cleaned++;
}

Finder _says(String part) => find.textContaining(part, findRichText: true);

void main() {
  group('Sift SMS', () {
    final now = DateTime(2026, 12, 27, 21, 40);
    int at(int minutes) =>
        now.subtract(Duration(minutes: minutes)).millisecondsSinceEpoch;
    late Directory dir;
    late File file;
    final open = <SiftDb>[];

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('sift-backup');
      file = File('${dir.path}/backup.json');
    });
    tearDown(() async {
      for (final d in open) {
        await d.close();
      }
      open.clear();
      await dir.delete(recursive: true);
    });

    SmsRepository repo(FakePhone phone, FakeSmsApp app) {
      final db = SiftDb(NativeDatabase.memory());
      open.add(db);
      return SmsRepository(
        db,
        phone,
        app: app,
        contactsAllowed: () async => false,
        sort: sortHere,
        now: () => now,
      );
    }

    /// The same messages, under ids starting at [first].
    FakePhone phoneFrom(int first) => FakePhone([
      sms(first, 'AX-HDFCBK-T', 'Rs 500 debited', date: at(50)),
      sms(first + 1, '+919811100022', 'Reached home', date: at(40)),
      sms(first + 2, '+919811100022', 'On my way', type: 2, date: at(30)),
      // The same words, twice at once.
      sms(first + 3, 'AD-MYNTRA-P', 'Flat 50% off', date: at(20)),
      sms(first + 4, 'AD-MYNTRA-P', 'Flat 50% off', date: at(20)),
    ]);

    Future<void> fill(SmsRepository r, FakeSmsApp app, int first) async {
      await r.sync();
      await r.db.addBackup(
        starRows: [
          StarsCompanion.insert(
            messageId: first,
            date: at(50),
            starredAt: at(10),
          ),
          StarsCompanion.insert(
            messageId: first + 4,
            date: at(20),
            starredAt: at(9),
          ),
        ],
        seenRows: [
          SeenCompanion.insert(convKey: 'HDFCBK', untilMs: at(45)),
          SeenCompanion.insert(convKey: '$unknownKey#12', untilMs: at(45)),
        ],
      );
      await r.moveSenders({'MYNTRA': SmsCategory.values.length - 1});
      await r.setOtpMaxAgeDays(30);
      app.delivery.add(
        DeliveryState(
          id: first + 2,
          date: at(30),
          sentAt: at(30),
          deliveredAt: at(29),
          failed: false,
        ),
      );
      app.flash.add((id: first + 1, date: at(40)));
    }

    test(
      'comes back on a phone with other ids; twice changes nothing',
      () async {
        final oldApp = FakeSmsApp();
        final from = repo(phoneFrom(1), oldApp);
        await fill(from, oldApp, 1);
        expect(await SmsBackup(from).make(file), (stars: 2, moved: 1));
        final words = await file.readAsString();
        expect(words, isNot(contains('debited')));
        expect(words, isNot(contains('$unknownKey#')));

        final newApp = FakeSmsApp();
        final to = repo(phoneFrom(101), newApp);
        final backup = SmsBackup(to);
        for (var i = 0; i < 2; i++) {
          final read = await backup.read(file);
          expect(read.madeAt, now);
          expect(read.counts, (stars: 2, moved: 1));
          final r = await backup.restore();
          expect(r.back, (stars: 2, moved: 1));
          expect(r.missing, 0);
          final stars = await to.db.select(to.db.stars).get();
          expect(
            {for (final s in stars) (s.messageId, s.date, s.starredAt)},
            {
              (101, at(50), at(10)),
              // Which of the two alike doesn't matter; the first is taken.
              (104, at(20), at(9)),
            },
          );
          final seen = await to.db.select(to.db.seen).get();
          expect(
            {for (final s in seen) (s.convKey, s.untilMs)},
            {('HDFCBK', at(45))},
          );
          expect(await to.db.senderTabs(), {
            'MYNTRA': SmsCategory.values.length - 1,
          });
          expect(await to.otpMaxAgeDays(), 30);
          expect(newApp.delivery.single.id, 103);
          expect(newApp.delivery.single.deliveredAt, at(29));
          expect(newApp.flash, [(id: 102, date: at(40))]);
        }
      },
    );

    test('two alike keep their own stars on the same phone', () async {
      final app = FakeSmsApp();
      final from = repo(phoneFrom(1), app);
      await fill(from, app, 1);
      await SmsBackup(from).make(file);
      final to = repo(phoneFrom(1), FakeSmsApp());
      final backup = SmsBackup(to);
      await backup.read(file);
      await backup.restore();
      final stars = await to.db.select(to.db.stars).get();
      expect({for (final s in stars) s.messageId}, {1, 5});
    });

    test('a star whose message is gone is counted; what is here stays; '
        'no clearing is switched on; a clock ahead hides nothing', () async {
      final app = FakeSmsApp();
      final from = repo(phoneFrom(1), app);
      await fill(from, app, 1);
      await from.db.setMeta(SmsRepository.otpClearDailyKey, '1');
      await SmsBackup(from).make(file);
      final data =
          jsonDecode(await file.readAsString()) as Map<String, Object?>;
      (data['seen']! as Map)['MYNTRA'] = now
          .add(const Duration(days: 900))
          .millisecondsSinceEpoch;
      await file.writeAsString(jsonEncode(data));

      final to = repo(phoneFrom(101)..store.remove(101), FakeSmsApp());
      await to.sync();
      await to.db.addBackup(
        starRows: const [],
        seenRows: [SeenCompanion.insert(convKey: 'HDFCBK', untilMs: at(2))],
      );
      await to.moveSenders({'HDFCBK': 0, 'MYNTRA': 0});
      final backup = SmsBackup(to);
      await backup.read(file);
      final r = await backup.restore();
      expect((r.back.stars, r.missing, r.daily), (1, 1, true));
      expect(await to.otpClearDaily(), isFalse);
      final seen = await to.db.select(to.db.seen).get();
      expect(
        {for (final s in seen) (s.convKey, s.untilMs)},
        {('HDFCBK', at(2)), ('MYNTRA', now.millisecondsSinceEpoch)},
      );
      expect(await to.db.senderTabs(), {
        'HDFCBK': 0,
        'MYNTRA': SmsCategory.values.length - 1,
      });
    });

    test('days you agreed to clear by stay yours', () async {
      final app = FakeSmsApp();
      final from = repo(phoneFrom(1), app);
      await fill(from, app, 1);
      await SmsBackup(from).make(file);
      final to = repo(phoneFrom(1), FakeSmsApp());
      await to.setOtpMaxAgeDays(60);
      await to.setOtpClearDaily(true);
      final backup = SmsBackup(to);
      await backup.read(file);
      expect((await backup.restore()).daily, isFalse);
      expect(await to.otpMaxAgeDays(), 60);
      expect(await to.otpClearDaily(), isTrue);
    });

    test('files that are something else change nothing', () async {
      final to = SmsBackup(repo(phoneFrom(1), FakeSmsApp()));
      Future<String> code(Object content) async {
        content is List<int>
            ? await file.writeAsBytes(content)
            : await file.writeAsString(content as String);
        try {
          await to.read(file);
          return 'read';
        } on BackupProblem catch (e) {
          return e.code;
        }
      }

      expect(await code(''), 'not_backup');
      expect(await code([0x50, 0x4b, 3, 4, 0xff, 0xfe, 0]), 'not_backup');
      expect(await code('[1, 2]'), 'not_backup');
      expect(await code('{"app":"sift-notif","format":1}'), 'not_backup');
      expect(await code('{"app":"sift-sms","format":2}'), 'newer');
      expect(await code('{"app":"sift-sms","format":1}'), 'damaged');
      expect(await code('{"app":"sift-sms","format":1,"st'), 'damaged');
      expect(
        await code(
          '{"app":"sift-sms","format":1,"madeAt":1,"stars":[7,{"id":1}],'
          '"moved":{"A":99,"B":"x"}}',
        ),
        'read',
      );
      expect((await to.restore()).back, (stars: 0, moved: 0));
    });

    testWidgets('Storage backs up and restores', (tester) async {
      late SmsRepository r;
      final files = _Files(dir.path)..savedAs = 'mine.json';
      await tester.runAsync(() async {
        final app = FakeSmsApp();
        r = repo(phoneFrom(1), app);
        await fill(r, app, 1);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SyncInfoScreen(repository: r, files: files),
        ),
      );

      /// Real files and database: real time has to pass.
      Future<void> until(Finder f) async {
        for (var i = 0; i < 100 && f.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(f, findsOneWidget);
      }

      Future<void> tap(String key) async {
        final row = find.byKey(ValueKey(key));
        await until(find.text('Space used'));
        for (var i = 0; i < 20 && row.evaluate().isEmpty; i++) {
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -80),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.ensureVisible(row);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(row);
      }

      await tap('back-up-row');
      await until(find.text('Backed up'));
      expect(files.saved.single.name, 'sift-sms-backup-2026-12-27.json');
      expect(files.saved.single.type, 'application/json');
      expect(_says('2 starred messages and 1 moved sender'), findsOneWidget);
      expect(_says('mine.json'), findsOneWidget);
      expect(_says('Phone numbers are, so keep it safe.'), findsOneWidget);
      files.chosen = files.saved.single.path;
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(seconds: 1));

      await tap('restore-row');
      await until(find.text('Restore this backup?'));
      expect(_says('Made today, 9:40'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Restore'));
      await until(find.text('Restored'));
      expect(
        _says('2 starred messages and 1 moved sender are here now.'),
        findsOneWidget,
      );
      expect(files.cleaned, greaterThan(0));
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
