// Deleting from the chat list, pictured: picking chats, the confirm for one and for several, and the bar
// after it (made-up messages only). Runs only with
// --dart-define=UI_SHOTS=<dir>.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_screen.dart';

import '../support/fakes.dart';
import 'shots.dart';

void main() {
  for (final s in shotSizes) {
    testWidgets(
      'Delete a chat from the list — ${s.name}',
      skip: shotsSkip != null,
      (tester) async {
        await loadShotFonts();
        setShotView(tester, s);
        final now = DateTime.now().millisecondsSinceEpoch;
        final phone = FakePhone([
          sms(1, '+919811100022', 'Are you home?', date: now - 600000),
          sms(2, '+919811100022', 'Yes', type: 2, date: now - 540000),
          sms(3, '+919811100022', 'Coming at 7', date: now - 300000),
          sms(4, '+919822200033', 'Call me when free', date: now - 120000),
        ]);
        final app = FakeSmsApp()..phone = phone;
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
        await tester.longPress(find.text('+919811100022'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await takeShot(tester, 'sms-delete-confirm', s);
        await tester.tap(find.byKey(const ValueKey('confirm-delete')));
        await tester.pump(); // the bar's animation starts
        await tester.pump(const Duration(milliseconds: 500));
        await takeShot(tester, 'sms-delete-bar', s);
        await tester.pumpWidget(const SizedBox());
        final closing = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closing;
      },
    );
    testWidgets('Pick chats — ${s.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await loadShotFonts();
      setShotView(tester, s);
      final now = DateTime.now().millisecondsSinceEpoch;
      final phone = FakePhone([
        for (final (i, (from, body, read)) in const [
          ('AX-EXBANK-T', 'Your balance is Rs 500', true),
          ('AX-EXBANK-P', 'A card with no fee, apply now', false),
          ('VK-LOANSX-P', 'Loan offer up to Rs 5 lakh, apply now', false),
          ('VM-SHOPPY-P', 'Sale ends today: 60% off on shoes', true),
          ('AD-FOODIE-P', 'Flat 50% off your next order', false),
          ('JD-TRAVLR-P', 'Fly from Rs 1,999, book now', true),
          ('AX-PIZZAS-P', 'Buy 1 get 1 free this weekend', true),
          ('VM-GYMFIT-P', 'Join now, first month free offer', true),
          ('BZ-MOVIES-P', 'Offer: 2 tickets for the price of 1', false),
        ].indexed)
          sms(i + 1, from, body, date: now - 3600000 * (i + 1), read: read),
      ]);
      final app = FakeSmsApp()..phone = phone;
      final db = SiftDb(NativeDatabase.memory());
      final repo = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => false,
        sort: sortHere,
        app: app,
      );
      await tester.runAsync(() async {
        await repo.sync();
        await repo.saveLastTab('promotions');
      });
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
      await takeShot(tester, 'sms-pick-0-list', s);
      await tester.longPress(find.text('AX-EXBANK-P'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('VK-LOANSX-P'));
      await tester.tap(find.text('AD-FOODIE-P'));
      await tester.pumpAndSettle();
      await takeShot(tester, 'sms-pick-1-ticked', s);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await takeShot(tester, 'sms-pick-2-confirm', s);
      await tester.tap(find.byKey(const ValueKey('confirm-delete')));
      await tester.pump(); // the bar's animation starts
      await tester.pump(const Duration(milliseconds: 500));
      await takeShot(tester, 'sms-pick-3-bar', s);
      await tester.pumpWidget(const SizedBox());
      final closing = db.close();
      await tester.pump(const Duration(seconds: 1));
      await closing;
    });
  }
}
