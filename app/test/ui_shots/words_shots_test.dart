// The card that offers to make Sift SMS the SMS app, and Storage, pictured
// (made-up messages only). Runs only with
// --dart-define=UI_SHOTS=<dir>.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_screen.dart';
import 'package:sift_sms/features/sms/ui/info/sync_info_screen.dart';

import '../support/fakes.dart';
import 'shots.dart';

Future<(SiftDb, SmsRepository)> _repo(
  WidgetTester tester,
  FakeSmsApp app,
) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final phone = FakePhone([
    sms(1, '+919811100022', 'Are you home?', date: now - 300000),
    sms(2, 'AX-EXBANK-T', 'Your OTP is 553201', date: now - 60000),
  ]);
  app.phone = phone;
  final db = SiftDb(NativeDatabase.memory());
  final repo = SmsRepository(
    db,
    phone,
    contactsAllowed: () async => false,
    sort: sortHere,
    app: app,
  );
  await tester.runAsync(repo.sync);
  return (db, repo);
}

Future<void> _close(WidgetTester tester, SiftDb db) async {
  await tester.pumpWidget(const SizedBox());
  final closing = db.close();
  await tester.pump(const Duration(seconds: 1));
  await closing;
}

void main() {
  for (final s in shotSizes) {
    testWidgets('Inbox, default card — ${s.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await loadShotFonts();
      setShotView(tester, s);
      final (db, repo) = await _repo(tester, FakeSmsApp(isDefaultApp: false));
      await tester.pumpWidget(
        shotApp(
          InboxScreen(
            repository: repo,
            permissions: FakePermissions(Access.granted),
          ),
          s,
        ),
      );
      await tester.pumpAndSettle();
      await takeShot(tester, 'words-inbox-default-card', s);
      await _close(tester, db);
    });

    for (final isDefault in [true, false]) {
      final label = isDefault ? 'default' : 'not-default';
      testWidgets('Storage, $label — ${s.name}', skip: shotsSkip != null, (
        tester,
      ) async {
        await loadShotFonts();
        setShotView(tester, s);
        final (db, repo) = await _repo(
          tester,
          FakeSmsApp(isDefaultApp: isDefault),
        );
        await tester.pumpWidget(shotApp(SyncInfoScreen(repository: repo), s));
        await tester.pumpAndSettle();
        await takeShot(tester, 'words-sync-$label-top', s);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        await takeShot(tester, 'words-sync-$label-end', s);
        await _close(tester, db);
      });
    }
  }
}
