// The Messages Permissions screen, pictured
// (fake data only). Runs only with --dart-define=UI_SHOTS=<dir>.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_app.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_screen.dart';
import 'package:sift_sms/features/sms/ui/sms_permissions_screen.dart';

import '../support/fakes.dart';
import 'shots.dart';

SmsNotifState _notif({
  bool app = true,
  bool messages = true,
  bool codes = true,
}) => SmsNotifState(
  appAllowed: app,
  messagesOn: messages,
  codesOn: codes,
  canAsk: true,
);

Future<void> _shoot(
  WidgetTester tester,
  ShotSize s,
  String name,
  FakeSmsApp app,
  FakePermissions permissions,
) async {
  await loadShotFonts();
  setShotView(tester, s);
  await tester.pumpWidget(
    shotApp(SmsPermissionsScreen(permissions: permissions, app: app), s),
  );
  await takeShot(tester, name, s);
}

void main() {
  for (final s in shotSizes) {
    testWidgets('Permissions, all set — ${s.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await _shoot(
        tester,
        s,
        'sms-perm-all-set',
        FakeSmsApp(),
        FakePermissions(Access.granted, contacts: true)..phone = true,
      );
    });

    testWidgets(
      'Permissions, not default — ${s.name}',
      skip: shotsSkip != null,
      (tester) async {
        await _shoot(
          tester,
          s,
          'sms-perm-not-default',
          FakeSmsApp(isDefaultApp: false)..notifState = _notif(app: false),
          FakePermissions(Access.granted),
        );
      },
    );

    testWidgets(
      'Permissions, notifications off — ${s.name}',
      skip: shotsSkip != null,
      (tester) async {
        await _shoot(
          tester,
          s,
          'sms-perm-notif-off',
          FakeSmsApp()..notifState = _notif(messages: false),
          FakePermissions(Access.granted, contacts: true),
        );
      },
    );

    testWidgets('Inbox, quiet card — ${s.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await loadShotFonts();
      setShotView(tester, s);
      final now = DateTime.now().millisecondsSinceEpoch;
      final phone = FakePhone([
        sms(1, '+919811100022', 'Are you home?', date: now - 300000),
        sms(2, 'AX-EXBANK-T', 'Your OTP is 553201', date: now - 60000),
      ]);
      final app = FakeSmsApp()
        ..phone = phone
        ..notifState = _notif(app: false);
      final db = SiftDb(NativeDatabase.memory());
      final repo = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => false,
        sort: sortHere,
        app: app,
      );
      await tester.runAsync(repo.sync);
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
      await takeShot(tester, 'sms-perm-inbox-quiet', s);
      await tester.pumpWidget(const SizedBox());
      final closing = db.close();
      await tester.pump(const Duration(seconds: 1));
      await closing;
    });
  }
}
