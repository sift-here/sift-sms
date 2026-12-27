// The Messages Permissions screen.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/sms_app.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/ui/app_name.dart';
import 'package:sift_sms/shell/look/parts.dart' show SetRow;
import 'package:sift_sms/features/sms/ui/sms_permissions_screen.dart';

import 'support/fakes.dart';

SmsNotifState notif({
  bool app = true,
  bool messages = true,
  bool codes = true,
  bool canAsk = true,
}) => SmsNotifState(
  appAllowed: app,
  messagesOn: messages,
  codesOn: codes,
  canAsk: canAsk,
);

FakePermissions perms({
  Access sms = Access.granted,
  bool contacts = true,
  bool phone = true,
}) => FakePermissions(sms, contacts: contacts)..phone = phone;

Future<void> open(
  WidgetTester tester,
  FakePermissions permissions,
  FakeSmsApp? app,
) async {
  // Tall, so the lazy list builds every card.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: SmsPermissionsScreen(permissions: permissions, app: app),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> resume(WidgetTester tester) async {
  for (final s in const [
    AppLifecycleState.resumed,
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(s);
  }
  await tester.pumpAndSettle();
}

/// The button with [label].
Finder button(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);

/// The button at the bottom, which fixes the first thing that is missing.
const fix = ValueKey('perm-fix');
const allSet = ValueKey('perm-all-set');

/// The state in the line titled [title].
Finder inRow(String title, String state) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(SetRow)),
  matching: find.text(state),
);

