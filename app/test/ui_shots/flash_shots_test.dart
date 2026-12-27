// Flash SMS, pictured (made-up messages only).
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/conversation/conversation_screen.dart';
import 'package:sift_sms/features/sms/ui/info/flash_screen.dart';

import '../support/fakes.dart';
import 'shots.dart';

void main() {
  for (final s in shotSizes) {
    testWidgets('Flash SMS — ${s.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await loadShotFonts();
      setShotView(tester, s);
      final now = DateTime.now().millisecondsSinceEpoch;
      final phone = FakePhone([
        sms(1, '+919811100022', 'Are you home?', date: now - 300000),
        sms(2, '+919811100022', 'Yes', type: 2, date: now - 240000),
        sms(
          3,
          '+919811100022',
          'Your data pack ends today. Recharge to keep browsing.',
          date: now - 60000,
        ),
      ]);
      final app = FakeSmsApp()
        ..phone = phone
        ..flash.add((id: 3, date: now - 60000));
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
          ConversationScreen(
            repository: repo,
            senderKey: '9811100022',
            title: '+919811100022',
          ),
          s,
        ),
      );
      await tester.pumpAndSettle();
      await takeShot(tester, 'flash-chat', s);
      await tester.tap(find.textContaining('data pack', findRichText: true));
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      await takeShot(tester, 'flash-chat-tapped', s);
      await tester.pumpWidget(
        shotApp(FlashScreen(repository: repo, openMessage: (_) {}), s),
      );
      await tester.pumpAndSettle();
      await takeShot(tester, 'flash-list', s);
      await tester.pumpWidget(const SizedBox());
      final closing = db.close();
      await tester.pump(const Duration(seconds: 1));
      await closing;
    });
  }
}