void main() {
  testWidgets(
    'everything on: the all-set line, every line On, nothing to fix',
    (tester) async {
      await open(tester, perms(), FakeSmsApp());
      expect(find.text('Permissions'), findsOneWidget); // the title
      expect(find.byKey(allSet), findsOneWidget);
      expect(
        find.text('All set: new messages reach you in $siftSms.'),
        findsOne,
      );
      for (final row in const [
        'SMS access',
        'Default SMS app',
        'Messages',
        'OTPs',
        'Contacts',
        'Phone',
      ]) {
        expect(inRow(row, 'On'), findsOneWidget, reason: row);
      }
      expect(find.text('Needed'), findsNothing);
      expect(find.byKey(fix), findsNothing);
      expect(button('Allow'), findsNothing);
      expect(find.text('Example'), findsNothing);
    },
  );

  testWidgets('SMS access off comes first: the button asks; refused for good, '
      'it opens App info', (tester) async {
    final p = perms(sms: Access.denied);
    // Something else is missing too.
    await open(tester, p, FakeSmsApp(isDefaultApp: false));
    expect(find.byKey(allSet), findsNothing);
    expect(inRow('SMS access', 'Needed'), findsOneWidget);
    expect(
      find.text(
        'So $siftSms can read your messages and sort them. Nothing leaves the '
        'phone.',
      ),
      findsOneWidget,
    );
    await tester.tap(button('Allow SMS access'));
    await tester.pumpAndSettle();
    expect(p.requests, 1);

    p.sms = Access.permanentlyDenied;
    await resume(tester);
    expect(button('Allow SMS access'), findsNothing);
    await tester.tap(button('Open App info'));
    await tester.pumpAndSettle();
    expect(p.settingsOpened, 1);
  });

  testWidgets('not the SMS app: never Needed, the button offers the switch; '
      'notifications say they matter later', (tester) async {
    final app = FakeSmsApp(isDefaultApp: false)
      ..grant = false
      ..notifState = notif(app: false);
    await open(tester, perms(), app);
    expect(inRow('Default SMS app', 'Not yet'), findsOneWidget);
    expect(inRow('Messages', 'Off'), findsOneWidget);
    expect(
      find.text('Matters once $siftSms is your SMS app'),
      findsNWidgets(2),
    );
    expect(find.byKey(allSet), findsNothing);
    expect(find.text('Needed'), findsNothing);
    expect(find.byIcon(Icons.warning_amber), findsNothing); // no red
    await tester.tap(button('Switch to $siftSms'));
    await tester.pumpAndSettle();
    expect(app.requests, 1);
    expect(inRow('Default SMS app', 'Not yet'), findsOneWidget); // refused
  });

  testWidgets('not the SMS app, a channel off: that line reads Off, the other '
      'On, no picture', (tester) async {
    await open(
      tester,
      perms(),
      FakeSmsApp(isDefaultApp: false)..notifState = notif(messages: false),
    );
    expect(inRow('Messages', 'Off'), findsOneWidget);
    expect(inRow('OTPs', 'On'), findsOneWidget);
    expect(find.text('Example'), findsNothing);
  });

  testWidgets('the SMS app: its line opens the default apps page, the way '
      'back to another app', (tester) async {
    final app = FakeSmsApp();
    await open(tester, perms(), app);
    await tester.tap(find.text('Tap to choose another app'));
    await tester.pumpAndSettle();
    expect(app.settingsOpened, 1);
  });

  testWidgets('its notifications off: Needed on both, Turn on asks, no '
      'picture of a page that does not open', (tester) async {
    final p = perms();
    await open(tester, p, FakeSmsApp()..notifState = notif(app: false));
    expect(find.text('Needed'), findsNWidgets(2));
    expect(find.text('Not allowed yet'), findsNWidgets(2));
    expect(find.byKey(allSet), findsNothing);
    expect(find.text('Example'), findsNothing);
    await tester.tap(button('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(p.notificationAsks, 1);
  });

  testWidgets('the messages channel off: Needed there only, the picture names '
      'it as Android does, Turn on opens it', (tester) async {
    final app = FakeSmsApp()..notifState = notif(messages: false);
    await open(tester, perms(), app);
    expect(inRow('Messages', 'Needed'), findsOneWidget);
    expect(inRow('Messages', 'Off in phone settings'), findsOneWidget);
    expect(inRow('OTPs', 'On'), findsOneWidget);
    expect(find.byKey(allSet), findsNothing);
    expect(find.text('Example'), findsOneWidget);
    expect(find.text('Switch Messages on'), findsOneWidget);
    await tester.tap(button('Turn on messages'));
    await tester.pumpAndSettle();
    expect(app.channelsOpened, ['messages']);
  });

  testWidgets('only codes off: the otp channel', (tester) async {
    final app = FakeSmsApp()..notifState = notif(codes: false);
    await open(tester, perms(), app);
    expect(inRow('OTPs', 'Needed'), findsOneWidget);
    expect(find.text('Switch OTPs on'), findsOneWidget);
    await tester.tap(button('Turn on OTPs'));
    await tester.pumpAndSettle();
    expect(app.channelsOpened, ['otp']);
  });

  testWidgets('both channels off: one step for both, and Turn on opens the '
      'page that lists them all', (tester) async {
    final app = FakeSmsApp()..notifState = notif(messages: false, codes: false);
    await open(tester, perms(), app);
    expect(find.text('Switch Messages and OTPs on'), findsOneWidget);
    await tester.tap(button('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(app.notificationPagesOpened, 1);
    expect(app.channelsOpened, isEmpty);
  });

  testWidgets('Android before 13: Turn on opens the notification page, no ask, '
      'and the picture shows its switch', (tester) async {
    final p = perms();
    final app = FakeSmsApp()..notifState = notif(app: false, canAsk: false);
    await open(tester, p, app);
    expect(find.text('Switch All notifications on'), findsOneWidget);
    await tester.tap(button('Turn on notifications'));
    await tester.pumpAndSettle();
    expect(p.notificationAsks, 0);
    expect(app.notificationPagesOpened, 1);
  });

  testWidgets('Contacts and Phone off: never Needed, each has its Allow', (
    tester,
  ) async {
    final p = perms(contacts: false, phone: false);
    await open(tester, p, FakeSmsApp());
    expect(find.text('Good to have'), findsOneWidget);
    expect(find.text('Needed'), findsNothing);
    expect(find.byKey(allSet), findsOneWidget); // they don't count
    expect(find.text('So you see names instead of numbers.'), findsOneWidget);
    final allow = button('Allow');
    expect(allow, findsNWidgets(2));
    await tester.tap(allow.at(0));
    await tester.pumpAndSettle();
    expect(p.contactRequests, 1);
    await tester.tap(allow.at(1));
    await tester.pumpAndSettle();
    expect(p.phoneRequests, 1);
  });

  testWidgets('coming back re-reads', (tester) async {
    final app = FakeSmsApp()..notifState = notif(messages: false);
    await open(tester, perms(), app);
    expect(inRow('Messages', 'Needed'), findsOneWidget);
    app.notifState = notif(); // fixed in Android's settings
    await resume(tester);
    expect(inRow('Messages', 'On'), findsOneWidget);
    expect(find.byKey(allSet), findsOneWidget);
    expect(find.byKey(fix), findsNothing);
  });

  testWidgets('an action that throws says so', (tester) async {
    final app = FakeSmsApp()..failActions = true;
    await open(tester, perms(), app);
    await tester.tap(find.text('Default SMS app'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t open that setting'), findsOneWidget);
    expect(app.settingsOpened, 1);
  });

  testWidgets('a throwing ask says so too', (tester) async {
    final p = perms(phone: false)..failActions = true;
    await open(tester, p, FakeSmsApp());
    await tester.tap(button('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t open that setting'), findsOneWidget);
  });

  testWidgets('notifications unreadable: only those lines go, the rest stays', (
    tester,
  ) async {
    await open(tester, perms(), FakeSmsApp()..failNotificationState = true);
    expect(find.text('Can’t read the permissions'), findsNothing);
    expect(find.text('Notifications'), findsNothing);
    expect(find.byKey(allSet), findsNothing);
    expect(find.text('Default SMS app'), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);
  });

  testWidgets('SMS access unreadable: says so instead of guessing', (
    tester,
  ) async {
    await open(tester, _ThrowingPermissions(), FakeSmsApp());
    expect(find.text('Can’t read the permissions'), findsOneWidget);
  });
}

class _ThrowingPermissions extends FakePermissions {
  _ThrowingPermissions() : super(Access.granted);

  @override
  Future<Access> smsStatus() async => throw StateError('no');
}
