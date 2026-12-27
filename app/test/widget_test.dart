import 'dart:async';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/app_name.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_screen.dart';
import 'package:sift_sms/features/sms/ui/sms_permissions_screen.dart';
import 'package:sift_sms/features/sms/ui/delete_undo.dart';
import 'package:sift_sms/features/sms/ui/info/flash_screen.dart';
import 'package:sift_sms/features/sms/ui/info/old_otps_screen.dart';
import 'package:sift_sms/features/sms/ui/info/sync_info_screen.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_tabs.dart';
import 'package:sift_sms/features/sms/ui/inbox/selection_bar.dart';
import 'package:sift_sms/features/sms/ui/compose/compose_screen.dart';
import 'package:sift_sms/shell/look/look.dart';
import 'package:sift_sms/shell/look/parts.dart';
import 'package:sift_sms/features/sms/ui/sender_row.dart';
import 'package:sift_sms/shell/look/when.dart' as times;
import 'package:sift_sms/features/sms/ui/contact_card.dart';
import 'package:sift_sms/features/sms/ui/conversation/conversation_screen.dart';
import 'package:sift_sms/features/sms/ui/search/search_tile.dart';
import 'package:sift_sms/messages_app.dart';
import 'package:sift_sms/shell/launch_targets.dart';

import 'support/fakes.dart';

/// Opens Messages on a fresh in-memory database. Sorting stays on the test's
/// own event loop (no isolate) so fake time can drive it.
Future<SiftDb> openMessages(
  WidgetTester tester,
  FakePhone phone,
  FakePermissions permissions,
) async {
  final db = SiftDb(NativeDatabase.memory());
  _open.add(db);
  final repository = SmsRepository(
    db,
    phone,
    contactsAllowed: permissions.contactsGranted,
    sort: sortHere,
  );
  await tester.pumpWidget(
    MessagesApp(
      smsDeps: () => (repository: repository, permissions: permissions),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

final _open = <SiftDb>[];

/// `testWidgets` that closes the databases it opened before Flutter checks
/// for pending timers (which happens before tear-down). Drift's close waits on
/// work queued in fake time, so time is pumped while it closes.
void testSift(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    try {
      await body(tester);
    } finally {
      // Runs on failure too, so a failed test cannot leave its database for
      // the next test to close in a different fake-time zone.
      await tester.pumpWidget(const SizedBox());
      for (final db in _open) {
        final closing = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closing;
      }
      _open.clear();
    }
  });
}

/// Launcher-entry targets driven by the test.
class FakeLaunch extends LaunchTargets {
  FakeLaunch([this.initial]);

  String? initial;
  void Function(String target)? onOpen;

  /// Delivered from inside `listen`, i.e. before the first frame — like an
  /// `open` the channel buffered during start-up.
  String? early;

  @override
  Future<String?> take() async {
    final t = initial;
    initial = null;
    return t;
  }

  @override
  void listen(void Function(String target) onOpen) {
    this.onOpen = onOpen;
    if (early case final t?) onOpen(t);
  }

  @override
  void stop(void Function(String target) onOpen) => this.onOpen = null;

  /// Times Sift SMS asked to leave (Back on the bottom Messages).
  int leaves = 0;

  @override
  Future<void> leave() async => leaves++;
}

/// Starts Sift SMS on a fresh in-memory database without tapping anything.
Future<void> startSift(WidgetTester tester, LaunchTargets launch) async {
  final db = SiftDb(NativeDatabase.memory());
  _open.add(db);
  final permissions = FakePermissions(Access.granted);
  final repository = SmsRepository(
    db,
    FakePhone([sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201')]),
    contactsAllowed: permissions.contactsGranted,
    sort: sortHere,
  );
  await tester.pumpWidget(
    MessagesApp(
      smsDeps: () => (repository: repository, permissions: permissions),
      launch: launch,
    ),
  );
  await tester.pumpAndSettle();
}

/// Sift SMS goes out of sight and comes back (valid lifecycle steps only).
Future<void> hideAndReturn(WidgetTester tester) async {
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

const switchNote = ValueKey('switch-note');
const quietNote = ValueKey('quiet-note');

/// Taps a tab in the bottom bar.
Future<void> showTab(WidgetTester tester, String label) async {
  final tab = InboxTab.values.firstWhere((t) => t.label == label);
  await tester.tap(
    find.descendant(
      of: find.byType(InboxTabs),
      matching: find.byKey(ValueKey(tab)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testSift('Sift SMS opens on the inbox', (tester) async {
    await startSift(tester, FakeLaunch());
    expect(find.byType(InboxScreen), findsOneWidget);
    expect(find.byType(BackButton), findsNothing); // nothing under it
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('a message notification while Sift SMS is open keeps the one '
      'inbox', (tester) async {
    final launch = FakeLaunch();
    await startSift(tester, launch);
    final first = tester.state(find.byType(InboxScreen));

    launch.onOpen!(LaunchTargets.sms);
    await tester.pumpAndSettle();
    launch.onOpen!(LaunchTargets.sms); // tapped again: the same screen stays
    await tester.pumpAndSettle();
    expect(find.byType(InboxScreen), findsOneWidget);
    expect(tester.state(find.byType(InboxScreen)), same(first));
    expect(find.byType(BackButton), findsNothing);
  });

  testSift('Back on the inbox leaves Sift SMS; the inbox is still there when '
      'you come back', (tester) async {
    final launch = FakeLaunch();
    await startSift(tester, launch);
    final first = tester.state(find.byType(InboxScreen));

    await tester.binding.handlePopRoute(); // Android Back
    await tester.pumpAndSettle();
    expect(launch.leaves, 1);
    expect(find.byType(InboxScreen), findsOneWidget); // nothing to go to

    await hideAndReturn(tester);
    expect(tester.state(find.byType(InboxScreen)), same(first));
  });

  testSift('an sms: link opens the new-message screen on top of the inbox; '
      'Back returns to the inbox', (tester) async {
    final launch = FakeLaunch('compose:${Uri.encodeComponent('+91 98')}:hi');
    await startSift(tester, launch);
    expect(find.byType(ComposeScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(ComposeScreen), findsNothing);
    expect(find.byType(InboxScreen), findsOneWidget);
    expect(launch.leaves, 0);
  });

  testSift('started from a message notification: the inbox, nothing under '
      'it', (tester) async {
    final launch = FakeLaunch(LaunchTargets.sms);
    await startSift(tester, launch);
    expect(find.byType(InboxScreen), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testSift('an sms: link over another screen: that screen goes, the new '
      'message opens on top of the inbox', (tester) async {
    final launch = FakeLaunch();
    await startSift(tester, launch);
    final first = tester.state(find.byType(InboxScreen));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const Text('detail'))),
    );
    await tester.pumpAndSettle();

    launch.onOpen!('compose:123:');
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsNothing);
    expect(find.byType(ComposeScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(InboxScreen)), same(first));
  });

  testSift('an open delivered before the first frame is not lost', (
    tester,
  ) async {
    await startSift(tester, FakeLaunch()..early = 'compose:123:');
    expect(find.byType(ComposeScreen), findsOneWidget);
  });

  testSift('"Sift SMS" over another screen returns to Messages, keeping it', (
    tester,
  ) async {
    final launch = FakeLaunch(LaunchTargets.sms);
    await startSift(tester, launch);
    final first = tester.state(find.byType(InboxScreen));
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    // e.g. a conversation; popped by the open below, never awaited
    unawaited(
      nav.push(MaterialPageRoute<void>(builder: (_) => const Text('detail'))),
    );
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsOneWidget);

    launch.onOpen!(LaunchTargets.sms);
    await tester.pumpAndSettle();
    expect(find.text('detail'), findsNothing);
    expect(tester.state(find.byType(InboxScreen)), same(first));
  });

  testSift('the real channel: an open from Android shows its screen; after '
      'Sift SMS closes, its handler is gone', (tester) async {
    const channel = MethodChannel('sift/launch');
    final messenger = tester.binding.defaultBinaryMessenger;
    Future<void> openFromAndroid() => messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('open', 'compose:123:')),
      (_) {},
    );
    addTearDown(() => LaunchTargets.resetForTest(channel));

    await startSift(tester, LaunchTargets()); // take(): no Android side → null
    expect(find.byType(ComposeScreen), findsNothing);

    await openFromAndroid();
    await tester.pumpAndSettle();
    expect(find.byType(ComposeScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox()); // the app disposed → stop
    var answered = false;
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('open', 'sms')),
      (reply) => answered = reply != null,
    );
    expect(answered, isFalse); // no handler left to answer
  });

  testSift('an unknown target is ignored', (tester) async {
    for (final t in ['notes', 'notif']) {
      final launch = FakeLaunch(t);
      await startSift(tester, launch);
      expect(find.byType(InboxScreen), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      await tester.pumpWidget(const SizedBox()); // a fresh app next round
    }
  });

  testSift('the app is called Sift SMS', (tester) async {
    await startSift(tester, FakeLaunch());
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
      'Sift SMS',
    );
  });

  testSift('without access it explains and asks; granting syncs', (
    tester,
  ) async {
    await openMessages(
      tester,
      FakePhone([sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201')]),
      FakePermissions(Access.denied, afterRequest: Access.granted),
    );
    expect(find.text('Allow access'), findsOneWidget);
    await tester.tap(find.text('Allow access'));
    await tester.pumpAndSettle();
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('a resume while the permission dialog is up does not sync twice', (
    tester,
  ) async {
    final phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'hello')]);
    late FakePermissions perms;
    perms = FakePermissions(
      Access.denied,
      afterRequest: Access.granted,
      duringRequest: () {
        // On a real phone access already reads "granted" when the app
        // resumes behind the closing dialog.
        perms.sms = Access.granted;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      },
    );
    await openMessages(tester, phone, perms);
    await tester.tap(find.text('Allow access'));
    await tester.pumpAndSettle();
    expect(phone.idStateCalls, 1);
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('SMS access refused for good: the note says how, Open App info '
      'opens it on the first tap, and coming back with access reads the '
      'messages', (tester) async {
    final perms = FakePermissions(Access.permanentlyDenied);
    await openMessages(
      tester,
      FakePhone([sms(1, 'AX-HDFCBK-T', 'hello')]),
      perms,
    );
    expect(find.text('SMS access is off'), findsOneWidget);
    await tester.tap(find.text('Open App info')); // in view without scrolling
    await tester.pumpAndSettle();
    expect(perms.settingsOpened, 1);
    expect(perms.requests, 0); // no ask in between
    perms.sms = Access.granted;
    await hideAndReturn(tester);
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('each tab lists its own conversations; contacts show names', (
    tester,
  ) async {
    await openMessages(
      tester,
      FakePhone(
        [
          sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201. Valid for 10 mins'),
          sms(2, 'AD-MYNTRA-P', 'Flat 50% off. Shop now'),
          sms(3, '+919000012345', 'Reached home'),
        ],
        contacts: {'9000012345': 'Asha'},
      ),
      FakePermissions(Access.granted, contacts: true),
    );
    // First run opens on Personal.
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Reached home'), findsOneWidget); // snippet
    expect(find.text('AX-HDFCBK-T'), findsNothing);
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
    expect(find.text('Asha'), findsNothing);
    await showTab(tester, 'Offers');
    expect(find.text('AD-MYNTRA-P'), findsOneWidget);
    await showTab(tester, 'Starred');
    expect(find.text('Nothing starred yet'), findsOneWidget);
  });

  testSift('an empty phone says so', (tester) async {
    await openMessages(tester, FakePhone([]), FakePermissions(Access.granted));
    expect(find.text('No personal messages'), findsOneWidget);
  });

  testSift('a failed sync offers Try again, which recovers', (tester) async {
    final phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'hi')], failReads: 1);
    await openMessages(tester, phone, FakePermissions(Access.granted));
    expect(
      find.text('Could not read new messages from the phone'),
      findsOneWidget,
    );
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(
      find.text('Could not read new messages from the phone'),
      findsNothing,
    );
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('a change on the phone shows up without reopening', (tester) async {
    final phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'first')]);
    await openMessages(tester, phone, FakePermissions(Access.granted));
    await showTab(tester, 'Transactional');
    phone.store[2] = sms(2, 'VM-AXISBK-T', 'second');
    phone.change();
    await tester.pumpAndSettle();
    expect(find.text('VM-AXISBK-T'), findsOneWidget);
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
  });

  testSift('drafts never appear in the list', (tester) async {
    await openMessages(
      tester,
      FakePhone([
        sms(1, 'AX-HDFCBK-T', 'kept'),
        sms(2, 'AX-DRAFT-T', 'draft', type: 3),
      ]),
      FakePermissions(Access.granted),
    );
    await showTab(tester, 'Transactional');
    expect(find.text('AX-HDFCBK-T'), findsOneWidget);
    expect(find.text('AX-DRAFT-T'), findsNothing);
  });

  testSift('a change while in the background waits for the return', (
    tester,
  ) async {
    final phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'first')]);
    await openMessages(tester, phone, FakePermissions(Access.granted));
    await showTab(tester, 'Transactional');
    final before = phone.idStateCalls;
    // Step through each state, as the engine does.
    for (final s in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    phone.store[2] = sms(2, 'VM-AXISBK-T', 'second');
    phone.change();
    await tester.pumpAndSettle();
    expect(phone.idStateCalls, before, reason: 'no sync while away');
    for (final s in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pumpAndSettle();
    expect(find.text('VM-AXISBK-T'), findsOneWidget);
  });

  // ---- Conversation screen ------------------------------------

  const longBody =
      'Dear Customer, your credit card statement for card XX1234 is ready. '
      'Total due Rs.10,000.00, minimum due Rs.500.00, payment due date '
      '05-01-2026. Pay on time to avoid late fees and interest. For details '
      'log in to net banking or the mobile app. This is a system generated '
      'message, please do not reply. END-OF-BODY';

  testSift('tapping a message opens its sender, every message in full', (
    tester,
  ) async {
    final day1 = DateTime(2026, 11, 18, 10).millisecondsSinceEpoch;
    final day2 = DateTime(2026, 11, 19, 9, 30).millisecondsSinceEpoch;
    await openMessages(
      tester,
      FakePhone([
        sms(1, 'AX-HDFCBK-T', longBody, date: day1),
        sms(
          2,
          'VM-HDFCBK-S',
          'Your OTP is 553201. Valid for 10 mins',
          date: day2,
        ),
        sms(3, 'AD-MYNTRA-P', 'Flat 50% off. Shop now', date: day2),
      ]),
      FakePermissions(Access.granted),
    );
    await showTab(tester, 'Transactional');
    // One row for both routes, titled by the latest message's address.
    expect(find.text('AX-HDFCBK-T'), findsNothing);
    await tester.tap(find.text('VM-HDFCBK-S'));
    await tester.pumpAndSettle();

    expect(find.byType(ConversationScreen), findsOneWidget);
    final body = find.textContaining('END-OF-BODY', findRichText: true);
    expect(body, findsOneWidget);
    // Shown whole: no line limit, nothing cut off (the bug in the old list).
    final paragraph = tester.renderObject<RenderParagraph>(body);
    expect(paragraph.maxLines, isNull);
    expect(paragraph.didExceedMaxLines, isFalse);
    // Same sender on another route (VM-…-S) is the same conversation.
    expect(find.textContaining('553201', findRichText: true), findsWidgets);
    expect(find.text('553201'), findsOneWidget); // its code, to copy
    expect(find.textContaining('MYNTRA', findRichText: true), findsNothing);
    // Day dividers, labelled against today's date as the screen does (fixed
    // strings broke on 20 Nov 2026 as "Yesterday", and would from 2027).
    expect(find.text(times.day(day1)), findsOneWidget);
    expect(find.text(times.day(day2)), findsOneWidget);
  });

  testSift("a person's thread shows both sides, mine on the right", (
    tester,
  ) async {
    await openMessages(
      tester,
      FakePhone([
        sms(1, '+919000012345', 'Reached home?'),
        sms(2, '9000012345', 'On my way', type: 2),
      ]),
      FakePermissions(Access.granted),
    );
    await tester.tap(find.text('You: On my way')); // my reply is the latest
    await tester.pumpAndSettle();
    final theirs = tester.getTopLeft(
      find.textContaining('Reached home?', findRichText: true),
    );
    final mine = tester.getTopLeft(
      find.textContaining('On my way', findRichText: true),
    );
    expect(mine.dx, greaterThan(theirs.dx));
  });

  Future<List<Uri>> openThread(
    WidgetTester tester,
    String body, {
    bool canOpen = true,
    bool opensThrow = false,
    FakePhone? phone,
    void Function(SmsRepository repository)? onRepository,
    TextSharer? share,
    int? anchorId,
  }) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final repository = SmsRepository(
      db,
      phone ?? FakePhone([sms(1, 'AX-HDFCBK-T', body)]),
      contactsAllowed: () async => false,
      sort: sortHere,
    );
    onRepository?.call(repository);
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          repository: repository,
          senderKey: 'HDFCBK',
          title: 'AX-HDFCBK-T',
          anchorId: anchorId,
          share: share ?? (_) async {},
          openLink: (uri) async {
            opened.add(uri);
            // The real url_launcher throws when no app can open it.
            if (opensThrow) {
              throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
            }
            return canOpen;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  testSift('a link in a message opens in another app', (tester) async {
    final opened = await openThread(
      tester,
      'Track your card at https://bit.ly/3abcD. Call 1800 123 4567',
    );
    await tester.tapOnText(find.textRange.ofSubstring('bit.ly/3abcD'));
    await tester.pumpAndSettle();
    // A number opens what can be done with it.
    await tester.tapOnText(find.textRange.ofSubstring('1800 123 4567'));
    await tester.pumpAndSettle();
    expect(find.text('From AX-HDFCBK-T’s message'), findsOneWidget);
    expect(opened, hasLength(1));
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    expect(opened, [
      Uri.parse('https://bit.ly/3abcD'),
      Uri.parse('tel:18001234567'),
    ]);
  });

  testSift('a link no app can open says so', (tester) async {
    await openThread(tester, 'See https://bit.ly/3abcD', canOpen: false);
    await tester.tapOnText(find.textRange.ofSubstring('bit.ly/3abcD'));
    await tester.pump();
    expect(find.text('No app on this phone can open that'), findsOneWidget);
  });

  testSift('a link whose opening throws says so too', (tester) async {
    await openThread(tester, 'See https://bit.ly/3abcD', opensThrow: true);
    await tester.tapOnText(find.textRange.ofSubstring('bit.ly/3abcD'));
    await tester.pump();
    expect(find.text('No app on this phone can open that'), findsOneWidget);
  });

  testSift('a message arriving while the thread is open appears; the older '
      'bubbles keep their state', (tester) async {
    final day = DateTime(2026, 11, 20);
    final phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'first one', date: day.millisecondsSinceEpoch),
    ]);
    late SmsRepository repository;
    await openThread(
      tester,
      '',
      phone: phone,
      onRepository: (r) => repository = r,
    );
    final firstBubble = find.ancestor(
      of: find.textContaining('first one', findRichText: true),
      matching: find.byKey(const ValueKey(1)),
    );
    final before = tester.state(firstBubble);

    phone.store[2] = sms(
      2,
      'VM-HDFCBK-S',
      'second one',
      date: day.add(const Duration(hours: 1)).millisecondsSinceEpoch,
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;

    expect(
      find.textContaining('second one', findRichText: true),
      findsOneWidget,
    );
    expect(tester.state(firstBubble), same(before));
  });

  testSift('senders with no usable address are not merged into one thread', (
    tester,
  ) async {
    final a = sms(1, '', 'from nobody one');
    final b = SmsMessage(
      id: 2,
      threadId: 99,
      address: '',
      body: 'from nobody two',
      date: a.date + 1,
      type: 1,
      read: true,
    );
    await openMessages(
      tester,
      FakePhone([a, b]),
      FakePermissions(Access.granted),
    );
    await showTab(tester, 'Transactional'); // a header with no route suffix
    expect(find.text('Unknown sender'), findsNWidgets(2)); // two rows
    await tester.tap(find.text('from nobody one'));
    await tester.pumpAndSettle();
    expect(find.text('Unknown sender'), findsOneWidget);
    expect(
      find.textContaining('from nobody one', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('from nobody two', findRichText: true),
      findsNothing,
    );
  });

  // ---- Chip tabs, last tab, unread, paging ---------------

  /// Sift SMS on [db] (kept across restarts by the caller), opened on Messages.
  Future<void> openOn(WidgetTester tester, SiftDb db, FakePhone phone) async {
    final permissions = FakePermissions(Access.granted);
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: permissions.contactsGranted,
      sort: sortHere,
    );
    await tester.pumpWidget(
      MessagesApp(
        key: UniqueKey(), // a fresh app, like a restart
        smsDeps: () => (repository: repository, permissions: permissions),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Unread messages the bar shows on [tab].
  int unreadOn(WidgetTester tester, InboxTab tab) =>
      tester.widget<InboxTabs>(find.byType(InboxTabs)).unread[tab] ?? 0;

  InboxTab selectedTab(WidgetTester tester) =>
      tester.widget<InboxTabs>(find.byType(InboxTabs)).selected;

  testSift('the last tab used comes back after a restart', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone([
      sms(1, 'AD-MYNTRA-P', 'Flat 50% off. Shop now'),
      sms(2, '+919000012345', 'Reached home'),
    ]);
    await openOn(tester, db, phone);
    expect(selectedTab(tester), InboxTab.personal);
    await showTab(tester, 'Offers');

    await openOn(tester, db, phone);
    expect(selectedTab(tester), InboxTab.promotions);
    expect(find.text('AD-MYNTRA-P'), findsOneWidget);
    expect(find.text('Reached home'), findsNothing);
  });

  testSift('unread shows as a count on the tab and on the row; '
      'opening the conversation clears both', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 111111', read: false),
      sms(2, 'VM-HDFCBK-S', 'Your OTP is 222222', read: false),
      sms(3, '+919000012345', 'Reached home'), // read on the phone
    ]);
    await openOn(tester, db, phone);
    expect(unreadOn(tester, InboxTab.transactions), 2);
    expect(unreadOn(tester, InboxTab.personal), 0);
    expect(unreadOn(tester, InboxTab.starred), 0);

    await showTab(tester, 'Transactional');
    // On Transactional and on the row; All shows no count.
    expect(find.text('2'), findsNWidgets(2));
    await tester.tap(find.text('VM-HDFCBK-S'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('2'), findsNothing);
    expect(unreadOn(tester, InboxTab.transactions), 0);

    // A newer one is unread again.
    phone.store[4] = sms(
      4,
      'AX-HDFCBK-T',
      'Your OTP is 444444',
      read: false,
      date: DateTime(2026, 11, 21).millisecondsSinceEpoch,
    );
    phone.change();
    await tester.pumpAndSettle();
    expect(find.text('1'), findsNWidgets(2));
    expect(unreadOn(tester, InboxTab.transactions), 1);
  });

  testSift('a long tab loads a page at a time as you scroll', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final start = DateTime(2026, 11, 1).millisecondsSinceEpoch;
    const n = InboxScreen.pageSize * 2 + 10;
    await openOn(
      tester,
      db,
      FakePhone([
        for (var i = 1; i <= n; i++)
          // Oldest is +919800000001; each later one a minute newer.
          sms(
            i,
            '+9198${i.toString().padLeft(8, '0')}',
            'hi $i',
            date: start + i * 60000,
          ),
      ]),
    );
    expect(find.text('+919800000001'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('+919800000001'),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 200,
    );
    expect(find.text('+919800000001'), findsOneWidget);
  });

  for (final (width, text) in const [
    (300.0, 1.0),
    (360.0, 1.0),
    (360.0, 1.3),
    (360.0, 2.0),
    (411.0, 1.0),
  ]) {
    testSift('every tab is on screen, whole and at least 48 high, at '
        '$width with text ×$text', (tester) async {
      tester.view.physicalSize = Size(width * 3, 640 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openMessages(
        tester,
        FakePhone([sms(1, '+919000012345', 'Reached home')]),
        FakePermissions(Access.granted),
      );
      expect(tester.takeException(), isNull); // no overflow
      for (final tab in InboxTab.values) {
        final one = find.descendant(
          of: find.byType(InboxTabs),
          matching: find.byKey(ValueKey(tab)),
        );
        final box = tester.getRect(one);
        expect(box.left, greaterThanOrEqualTo(0), reason: tab.label);
        expect(box.right, lessThanOrEqualTo(width), reason: tab.label);
        expect(box.height, greaterThanOrEqualTo(48), reason: tab.label);
        final words = tester.getRect(
          find.descendant(
            of: one,
            matching: find.byWidgetPredicate(
              (w) => w is Text && (w.data == tab.label || w.data == tab.short),
            ),
          ),
        );
        expect(words.left, greaterThanOrEqualTo(box.left), reason: tab.label);
        expect(words.right, lessThanOrEqualTo(box.right), reason: tab.label);
      }
      // The list keeps half the screen. At ×2 the tests' very wide font puts
      // one tab on a line; the pictures check that size in the real one.
      if (text < 2) {
        expect(
          tester.getSize(find.byType(InboxTabs)).height,
          lessThan(640 / 2),
        );
      }
      await showTab(tester, 'Starred');
      expect(selectedTab(tester), InboxTab.starred);
    });
  }

  group('the tab bar', () {
    Finder tab(InboxTab t) => find.byKey(ValueKey(t));
    Finder inTab(InboxTab t, Finder what) =>
        find.descendant(of: tab(t), matching: what);

    // The app's own font sizes; the test font is about twice as wide.
    Future<void> bar(
      WidgetTester tester, {
      double width = 411,
      double text = 0.6,
      InboxTab open = InboxTab.transactions,
      Map<InboxTab, int> unread = const {},
    }) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(
        MaterialApp(
          theme: LookTheme.light(),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 800),
              textScaler: TextScaler.linear(text),
            ),
            child: Scaffold(
              bottomNavigationBar: InboxTabs(
                selected: open,
                unread: unread,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: '$width at $text');
    }

    const many = {
      InboxTab.personal: 19,
      InboxTab.transactions: 128,
      InboxTab.promotions: 69,
      InboxTab.all: 216,
      InboxTab.starred: 4,
    };

    testSift('each icon is over the middle of its name, on one line, and a '
        'count moves nothing', (tester) async {
      Map<InboxTab, (Rect, Rect)> places() => {
        for (final t in InboxTab.values)
          t: (
            tester.getRect(inTab(t, find.byType(Icon))),
            tester.getRect(inTab(t, find.byType(Text)).last),
          ),
      };
      await bar(tester);
      final none = places();
      await bar(tester, unread: many);
      expect(places(), none);
      for (final (icon, name) in none.values) {
        expect(icon.center.dx, moreOrLessEquals(name.center.dx));
      }
      expect({for (final (i, _) in none.values) i.center.dy}, hasLength(1));
      expect({for (final (_, n) in none.values) n.center.dy}, hasLength(1));
    });

    testSift('a number on Personal and Transactional, a dot on Offers, '
        'nothing on All and Starred', (tester) async {
      await bar(tester, unread: many);
      expect(find.byType(CountBadge), findsNWidgets(2));
      expect(inTab(InboxTab.personal, find.text('19')), findsOneWidget);
      expect(inTab(InboxTab.transactions, find.text('99+')), findsOneWidget);
      expect(find.byType(CountDot), findsOneWidget);
      expect(inTab(InboxTab.promotions, find.byType(CountDot)), findsOneWidget);
      // Read aloud: the dot says how many too.
      expect(find.bySemanticsLabel('Offers, 69 unread'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Transactional, 99+ unread'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('All'), findsOneWidget);
      expect(find.bySemanticsLabel('Starred'), findsOneWidget);

      await bar(tester);
      expect(find.byType(CountBadge), findsNothing);
      expect(find.byType(CountDot), findsNothing);
      expect(find.bySemanticsLabel('Offers'), findsOneWidget);
    });

    // The phone's font at the size [text] says: the test font is a square a
    // letter, Roboto's bold 0.47 of one. Up to 1.3, where the bar's text stops.
    double roboto(double text) => 0.47 * text;

    testSift('every count starts at the same corner of its icon, clear of the '
        'next icon and the screen’s edge, over the next tab’s shape', (
      tester,
    ) async {
      for (final text in const [1.0, 1.3]) {
        for (final width in const [280.0, 320.0, 360.0, 392.0, 411.0]) {
          for (final open in InboxTab.values) {
            await bar(
              tester,
              width: width,
              text: roboto(text),
              open: open,
              unread: const {
                InboxTab.personal: 128,
                InboxTab.transactions: 128,
              },
            );
            final why = '$open open, $width at $text';
            Rect count(InboxTab t) =>
                tester.getRect(inTab(t, find.byType(CountBadge)));
            Rect icon(InboxTab t) =>
                tester.getRect(inTab(t, find.byType(Icon)));
            final from = {
              for (final t in [InboxTab.personal, InboxTab.transactions])
                count(t).topLeft - icon(t).topLeft,
            };
            expect(from.first.dx, moreOrLessEquals(from.last.dx), reason: why);
            expect(from.first.dy, moreOrLessEquals(from.last.dy), reason: why);
            for (final t in [InboxTab.personal, InboxTab.transactions]) {
              final next = InboxTab.values[t.index + 1];
              expect(
                count(t).right,
                lessThanOrEqualTo(icon(next).left),
                reason: why,
              );
              if (open == next && width >= 360) {
                // Clear of the shape round the open one, too.
                final shape = tester.getRect(
                  inTab(next, find.byType(DecoratedBox)).first,
                );
                expect(shape.width, greaterThan(50));
                expect(count(t).right, lessThan(shape.left), reason: why);
              }
            }
          }
        }
      }
      // Drawn from the right, so that no tab lies over the count before it.
      final row = tester.widget<Row>(
        find.descendant(
          of: find.byType(InboxTabs),
          matching: find.byWidgetPredicate(
            (w) => w is Row && w.children.length == InboxTab.values.length,
          ),
        ),
      );
      expect(row.textDirection, TextDirection.rtl);
      expect(tester.getRect(tab(InboxTab.personal)).left, lessThan(10));
      expect(tester.getRect(tab(InboxTab.starred)).right, greaterThan(400));
    });

    testSift('one line, the icons equally far apart; Transactional in full '
        'where a fifth of the bar holds it, else Transc., read aloud in full '
        'either way', (tester) async {
      for (final text in const [1.0, 1.3]) {
        var short = false;
        for (var width = 900.0; width >= 280; width -= 20) {
          final why = '$width at $text';
          await bar(
            tester,
            width: width,
            text: roboto(text),
            unread: const {InboxTab.transactions: 3},
          );
          expect(
            {for (final t in InboxTab.values) tester.getCenter(tab(t)).dy},
            hasLength(1),
            reason: why,
          );
          for (final t in InboxTab.values) {
            final box = tester.getRect(tab(t));
            expect(box.width, greaterThanOrEqualTo(47.9), reason: why);
            expect(box.left, greaterThanOrEqualTo(0));
            expect(box.right, lessThanOrEqualTo(width));
            if (width >= 360) {
              expect(
                box.width,
                moreOrLessEquals((width - 12) / 5),
                reason: why,
              );
            }
          }
          final now = find.text('Transc.').evaluate().isNotEmpty;
          // Once short, narrower never brings the long one back.
          expect(now || !short, isTrue, reason: why);
          short = now;
          expect(
            find.bySemanticsLabel('Transactional, 3 unread'),
            findsOneWidget,
          );
        }
      }
      // In full on a common phone, and with its text a step larger; the names stay
      // apart, though this one is wider than its tab.
      for (final (width, text) in const [
        (392.0, 1.0),
        (392.0, 1.1),
        (360.0, 1.0),
      ]) {
        await bar(tester, width: width, text: roboto(text));
        final names = [
          for (final t in InboxTab.values)
            tester.getRect(inTab(t, find.byType(Text))),
        ];
        expect(find.text('Transactional'), findsOneWidget, reason: '$width');
        expect(names[1].width, greaterThan(72));
        for (var i = 1; i < names.length; i++) {
          expect(names[i].left - names[i - 1].right, greaterThanOrEqualTo(6));
        }
      }
    });

    testSift('the bar for ticked chats is as tall, at any text size', (
      tester,
    ) async {
      for (final (width, text) in const [
        (280.0, 1.0),
        (280.0, 1.3),
        (411.0, 1.0),
        (411.0, 1.3),
        (411.0, 2.0),
      ]) {
        await bar(tester, width: width, text: text);
        final tabs = tester.getSize(find.byType(InboxTabs)).height;
        expect(tabs, 60 + (16 * math.min(text, 1.3)).ceil());
        await tester.pumpWidget(
          MaterialApp(
            theme: LookTheme.light(),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: TextScaler.linear(text),
              ),
              child: Scaffold(
                bottomNavigationBar: SelectionBar(
                  canMove: true,
                  canDelete: true,
                  onMarkRead: () {},
                  onMove: () {},
                  onDelete: () {},
                ),
              ),
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(SelectionBar)).height,
          moreOrLessEquals(tabs),
          reason: '$width at $text',
        );
      }
    });

    testSift('the open tab is filled in and bold, not only coloured', (
      tester,
    ) async {
      for (final open in InboxTab.values) {
        await bar(tester, open: open);
        for (final t in InboxTab.values) {
          expect(
            tester.widget<Icon>(inTab(t, find.byType(Icon))).icon,
            t == open ? t.openIcon : t.icon,
          );
          expect(
            tester.widget<Text>(inTab(t, find.byType(Text))).style?.fontWeight,
            t == open ? FontWeight.w700 : FontWeight.w500,
          );
        }
      }
    });
  });

  testSift('a tab scrolled past its first page reopens at the top', (
    tester,
  ) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final start = DateTime(2026, 11, 1).millisecondsSinceEpoch;
    const n = InboxScreen.pageSize + 30;
    await openOn(
      tester,
      db,
      FakePhone([
        for (var i = 1; i <= n; i++)
          sms(
            i,
            '+9198${i.toString().padLeft(8, '0')}',
            'hi $i',
            date: start + i * 60000,
          ),
        sms(n + 1, 'AD-MYNTRA-P', 'Flat 50% off', date: start),
      ]),
    );
    await tester.scrollUntilVisible(
      find.text('+919800000001'),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 200,
    );
    await showTab(tester, 'Offers');
    await showTab(tester, 'Personal');
    expect(find.text('+9198${n.toString().padLeft(8, '0')}'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testSift('a business is lettered by its name, not its route', (tester) async {
    await openMessages(
      tester,
      FakePhone([sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201')]),
      FakePermissions(Access.granted),
    );
    await showTab(tester, 'Transactional');
    expect(
      find.descendant(of: find.byType(SenderTile), matching: find.text('H')),
      findsOneWidget,
    );
  });

  // ---- Stars ---------------------------------------------

  /// A single tap on a bubble: the row opens once the double-tap window
  /// has passed, and its buttons take taps one window later.
  Future<void> tapBubble(WidgetTester tester, String text) async {
    await tester.tapOnText(find.textRange.ofSubstring(text));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
  }

  testSift('tapping a message shows Star · Copy all · Share; tapping again '
      'hides them', (tester) async {
    await openThread(tester, 'Your statement is ready');
    expect(find.text('Copy all'), findsNothing);
    await tapBubble(tester, 'statement');
    expect(find.text('Star'), findsOneWidget);
    expect(find.text('Copy all'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    await tapBubble(tester, 'statement');
    expect(find.text('Copy all'), findsNothing);
  });

  testSift('tapping a link opens it without showing the actions', (
    tester,
  ) async {
    final opened = await openThread(tester, 'See https://bit.ly/3abcD now');
    await tester.tapOnText(find.textRange.ofSubstring('bit.ly/3abcD'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(find.text('Copy all'), findsNothing);
  });

  testSift('Copy all copies the whole message; Share hands it over', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final shared = <String>[];
    const body = 'Total due Rs.10,000.00 by 05-01-2026. END';
    await openThread(tester, body, share: (t) async => shared.add(t));
    await tapBubble(tester, 'Total due');
    await tester.tap(find.text('Copy all'));
    await tester.pumpAndSettle();
    expect(copied, [body]);
    expect(find.text('Message copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // the snack bar leaves
    await tester.pumpAndSettle();
    await tapBubble(tester, 'Total due');
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(shared, [body]);
  });

  testSift('a share that fails says so', (tester) async {
    await openThread(
      tester,
      'hello there',
      share: (_) async => throw PlatformException(code: 'x'),
    );
    await tapBubble(tester, 'hello');
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(find.text('Could not open sharing'), findsOneWidget);
  });

  testSift('Star marks the message, lists it in Starred, and Unstar removes '
      'it', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    await openOn(
      tester,
      db,
      FakePhone([sms(1, 'AX-HDFCBK-T', 'Your card statement is ready')]),
    );
    await showTab(tester, 'Transactional');
    await tester.tap(find.text('AX-HDFCBK-T'));
    await tester.pumpAndSettle();
    await tapBubble(tester, 'statement');
    await tester.tap(find.text('Star'));
    await tester.pumpAndSettle();
    expect(find.text('Copy all'), findsNothing); // the row closes
    expect(find.byIcon(Icons.star), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await showTab(tester, 'Starred');
    expect(find.text('Your card statement is ready'), findsOneWidget);

    await tester.tap(find.text('Your card statement is ready'));
    await tester.pumpAndSettle();
    await tapBubble(tester, 'statement');
    await tester.tap(find.text('Unstar'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Nothing starred yet'), findsOneWidget);
  });

  testSift('a starred message opens in view and highlighted, far from the '
      'newest', (tester) async {
    final start = DateTime(2026, 11, 1).millisecondsSinceEpoch;
    final phone = FakePhone([
      for (var i = 1; i <= 60; i++)
        sms(
          i,
          'AX-HDFCBK-T',
          'Message number $i. ${'Some long statement text. ' * 6}',
          date: start + i * 3600000,
        ),
    ]);
    await openThread(tester, '', phone: phone, anchorId: 5);
    final fifth = find.textContaining('Message number 5.', findRichText: true);
    expect(fifth, findsOneWidget);
    final box = tester.getRect(fifth);
    final screen = tester.getRect(find.byType(Scaffold));
    expect(box.top, greaterThanOrEqualTo(screen.top));
    expect(box.bottom, lessThanOrEqualTo(screen.bottom)); // wholly in view
    expect(
      find.textContaining('Message number 60.', findRichText: true),
      findsNothing,
      reason: 'opened at the starred one, not the newest',
    );
    // Highlighted, then back to normal.
    Color colorOf() =>
        ((tester
                    .widget<AnimatedContainer>(
                      find
                          .ancestor(
                            of: fifth,
                            matching: find.byType(AnimatedContainer),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration)
            .color)!;
    final look = Look.of(tester.element(fifth));
    expect(colorOf(), look.note);
    await tester.pump(ConversationScreen.highlightFor);
    await tester.pumpAndSettle();
    expect(colorOf(), look.card);
    // Older messages are above it, reachable by scrolling up.
    await tester.scrollUntilVisible(
      find.textContaining('Message number 1.', findRichText: true),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
  });

  testSift('a starred message that is gone opens the thread at the newest', (
    tester,
  ) async {
    await openThread(tester, 'still here', anchorId: 999);
    expect(
      find.textContaining('still here', findRichText: true),
      findsOneWidget,
    );
  });

  testSift('a double-tap selects a word and never opens the actions', (
    tester,
  ) async {
    await openThread(tester, 'Your statement is ready now');
    final word = find.textRange.ofSubstring('statement');
    await tester.tapOnText(word);
    await tester.pump(const Duration(milliseconds: 100));
    // Nothing moves between the two taps, so the second lands on the word.
    expect(find.text('Copy all'), findsNothing);
    await tester.tapOnText(word);
    await tester.pump(kDoubleTapTimeout * 2);
    await tester.pumpAndSettle();
    expect(find.text('Copy all'), findsNothing);
    expect(find.byIcon(Icons.star), findsNothing);
  });

  testSift('the OTP chip copies without opening the actions', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await openThread(tester, 'Your OTP is 553201. Valid for 10 mins');
    await tester.tap(find.text('553201'));
    await tester.pump(kDoubleTapTimeout * 2);
    await tester.pumpAndSettle();
    expect(find.text('Code copied'), findsOneWidget);
    expect(copied, ['553201']);
    expect(find.text('Copy all'), findsNothing);
  });

  testSift('a long press selects text and never opens the actions', (
    tester,
  ) async {
    await openThread(tester, 'Your statement is ready now');
    await tester.longPress(
      find.textContaining('statement', findRichText: true),
    );
    await tester.pump(kDoubleTapTimeout * 2);
    await tester.pumpAndSettle();
    expect(find.text('Copy all'), findsNothing);
  });

  FakePhone longThread(
    int n, {
    int unreadFrom = 1 << 30,
    String Function(int i)? body,
  }) {
    final start = DateTime(2026, 11, 1).millisecondsSinceEpoch;
    return FakePhone([
      for (var i = 1; i <= n; i++)
        sms(
          i,
          'AX-HDFCBK-T',
          body?.call(i) ??
              'Message number $i. ${'Some long statement text. ' * 6}',
          date: start + i * 3600000,
          read: i < unreadFrom,
        ),
    ]);
  }

  testSift('a starred message among the newest opens the usual list: no '
      'blank space under the newest', (tester) async {
    await openThread(tester, '', phone: longThread(30), anchorId: 29);
    final newest = find.textContaining(
      'Message number 30.',
      findRichText: true,
    );
    final screen = tester.getRect(find.byType(Scaffold));
    // The newest sits at the bottom, as in any chat.
    expect(tester.getRect(newest).bottom, greaterThan(screen.bottom - 120));
    expect(
      find.textContaining('Message number 29.', findRichText: true),
      findsOneWidget,
    );
  });

  testSift('opening at an old starred message leaves newer unread ones '
      'unread until scrolled to', (tester) async {
    late SmsRepository repository;
    await openThread(
      tester,
      '',
      phone: longThread(40, unreadFrom: 38), // 38–40 unread
      anchorId: 5,
      onRepository: (r) => repository = r,
    );
    // A database read inside fake time completes only while frames pump.
    Future<int> unread() async {
      int? n;
      unawaited(
        repository
            .watchConversations(1, limit: 50)
            .first
            .then((r) => n = r.single.unread),
      );
      for (var i = 0; i < 50 && n == null; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      return n!;
    }

    expect(await unread(), 3);
    await tester.scrollUntilVisible(
      find.textContaining('Message number 40.', findRichText: true),
      600,
      scrollable: find.byType(Scrollable).first,
      maxScrolls: 200,
    );
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(await unread(), 0);
  });

  testSift('an action row opened at the bottom edge scrolls into view', (
    tester,
  ) async {
    await openThread(tester, '', phone: longThread(40), anchorId: 5);
    // Twice: the first stops where the list guessed its end to be.
    for (var i = 0; i < 2; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await tester.pumpAndSettle();
    }
    await tapBubble(tester, 'Message number 40.');
    final screen = tester.getRect(find.byType(Scaffold));
    expect(
      tester.getRect(find.text('Share')).bottom,
      lessThanOrEqualTo(screen.bottom),
    );
  });

  testSift('in the usual list too, a row cut off at the bottom scrolls into '
      'view', (tester) async {
    await openThread(tester, '', phone: longThread(40));
    // Pull the newest bubble half below the bottom edge.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 60));
    await tester.pumpAndSettle();
    await tapBubble(tester, 'Message number 40.');
    final screen = tester.getRect(find.byType(Scaffold));
    expect(
      tester.getRect(find.text('Share')).bottom,
      lessThanOrEqualTo(screen.bottom),
    );
  });

  testSift('a starred message deleted while open at it falls back to the '
      'usual list', (tester) async {
    final phone = longThread(30);
    late SmsRepository repository;
    await openThread(
      tester,
      '',
      phone: phone,
      anchorId: 5,
      onRepository: (r) => repository = r,
    );
    phone.store.remove(5);
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    expect(tester.takeException(), isNull);
    expect(
      find.textContaining('Message number 30.', findRichText: true),
      findsOneWidget,
    );
  });

  testSift('a starred message whose newer messages are short opens the usual '
      'list: newest at the bottom, nothing left unread', (tester) async {
    late SmsRepository repository;
    await openThread(
      tester,
      '',
      phone: longThread(30, unreadFrom: 26, body: (i) => 'OTP $i'),
      anchorId: 25,
      onRepository: (r) => repository = r,
    );
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(Scaffold));
    final newest = find.textContaining('OTP 30', findRichText: true);
    expect(tester.getRect(newest).bottom, greaterThan(screen.bottom - 120));
    expect(find.textContaining('OTP 25', findRichText: true), findsOneWidget);
    int? n;
    unawaited(
      repository
          .watchConversations(1, limit: 50)
          .first
          .then((r) => n = r.single.unread),
    );
    for (var i = 0; i < 50 && n == null; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(n, 0);
  });

  testSift('a slow second tap on the moved bubble does not press a button', (
    tester,
  ) async {
    await openThread(tester, 'Your statement is ready now');
    final bubble = find
        .ancestor(
          of: find.textContaining('statement', findRichText: true),
          matching: find.byType(AnimatedContainer),
        )
        .first;
    final before = tester.getRect(bubble);
    await tester.tapOnText(find.textRange.ofSubstring('statement'));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    // The row pushed the bubble up; Star now sits where the bubble was.
    final both = before.intersect(
      tester.getRect(
        find.ancestor(
          of: find.text('Star'),
          matching: find.byWidgetPredicate((w) => w is TextButton),
        ),
      ),
    );
    expect(both.height, greaterThan(0), reason: 'the layout under test');
    await tester.tapAt(both.center); // the user taps the bubble again
    await tester.pump(kDoubleTapTimeout * 3);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.star), findsNothing);
  });

  // ---- All tab, search ------------------------------------------

  FakePhone searchPhone() => FakePhone([
    sms(1, 'AX-HDFCBK-T', 'Rs 500 debited from A/c XX1234'),
    sms(2, 'AD-MYNTRA-P', 'Flat 50% off on shoes'),
    sms(3, '+919811100022', 'Reached home'),
    sms(4, '+919811100022', 'On my way, debit card works', type: 2),
  ]);

  ConversationScreen openedConversation(WidgetTester tester) =>
      tester.widget<ConversationScreen>(find.byType(ConversationScreen));

  testSift('All lists every message one by one; a tap opens it in place', (
    tester,
  ) async {
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    await showTab(tester, 'All');
    expect(selectedTab(tester), InboxTab.all);
    // Same sender twice: two rows, never grouped.
    expect(find.text('+919811100022'), findsNWidgets(2));
    expect(find.text('You: On my way, debit card works'), findsOneWidget);
    final rows = tester
        .widgetList<SenderRow>(find.byType(SenderRow))
        .map((t) => t.title.toPlainText())
        .toList();
    expect(rows, [
      '+919811100022',
      '+919811100022',
      'AD-MYNTRA-P',
      'AX-HDFCBK-T',
    ]); // newest first
    await tester.tap(find.text('Reached home'));
    await tester.pumpAndSettle();
    expect(openedConversation(tester).anchorId, 3);
  });

  Future<void> openSearch(WidgetTester tester) async {
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
  }

  Future<void> typeQuery(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('search-field')), text);
    await tester.pump(const Duration(milliseconds: 300)); // debounce
    await tester.pumpAndSettle();
  }

  List<int> hitIds(WidgetTester tester) => [
    for (final t in tester.widgetList<SearchTile>(find.byType(SearchTile)))
      t.row.message.id,
  ];

  testSift('search: the button opens it, typing finds part of a word and '
      'bolds it, a tap opens the message in its conversation', (tester) async {
    await openSearch(tester);
    expect(
      find.text('Words, numbers or names. Any part of a word matches.'),
      findsOneWidget,
    );
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-field')),
    );
    expect(field.autofocus, isTrue);

    await typeQuery(tester, 'x12');
    expect(hitIds(tester), [1]);
    final bold = find.byWidgetPredicate(
      (w) =>
          w is RichText &&
          _spans(w.text).any(
            (s) => s.text == 'XX12' && s.style?.fontWeight == FontWeight.w700,
          ),
    );
    expect(
      find.descendant(of: find.byType(SearchTile), matching: bold),
      findsNothing,
    ); // "x12" matches "X12" inside "XX1234"
    final hit = find.byWidgetPredicate(
      (w) =>
          w is RichText &&
          _spans(w.text).any(
            (s) => s.text == 'X12' && s.style?.fontWeight == FontWeight.w700,
          ),
    );
    expect(hit, findsOneWidget);

    await tester.tap(find.byType(SearchTile));
    await tester.pumpAndSettle();
    expect(openedConversation(tester).anchorId, 1);
    expect(openedConversation(tester).senderKey, 'HDFCBK');
  });

  testSift('search: more words matched rank first; the tabs narrow and All '
      'widens again', (tester) async {
    await openSearch(tester);
    await typeQuery(tester, 'debit shoes card');
    // 4 has "debit" and "card"; 1 has "debit"; 2 has "shoes".
    expect(hitIds(tester), [4, 2, 1]);

    expect(selectedTab(tester), InboxTab.all);
    await showTab(tester, 'Offers');
    expect(hitIds(tester), [2]);
    await showTab(tester, 'All');
    expect(hitIds(tester), [4, 2, 1]);

    await showTab(tester, 'Starred');
    expect(find.text('No messages match'), findsOneWidget);
    expect(
      find.text('Nothing in Starred. Tap All to search everything.'),
      findsOneWidget,
    );
  });

  final searchField = find.byKey(const ValueKey('search-field'));

  Future<void> openSmsApp(WidgetTester tester, FakeSmsApp app) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (
          repository: SmsRepository(
            db,
            searchPhone(),
            contactsAllowed: () async => true,
            app: app,
            sort: sortHere,
          ),
          permissions: FakePermissions(Access.granted),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testSift('search is beside New message; its box opens at the bottom, under '
      'the tabs and on the keyboard', (tester) async {
    tester.view
      ..physicalSize = const Size(411, 891)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openSmsApp(tester, FakeSmsApp());
    final button = tester.getRect(find.byTooltip('Search'));
    final write = tester.getRect(find.byType(FloatingActionButton).last);
    expect(button.center.dy, write.center.dy);
    expect(button.right, lessThan(write.left));
    final bar = tester.getRect(find.byType(InboxTabs));
    expect(button.bottom, lessThan(bar.top));

    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    var tabs = tester.getRect(find.byKey(const ValueKey(InboxTab.all)));
    var box = tester.getRect(searchField);
    expect(tabs.bottom, lessThan(box.top));
    expect(box.bottom, greaterThan(891 - 80));
    // Nothing is counted here: the tabs are the filter.
    expect(find.byType(CountBadge), findsNothing);
    expect(find.byType(CountDot), findsNothing);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    tabs = tester.getRect(find.byKey(const ValueKey(InboxTab.all)));
    box = tester.getRect(searchField);
    expect(tabs.bottom, lessThan(box.top));
    expect(box.bottom, lessThan(591));
    expect(box.bottom, greaterThan(591 - 80));

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Search')), button);
    expect(tester.getRect(find.byType(InboxTabs)), bar);
  });

  testSift('the button stretches into the box: in between on the way, and what '
      'is typed meanwhile stays', (tester) async {
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    final button = tester.getRect(find.byTooltip('Search'));
    final bar = tester.getRect(find.byType(InboxTabs));
    await tester.tap(find.byTooltip('Search'));
    await tester.pump(); // the route
    await tester.pump(); // measured
    // The bar starts as the inbox's, so nothing jumps.
    expect(tester.getRect(find.byType(InboxTabs).last), bar);
    await tester.pump(const Duration(milliseconds: 120));
    final half = tester.getRect(
      find
          .ancestor(
            of: find.text('Search messages').last,
            matching: find.byType(Material),
          )
          .first,
    );
    expect(half.width, greaterThan(button.width));
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await tester.enterText(searchField, 'shoes');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byType(PillField));
    expect(box.width, greaterThan(half.width));
    expect(hitIds(tester), [2]);
    expect(tester.testTextInput.hasAnyClients, isTrue);

    // And back, with the same button to tap again.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byTooltip('Search')), button);
    expect(tester.takeException(), isNull);
  });

  testSift(
    'Back halfway leaves the button where it was; a tap while the box is '
    'on its way back opens nothing',
    (tester) async {
      // Low enough that a chat lies under the button.
      tester.view
        ..physicalSize = const Size(411, 420)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openSmsApp(tester, FakeSmsApp());
      await showTab(tester, 'All');
      final button = tester.getRect(find.byTooltip('Search'));
      await tester.tap(find.byTooltip('Search'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(searchField, findsNothing);
      expect(tester.getRect(find.byTooltip('Search')), button);

      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      // The very first frame: the box is still seen, nothing flickers.
      await tester.pump();
      final seen = tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.byType(PillField),
              matching: find.byType(Opacity),
            ),
          )
          .every((o) => o.opacity == 1);
      expect(
        seen || find.text('Search messages').evaluate().length == 2,
        isTrue,
      );
      await tester.pump(const Duration(milliseconds: 180));
      final under = find
          .byType(SenderRow)
          .evaluate()
          .map((e) => tester.getRect(find.byWidget(e.widget)))
          .where((r) => r.contains(button.center));
      expect(under, isNotEmpty);
      await tester.tapAt(button.center);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsNothing);
      expect(tester.getRect(find.byTooltip('Search')), button);
      expect(tester.takeException(), isNull);
    },
  );

  testSift(
    'a result, then Back: the words are still in the box, on the keyboard',
    (tester) async {
      await openSearch(tester);
      await typeQuery(tester, 'shoes');
      await tester.tap(find.byType(SearchTile));
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(hitIds(tester), [2]);
      expect(
        find.descendant(of: searchField, matching: find.text('shoes')),
        findsOneWidget,
      );
    },
  );

  testSift('“Undo” from the inbox stays clear of the search box', (
    tester,
  ) async {
    await openSmsApp(tester, FakeSmsApp());
    ScaffoldMessenger.of(tester.element(find.byType(InboxTabs))).showSnackBar(
      const SnackBar(
        content: Text('Deleted 1 message'),
        duration: Duration(minutes: 1),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    final tabs = find.byKey(const ValueKey(InboxTab.all));
    Rect told() => tester.getRect(find.text('Deleted 1 message'));
    expect(told().bottom, lessThan(tester.getRect(tabs).top));
    tester.view.viewInsets = FakeViewPadding(
      bottom: 250 * tester.view.devicePixelRatio,
    );
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    expect(told().bottom, lessThan(tester.getRect(searchField).top));
    ScaffoldMessenger.of(tester.element(searchField)).clearSnackBars();
    await tester.pumpAndSettle();
  });

  testSift(
    'another app is the SMS app: search is there, alone; while chats are '
    'picked it is not',
    (tester) async {
      await openSmsApp(tester, FakeSmsApp(isDefaultApp: false));
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.text('New message'), findsNothing);
      await showTab(tester, 'Offers');
      await tester.longPress(find.text('AD-MYNTRA-P'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Search'), findsNothing);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Search'), findsOneWidget);
    },
  );

  testSift('the results reach down to the bar, and the bar over the phone’s '
      'gesture strip', (tester) async {
    tester.view
      ..physicalSize = const Size(411, 891)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 40, bottom: 24)
      ..viewPadding = const FakeViewPadding(top: 40, bottom: 24);
    addTearDown(tester.view.reset);
    await openSearch(tester);
    await typeQuery(tester, 'debit');
    final list = tester.getRect(find.byType(ListView));
    final bar = tester.getRect(find.byType(InboxTabs));
    expect(list.top, 40);
    expect(list.bottom, bar.top);
    expect(bar.bottom, 891);
    expect(tester.getRect(searchField).bottom, lessThan(891 - 24));
  });

  testSift('with the phone’s animations off, search opens at once', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    await tester.tap(find.byTooltip('Search'));
    await tester.pump();
    await tester.pump();
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(of: find.byType(PillField), matching: find.byType(Opacity))
          .first,
    );
    expect(opacity.opacity, 1);
  });

  testSift('a phone on its side, typing: the box and some results fit, and the '
      'tabs are back without the keyboard', (tester) async {
    tester.view
      ..physicalSize = const Size(780, 360)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    await typeQuery(tester, 'debit');
    await showTab(tester, 'Transactional');
    expect(find.text('1 message'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pumpAndSettle();
    // The tab it is narrowed to is out of sight, so the count says it.
    expect(find.text('1 message in Transactional'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.byType(InboxTabs), findsNothing);
    expect(tester.getRect(searchField).bottom, lessThanOrEqualTo(160));
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      'debit',
    );
    expect(tester.testTextInput.hasAnyClients, isTrue);
    await typeQuery(tester, 'zzzz');
    expect(
      find.text(
        'Nothing in Transactional. Close the keyboard and tap All to search '
        'everything.',
      ),
      findsOneWidget,
    );
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.byType(InboxTabs), findsOneWidget);
    expect(
      find.text('Nothing in Transactional. Tap All to search everything.'),
      findsOneWidget,
    );
  });

  testSift('typing on a small phone: larger text leaves the room to the '
      'results; the words are as large on their way as in the box', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (text, tabs) in const [
      (1.0, true),
      (1.5, false),
      (2.0, false),
    ]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      tester.view.viewInsets = FakeViewPadding.zero;
      await openMessages(
        tester,
        searchPhone(),
        FakePermissions(Access.granted),
      );
      await tester.tap(find.byTooltip('Search'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      double tall(Finder words) => tester
          .renderObject<RenderParagraph>(
            find.descendant(of: words, matching: find.byType(RichText)).first,
          )
          .textScaler
          .scale(16);
      final flying = {
        for (final e in find.text('Search messages').evaluate())
          tall(find.byElementPredicate((x) => x == e)),
      };
      expect(flying, hasLength(1), reason: 'at $text');
      expect(flying.single, moreOrLessEquals(16 * math.min(text, 1.5)));
      await tester.pumpAndSettle();
      expect(find.byType(InboxTabs), findsOneWidget);
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(
        find.byType(InboxTabs),
        tabs ? findsOneWidget : findsNothing,
        reason: 'at $text',
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  testSift(
    'the keyboard comes while the box opens and the tabs give way: the box '
    'still gets there',
    (tester) async {
      tester.view
        ..physicalSize = const Size(780, 360)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await openMessages(
        tester,
        searchPhone(),
        FakePermissions(Access.granted),
      );
      await tester.tap(find.byTooltip('Search'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 150));
      // The moving box is still headed for the field, over the keyboard.
      expect(find.text('Search messages'), findsNWidgets(2));
      expect(
        tester.getRect(find.text('Search messages').last).bottom,
        lessThan(170),
      );
      await tester.pumpAndSettle();
      expect(find.text('Search messages'), findsOneWidget);
      expect(tester.testTextInput.hasAnyClients, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testSift('search: nothing found, then cleared', (tester) async {
    await openSearch(tester);
    await typeQuery(tester, 'zzzz');
    expect(find.text('No messages match'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(
      find.text('Words, numbers or names. Any part of a word matches.'),
      findsOneWidget,
    );
  });

  // ---- Storage -----------------------------------------------------

  Future<void> openStorage(WidgetTester tester) async {
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Storage'));
    await tester.pumpAndSettle();
  }

  testSift('the ⋮ menu opens Storage: messages, last read, space', (
    tester,
  ) async {
    await openMessages(tester, searchPhone(), FakePermissions(Access.granted));
    await openStorage(tester);
    expect(find.byType(SyncInfoScreen), findsOneWidget);
    expect(find.text('4 messages here'), findsOneWidget);
    expect(find.text('Last read from the phone'), findsOneWidget);
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(find.text('Space used'), findsOneWidget);
    // How long reading and indexing took is not for you.
    expect(find.textContaining('took '), findsNothing);
    expect(find.text('Search index'), findsNothing);
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('4 messages here'), findsOneWidget);
  });

  testSift('Storage says which build this is, and leaves it out when the phone '
      'can’t say', (tester) async {
    final app = FakeSmsApp();
    Future<void> open() async {
      final db = SiftDb(NativeDatabase.memory());
      _open.add(db);
      final repository = SmsRepository(
        db,
        searchPhone(),
        contactsAllowed: () async => false,
        app: app,
        sort: sortHere,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SyncInfoScreen(key: UniqueKey(), repository: repository),
        ),
      );
      await tester.pumpAndSettle();
    }

    await open();
    await tester.scrollUntilVisible(find.text('Version'), 200);
    expect(find.text('$siftSms 2006'), findsOneWidget);

    app.noBuildNumber = true;
    await open();
    expect(find.text('Space used', skipOffstage: false), findsOneWidget);
    expect(find.text('Version', skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testSift('Refresh syncs with the phone, and any other sync updates the '
      'screen too', (tester) async {
    final phone = searchPhone();
    await openMessages(tester, phone, FakePermissions(Access.granted));
    await openStorage(tester);
    expect(find.text('4 messages here'), findsOneWidget);

    phone.store[5] = sms(5, 'AD-MYNTRA-P', 'More shoes');
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('5 messages here'), findsOneWidget);

    // A new SMS while the screen is open: the inbox under it syncs.
    phone.store[6] = sms(6, 'AD-MYNTRA-P', 'Even more shoes');
    phone.change();
    await tester.pumpAndSettle();
    expect(find.text('6 messages here'), findsOneWidget);
  });

  testSift('opened during the first read, it counts along and then shows '
      'when it ended', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final repository = SmsRepository(
      db,
      searchPhone(),
      contactsAllowed: () async => false,
      sort: sortHere,
    );
    repository.progress.value = (0, 4);
    await tester.pumpWidget(
      MaterialApp(home: SyncInfoScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Reading 0 of 4…'), findsOneWidget);
    repository.progress.value = (2, 4);
    await tester.pump();
    expect(find.text('Reading 2 of 4…'), findsOneWidget);
    // The real read runs and ends: the numbers are read again.
    final done = repository.sync();
    await tester.pumpAndSettle();
    await done;
    await tester.pumpAndSettle();
    expect(find.textContaining('Today, '), findsOneWidget);
    expect(find.text('4 messages here'), findsOneWidget);
  });

  // ---- Sift SMS as the SMS app ---------------------------------

  /// A conversation with a person (+919811100022), on a repository that has
  /// [app] as its phone-side SMS app.
  Future<SmsRepository> openPerson(
    WidgetTester tester,
    FakeSmsApp app, {
    List<SmsMessage>? messages,
    ThemeData? theme,
    TextScaler? textScaler,
  }) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone =
        app.phone ??
        FakePhone(
          messages ??
              [
                sms(1, '+919811100022', 'Are you coming?', subId: 2),
                sms(2, '+919811100022', 'Yes, 10 min', type: 2, subId: 2),
              ],
        );
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        builder: textScaler == null
            ? null
            : (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: textScaler),
                child: child!,
              ),
        home: ConversationScreen(
          repository: repository,
          senderKey: '9811100022',
          title: '+919811100022',
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testSift('as the SMS app, a person\'s conversation has a reply box that '
      'sends on the SIM the conversation used', (tester) async {
    final app = FakeSmsApp(
      simCards: [
        SimCard(subId: 1, slot: 0, label: 'Mobile A'),
        SimCard(subId: 2, slot: 1, label: 'Mobile B'),
      ],
      defaultSim: 1,
    );
    final repository = await openPerson(tester, app);
    expect(find.byKey(const ValueKey('reply-bar')), findsOneWidget);
    // Starts on SIM 2, the one this conversation last used.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('sim-chip')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('reply-field')),
      'On my way',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(app.sent.single, (
      address: '+919811100022',
      body: 'On my way',
      subId: 2,
    ));
    // The field empties; the sent message shows once the phone has it.
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('reply-field')),
    );
    expect(field.controller!.text, isEmpty);
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpAndSettle();
    expect(find.text('On my way'), findsOneWidget);

    // Tapping the chip switches to SIM 1 for the next one.
    await tester.tap(find.byKey(const ValueKey('sim-chip')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('reply-field')), 'ok');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(app.sent.last.subId, 1);
  });

  testSift('a short message gets a short bubble; a long one wraps at the '
      'side margin', (tester) async {
    await openPerson(
      tester,
      FakeSmsApp(isDefaultApp: false),
      messages: [
        sms(1, '+919811100022', 'hi'),
        sms(
          2,
          '+919811100022',
          'This one is long enough to fill the bubble ' * 3,
        ),
      ],
    );
    // Exact text: "hi" is also inside "This one…".
    Size bubble(String text) => tester.getSize(
      find
          .ancestor(
            of: find.byWidgetPredicate(
              (w) => w is RichText && w.text.toPlainText().startsWith(text),
            ),
            matching: find.byType(AnimatedContainer),
          )
          .first,
    );
    final screen =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    expect(bubble('hi').width, lessThan(screen * 0.4));
    expect(bubble('This one').width, greaterThan(screen * 0.6));
    expect(bubble('This one').width, lessThanOrEqualTo(screen * 0.82));
  });

  testSift('with two SIMs, each message shows the SIM it used', (tester) async {
    await openPerson(
      tester,
      FakeSmsApp(
        simCards: [
          SimCard(subId: 1, slot: 0, label: 'Mobile A'),
          SimCard(subId: 2, slot: 1, label: 'Mobile B'),
        ],
      ),
      messages: [
        sms(1, '+919811100022', 'came on Mobile A', subId: 1),
        sms(2, '+919811100022', 'sent on Mobile B', type: 2, subId: 2),
        sms(3, '+919811100022', 'no SIM recorded'),
      ],
    );
    expect(find.text('1 Mobile A ·'), findsOneWidget);
    expect(find.text('2 Mobile B ·'), findsOneWidget);
  });

  testSift(
    'no reply box while Sift SMS is not the SMS app, nor for a business',
    (tester) async {
      await openPerson(tester, FakeSmsApp(isDefaultApp: false));
      expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await openThread(tester, 'Your OTP is 553201'); // AX-HDFCBK-T, no app
      expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
    },
  );

  testSift('opening a conversation marks its unread messages read on the '
      'phone', (tester) async {
    final app = FakeSmsApp();
    await openPerson(
      tester,
      app,
      messages: [
        sms(1, '+919811100022', 'old one'),
        sms(2, '+919811100022', 'new one', read: false),
      ],
    );
    expect(app.readIds, [2]);
  });

  testSift('opened at an older message, the newer unread ones stay unread '
      'on the phone', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final start = DateTime(2026, 11, 1).millisecondsSinceEpoch;
    final phone = FakePhone([
      for (var i = 1; i <= 40; i++)
        sms(
          i,
          '+919811100022',
          'message $i',
          read: i < 30,
          date: start + i * 60000,
        ),
    ]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          repository: repository,
          senderKey: '9811100022',
          title: '+919811100022',
          anchorId: 31,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(app.readIds, isNot(contains(40)));
    expect(app.readIds, everyElement(lessThanOrEqualTo(31)));
  });

  testSift('ticks: ✓ sent, ✓✓ delivered, ! failed with Retry; a tap shows '
      'the times', (tester) async {
    final day = DateTime(2026, 11, 21);
    int at(int h, int m) =>
        day.add(Duration(hours: h, minutes: m)).millisecondsSinceEpoch;
    final app = FakeSmsApp();
    app.delivery = [
      DeliveryState(
        id: 2,
        date: at(10, 1),
        sentAt: at(10, 1),
        deliveredAt: at(10, 3),
        failed: false,
      ),
    ];
    await openPerson(
      tester,
      app,
      messages: [
        sms(1, '+919811100022', 'hello', date: at(10, 0)),
        sms(2, '+919811100022', 'delivered one', type: 2, date: at(10, 1)),
        sms(3, '+919811100022', 'only sent', type: 2, date: at(10, 2)),
        sms(4, '+919811100022', 'failed one', type: 5, date: at(10, 4)),
      ],
    );
    expect(find.byIcon(Icons.done_all), findsOneWidget);
    expect(find.byIcon(Icons.done), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.text('Delivered 10:03 AM'), findsOneWidget);
    expect(find.text('Sent 10:02 AM'), findsOneWidget);
    // Failed weeks ago: said at once, but Retry takes a tap.
    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await tester.tap(find.textContaining('delivered one', findRichText: true));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Sent 10:01 AM'), findsOneWidget);

    await tester.tap(find.textContaining('failed one', findRichText: true));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(app.resent, [4]);
  });

  testSift('flash SMS: marked "Flash" only when id and date match; a tap '
      'says Sift SMS keeps these quiet', (tester) async {
    final day = DateTime(2026, 11, 26);
    int at(int h) => day.add(Duration(hours: h)).millisecondsSinceEpoch;
    final app = FakeSmsApp();
    app.flash.addAll([
      (id: 1, date: at(9)),
      (id: 2, date: at(1)), // id 2 reused by a later, ordinary message
    ]);
    await openPerson(
      tester,
      app,
      messages: [
        sms(1, '+919811100022', 'Data balance low', date: at(9)),
        sms(2, '+919811100022', 'Your bill is ready', date: at(10)),
      ],
    );
    expect(find.byKey(const ValueKey('flash-label')), findsOneWidget);
    expect(find.byIcon(Icons.flash_on), findsOneWidget);

    await tester.tap(find.textContaining('Data balance', findRichText: true));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Flash message. $siftSms keeps these quiet, unless one has a code.',
      ),
      findsOneWidget,
    );
  });

  testSift('Messages ⋮ offers Flash messages only once one is kept; the list '
      'opens the chat at it', (tester) async {
    Future<void> openMenu() async {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone([
      sms(1, 'AX-JIOINF-T', 'Data balance low', date: 1000),
      sms(2, 'AX-JIOINF-T', 'Your bill is ready', date: 2000),
    ]);
    final app = FakeSmsApp()..phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final permissions = FakePermissions(Access.granted);
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (repository: repository, permissions: permissions),
      ),
    );
    await tester.pumpAndSettle();
    await openMenu();
    expect(find.text('Flash messages'), findsNothing);
    await tester.tapAt(Offset.zero); // close the menu
    await tester.pumpAndSettle();

    app.flash.add((id: 1, date: 1000));
    phone.change(); // the next sync looks again
    await tester.pumpAndSettle();
    await openMenu();
    await tester.tap(find.text('Flash messages'));
    await tester.pumpAndSettle();
    expect(find.byType(FlashScreen), findsOneWidget);
    expect(find.textContaining('Data balance low'), findsOneWidget);
    expect(find.textContaining('Your bill'), findsNothing);
    await tester.tap(find.textContaining('Data balance low'));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('flash-label')), findsOneWidget);
  });

  testSift('Delete on a message: Undo brings it back; left alone it goes '
      'after 5 s, from the phone too', (tester) async {
    final app = FakeSmsApp();
    await openPerson(
      tester,
      app,
      messages: [
        sms(1, '+919811100022', 'keep me'),
        sms(2, '+919811100022', 'delete me'),
      ],
    );
    Finder text(String t) => find.textContaining(t, findRichText: true);
    Future<void> tapDelete() async {
      await tester.tap(text('delete me'));
      await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pump(); // the bar's animation starts
      await tester.pump(const Duration(milliseconds: 500)); // and is in
    }

    await tapDelete();
    expect(text('delete me'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(text('delete me'), findsOneWidget);
    expect(app.deleted, isEmpty);

    await tapDelete();
    await tester.pump(undoWindow + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect([for (final k in app.deleted.single) k.id], [2]);
    expect(app.phone!.store.containsKey(2), isFalse);
    expect(text('delete me'), findsNothing);
    expect(text('keep me'), findsOneWidget);
  });

  testSift('Delete chat: the confirm names the count; starred messages stay', (
    tester,
  ) async {
    final app = FakeSmsApp();
    await openPerson(
      tester,
      app,
      messages: [
        sms(1, '+919811100022', 'one'),
        sms(2, '+919811100022', 'starred one'),
        sms(3, '+919811100022', 'three', type: 2),
      ],
    );
    await tester.tap(find.textContaining('starred one', findRichText: true));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Star'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete chat'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 2 messages with +919811100022?'), findsOneWidget);
    expect(
      find.text('From every tab. Starred messages are kept.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pump(); // the bar's animation starts
    await tester.pump(const Duration(milliseconds: 500)); // in: window opens
    // The bar counts what went, starred left out.
    expect(find.text('Deleted 2 messages'), findsOneWidget);
    expect(find.text('Chat deleted'), findsNothing);
    await tester.pump(undoWindow + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect({for (final k in app.deleted.single) k.id}, {1, 3});
    expect(app.phone!.store.keys, [2]);
  });

  testSift('not the SMS app: no Delete on a message or in the chat '
      'menu, but Move is there', (tester) async {
    await openPerson(tester, FakeSmsApp(isDefaultApp: false));
    await tester.tap(
      find.textContaining('Are you coming?', findRichText: true),
    );
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    expect(find.text('Star'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await tester.pumpAndSettle();
    expect(find.text('Delete chat'), findsNothing);
    expect(find.text('Move to another tab'), findsOneWidget);
  });

  testSift('not the SMS app: where the reply box would be, a line says why, '
      'and Switch brings the box', (tester) async {
    final app = FakeSmsApp(isDefaultApp: false);
    final repository = await openPerson(tester, app);
    expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
    expect(find.text('To reply, make $siftSms your SMS app'), findsOneWidget);
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(app.requests, 1);
    // Android asked for phone and notifications too: the list must not again.
    expect(repository.askedPermissions, isTrue);
    expect(find.byKey(const ValueKey('reply-bar')), findsOneWidget);
    expect(find.text('To reply, make $siftSms your SMS app'), findsNothing);
  });

  testSift('refusing the switch in a chat keeps the line, and asks for nothing '
      'else', (tester) async {
    final app = FakeSmsApp(isDefaultApp: false, grant: false);
    final repository = await openPerson(tester, app);
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(repository.askedPermissions, isFalse);
    expect(find.text('To reply, make $siftSms your SMS app'), findsOneWidget);
  });

  testSift('the list: long-press a chat → Mark read or Delete; the menu → '
      'Mark all read', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Balance is Rs 500', read: false),
      sms(2, 'AX-ICICIB-T', 'Card used for Rs 99', read: false),
    ]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final permissions = FakePermissions(Access.granted);
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (repository: repository, permissions: permissions),
      ),
    );
    await tester.pumpAndSettle();
    await showTab(tester, 'Transactional');

    await tester.longPress(find.text('AX-HDFCBK-T'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('Mark read'));
    await tester.pumpAndSettle();
    expect(app.readIds, [1]);
    expect(find.text('1 selected'), findsNothing); // done: back to the inbox

    // Delete chat from the list: gone during the window; once deleted, a
    // chat with a starred message left comes back.
    await tester.tap(find.text('AX-ICICIB-T'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Card used', findRichText: true));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Star'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    phone.store[3] = sms(3, 'AX-ICICIB-T', 'Card used again', read: false);
    phone.change();
    await tester.pumpAndSettle();
    await tester.longPress(find.text('AX-ICICIB-T'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 message with AX-ICICIB-T?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pump(); // the bar's animation starts
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('AX-ICICIB-T'), findsNothing); // hidden in the window
    expect(find.text('Deleted 1 message'), findsOneWidget);
    await tester.pump(undoWindow + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect([for (final k in app.deleted.single) k.id], [3]);
    expect(find.text('AX-ICICIB-T'), findsOneWidget); // its starred one

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    // The fake phone keeps its read flags, so 1 may be asked again: harmless.
    expect(app.readIds.toSet(), {1, 2});
  });

  // ---- Pick several chats ---------------------------------------

  /// Sift SMS on [tab] with these messages; Android Back and links go
  /// through the real app frame.
  Future<({FakeSmsApp app, FakePhone phone, FakeLaunch launch, SiftDb db})>
  openChats(
    WidgetTester tester,
    List<SmsMessage> messages, {
    String tab = 'Transactional',
    bool isDefault = true,
  }) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone(messages);
    final app = FakeSmsApp(isDefaultApp: isDefault, phone: phone);
    final launch = FakeLaunch();
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final permissions = FakePermissions(Access.granted);
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (repository: repository, permissions: permissions),
        launch: launch,
      ),
    );
    await tester.pumpAndSettle();
    await showTab(tester, tab);
    return (app: app, phone: phone, launch: launch, db: db);
  }

  final hdfc = find.text('AX-HDFCBK-T');
  final icici = find.text('AX-ICICIB-T');
  final axis = find.text('AX-AXISBK-T');

  List<SmsMessage> threeBanks() => [
    sms(1, 'AX-HDFCBK-T', 'Balance is Rs 500', read: false),
    sms(2, 'AX-ICICIB-T', 'Card used for Rs 99', read: false),
    sms(3, 'AX-ICICIB-T', 'Card used for Rs 98', read: false),
    sms(4, 'AX-AXISBK-T', 'Balance is Rs 700', read: false),
  ];

  Future<void> pick(WidgetTester tester, List<Finder> chats) async {
    await tester.longPress(chats.first);
    await tester.pumpAndSettle();
    for (final c in chats.skip(1)) {
      await tester.tap(c);
      await tester.pumpAndSettle();
    }
  }

  /// Confirms, and lets the Undo bar slide in.
  Future<void> confirmDelete(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('confirm-delete')));
    await tester.pump(); // the bar's animation starts
    // In steps: a bar already up slides out before this one slides in.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> undoRunsOut(WidgetTester tester) async {
    await tester.pump(undoWindow + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
  }

  testSift('picking: a long press ticks, a tap ticks more and opens nothing; '
      '✕ ends it and a tap opens a chat again', (tester) async {
    await openChats(tester, threeBanks());
    await tester.longPress(hdfc);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(3));
    expect(find.byType(InboxTabs), findsNothing); // the tabs step aside
    expect(find.byTooltip('More'), findsNothing);
    expect(find.text('New message'), findsNothing);

    await tester.tap(icici);
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    expect(find.byType(ConversationScreen), findsNothing);
    // The tick box itself works too.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Messages'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byType(InboxTabs), findsOneWidget);
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
  });

  testSift('picking: unticking the last chat ends it', (tester) async {
    await openChats(tester, threeBanks());
    await pick(tester, [hdfc, hdfc]);
    expect(find.textContaining('selected'), findsNothing);
    expect(find.byType(InboxTabs), findsOneWidget);
  });

  testSift('picking: Back lets the ticks go and stays in Sift SMS; the next '
      'Back leaves', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(o.launch.leaves, 0);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byType(InboxTabs), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(o.launch.leaves, 1);

    // Ended by ✕, nothing is left for Back to undo first.
    await pick(tester, [hdfc]);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(o.launch.leaves, 2);
  });

  testSift('picking: a message notification or an sms: link ends it; the '
      'next tap opens a chat', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    o.launch.onOpen!(LaunchTargets.sms);
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);

    // Also from under the confirm: nothing is deleted.
    await pick(tester, [hdfc, icici]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    o.launch.onOpen!('compose:123:hi');
    await tester.pumpAndSettle();
    expect(find.byType(ComposeScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    expect(o.app.deleted, isEmpty);
    await tester.tap(axis);
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
  });

  testSift('picking: Mark read takes every ticked chat, in one round to the '
      'phone', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    await tester.tap(find.text('Mark read'));
    await tester.pumpAndSettle();
    expect(o.app.readIds.toSet(), {1, 2, 3}); // not the third chat's
    expect(o.app.readCalls, 1);
    expect(find.byType(Checkbox), findsNothing);
    // The one left unread: on its row and on Transactional.
    expect(find.byType(CountPill), findsOneWidget);
    expect(find.byType(CountBadge), findsOneWidget);
  });

  testSift('picking: Delete counts messages and chats, asks once, and Undo '
      'brings all of them back', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 3 messages in 2 chats?'), findsOneWidget);
    expect(
      find.text('AX-HDFCBK-T and AX-ICICIB-T.\n\nStarred messages are kept.'),
      findsOneWidget,
    );
    // Cancel keeps the ticks, and so does Back.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('2 selected'), findsOneWidget);
    expect(o.launch.leaves, 0);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await confirmDelete(tester);
    expect(find.text('Deleted 3 messages'), findsOneWidget);
    expect(find.textContaining('selected'), findsNothing);
    expect(hdfc, findsNothing);
    expect(icici, findsNothing);
    expect(axis, findsOneWidget);
    // The two that went left no line behind, and no count.
    expect(find.byType(Divider), findsNothing);
    expect(unreadOn(tester, InboxTab.transactions), 1);
    await showTab(tester, 'All');
    expect(hdfc, findsNothing);
    expect(axis, findsOneWidget);
    await showTab(tester, 'Transactional');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(unreadOn(tester, InboxTab.transactions), 4);
    expect(hdfc, findsOneWidget);
    expect(icici, findsOneWidget);
    expect(find.byType(Checkbox), findsNothing); // back, unticked
    await undoRunsOut(tester);
    expect(o.app.deleted, isEmpty);

    await pick(tester, [hdfc, icici]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await confirmDelete(tester);
    await undoRunsOut(tester);
    expect({for (final k in o.app.deleted.single) k.id}, {1, 2, 3});
    expect(o.phone.store.keys, [4]);
  });

  testSift('picking: two quick taps on Delete ask once', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    final delete = tester.getCenter(find.text('Delete'));
    await tester.tapAt(delete);
    await tester.tapAt(delete);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await confirmDelete(tester);
    await undoRunsOut(tester);
    expect(o.app.deleted, hasLength(1));
  });

  testSift('picking: the confirm says how many go from other tabs: a bank’s '
      'offers and its SMS share a sender', (tester) async {
    final o = await openChats(tester, [
      sms(1, 'AX-HDFCBK-T', 'Balance is Rs 500'),
      sms(2, 'AX-HDFCBK-T', 'Balance is Rs 400'),
      sms(3, 'AX-HDFCBK-P', 'Flat 50% off, shop now'),
      sms(4, 'VK-LOANSX-P', 'Loan offer, apply now'),
      sms(5, 'VM-SHOPPY-P', 'Sale ends today, 60% off'),
    ], tab: 'Offers');
    await pick(tester, [
      find.text('AX-HDFCBK-P'),
      find.text('VK-LOANSX-P'),
      find.text('VM-SHOPPY-P'),
    ]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 5 messages in 3 chats?'), findsOneWidget);
    expect(
      find.text(
        'AX-HDFCBK-P, VK-LOANSX-P and VM-SHOPPY-P.\n\n'
        '2 of these messages are in Transactional. Starred messages are kept.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(o.app.deleted, isEmpty);
  });

  testSift('picking: starred messages stay; a chat with only those is not '
      'counted or hidden', (tester) async {
    final o = await openChats(tester, threeBanks());
    final date = o.phone.store[1]!.date;
    await o.db
        .into(o.db.stars)
        .insert(StarsCompanion.insert(messageId: 1, date: date, starredAt: 1));
    await tester.pumpAndSettle();
    await pick(tester, [hdfc]);
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('Only starred messages here, nothing to delete'),
      findsOneWidget,
    );
    expect(find.text('1 selected'), findsOneWidget); // tick another
    await tester.tap(icici);
    await tester.tap(axis);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 3 messages in 2 chats?'), findsOneWidget);
    await confirmDelete(tester);
    expect(hdfc, findsOneWidget);
    expect(icici, findsNothing);
    await undoRunsOut(tester);
    expect(o.phone.store.keys, [1]);
  });

  testSift('picking: senders with no address are ticked and deleted one by '
      'one, not all together', (tester) async {
    final o = await openChats(tester, [
      sms(1, '', 'no name, one'),
      sms(2, '', 'no name, two'),
    ]); // a header with no route suffix lands in Transactions
    expect(find.text('Unknown sender'), findsNWidgets(2));
    await tester.longPress(find.text('no name, one'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(
      tester.widgetList<Checkbox>(find.byType(Checkbox)).map((c) => c.value),
      unorderedEquals([true, false]),
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 1 message with Unknown sender?'), findsOneWidget);
    await confirmDelete(tester);
    await undoRunsOut(tester);
    expect([for (final k in o.app.deleted.single) k.id], [1]);
  });

  testSift('picking: a new SMS moves the list, not the ticks; a ticked chat '
      'that leaves the list is let go', (tester) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    o.phone.store[9] = sms(9, 'AX-AXISBK-T', 'Balance is Rs 1', read: false);
    o.phone.change();
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);
    bool ticked(Finder chat) => tester
        .widget<Checkbox>(
          find.descendant(
            of: find.ancestor(of: chat, matching: find.byType(SenderRow)),
            matching: find.byType(Checkbox),
          ),
        )
        .value!;
    expect(ticked(hdfc), isTrue);
    expect(ticked(icici), isTrue);
    expect(ticked(axis), isFalse);

    o.phone.store.remove(1);
    o.phone.change();
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    o.phone.store
      ..remove(2)
      ..remove(3);
    o.phone.change();
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);
    // Nothing is held back: Back leaves the app at once.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(o.launch.leaves, 1);
  });

  testSift('picking: not the SMS app, or no longer: Mark read only', (
    tester,
  ) async {
    final o = await openChats(tester, threeBanks(), isDefault: false);
    await tester.tap(find.text('Not now')); // the note, off the list
    await tester.pumpAndSettle();
    await pick(tester, [hdfc]);
    expect(find.text('Mark read'), findsOneWidget);
    expect(find.text('Delete'), findsNothing);
    o.app.isDefaultApp = true;
    await hideAndReturn(tester);
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('1 selected'), findsOneWidget); // the ticks stay
    o.app.isDefaultApp = false;
    await hideAndReturn(tester);
    expect(find.text('Delete'), findsNothing);
  });

  testSift('picking: a second delete lets the first one go ahead', (
    tester,
  ) async {
    final o = await openChats(tester, threeBanks());
    await pick(tester, [hdfc]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await confirmDelete(tester);
    await pick(tester, [icici, axis]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await confirmDelete(tester);
    await undoRunsOut(tester);
    expect(
      {
        for (final d in o.app.deleted) {for (final k in d) k.id},
      },
      {
        {1},
        {2, 3, 4},
      },
    );
  });

  testSift('picking: TalkBack reads a row and its tick as one', (tester) async {
    final semantics = tester.ensureSemantics();
    await openChats(tester, threeBanks());
    await pick(tester, [hdfc]);
    expect(
      tester.getSemantics(hdfc),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    expect(
      tester.getSemantics(icici),
      isSemantics(hasCheckedState: true, isChecked: false),
    );
    semantics.dispose();
  });

  testSift('picking: one chat says what goes from another tab too', (
    tester,
  ) async {
    await openChats(tester, [
      sms(1, 'AX-HDFCBK-T', 'Balance is Rs 500'),
      sms(2, 'AX-HDFCBK-P', 'Flat 50% off, shop now'),
    ], tab: 'Offers');
    await pick(tester, [find.text('AX-HDFCBK-P')]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete 2 messages with AX-HDFCBK-P?'), findsOneWidget);
    expect(
      find.text(
        '1 of these messages is in Transactional. Starred messages are kept.',
      ),
      findsOneWidget,
    );
  });

  testSift('picking: every chat of a tab deleted: the tab says it is empty '
      'at once, and Undo fills it again', (tester) async {
    await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici, axis]);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await confirmDelete(tester);
    expect(find.text('No transactional messages'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(hdfc, findsOneWidget);
    expect(axis, findsOneWidget);
  });

  test('the confirm names up to five, then four and how many more', () {
    expect(someNames(['A']), 'A');
    expect(someNames(['A', 'B']), 'A and B');
    expect(someNames(['A', 'B', 'C', 'D', 'E']), 'A, B, C, D and E');
    expect(someNames(['A', 'B', 'C', 'D', 'E', 'F']), 'A, B, C, D and 2 more');
  });

  test('the confirm’s line on other tabs', () {
    expect(elsewhereLine({}), '');
    expect(
      elsewhereLine({'Transactional': 1}),
      '1 of these messages is in Transactional. ',
    );
    expect(
      elsewhereLine({'Transactional': 3, 'Personal': 2}),
      '5 of these messages are in other tabs. ',
    );
  });

  testSift('Storage → Old OTPs: the daily switch waits until you have seen '
      'the list; Clear deletes them', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final old = DateTime(2026, 11, 5, 10).millisecondsSinceEpoch; // 16 days
    final phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201', date: old),
      sms(2, 'AX-HDFCBK-T', 'Balance is Rs 500', date: old),
    ]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
      now: () => DateTime(2026, 11, 21, 12),
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(home: SyncInfoScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('otp-daily')),
      100,
    );
    expect(find.text('Older than 15 days'), findsOneWidget);
    expect(find.text('1 OTP'), findsOneWidget);
    Switch daily() => tester.widget(find.byType(Switch));
    expect(daily().onChanged, isNull);
    expect(find.text('Look at the old OTPs below first'), findsOneWidget);

    // Grey, but not dead: a tap on it opens the list it waits for.
    await tester.tap(find.byKey(const ValueKey('otp-daily')));
    await tester.pumpAndSettle();
    expect(find.byType(OldOtpsScreen), findsOneWidget);
    expect(find.text('AX-HDFCBK-T'), findsOneWidget); // only the OTP
    await tester.tap(find.text('Clear 1 OTP'));
    await tester.pumpAndSettle();
    expect(find.text('Clear 1 OTP?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-clear')));
    await tester.pump(); // the bar's animation starts
    await tester.pump(const Duration(milliseconds: 500)); // in: window opens
    await tester.pump(undoWindow + const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect([for (final k in app.deleted.single) k.id], [1]);
    expect(phone.store.keys, [2]);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(daily().onChanged, isNotNull);

    // Cleared every day; fewer days turn that off, and the box says so first.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(daily().value, isTrue);
    await tester.ensureVisible(find.byKey(const ValueKey('otp-days')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('otp-days')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Fewer days turn off the daily clearing.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const ValueKey('otp-days-field')), '7');
    await tester.tap(find.byKey(const ValueKey('otp-days-save')));
    await tester.pumpAndSettle();
    expect(daily().value, isFalse);
    expect(find.text('Look at the old OTPs below first'), findsOneWidget);
  });

  testSift('Storage → Keep OTPs for: 15 days; 0 and 400 refused; '
      '1 day changes every line', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final dayAndHour = DateTime(2026, 11, 20, 10).millisecondsSinceEpoch;
    final phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201', date: dayAndHour),
    ]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
      now: () => DateTime(2026, 11, 21, 12),
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(home: SyncInfoScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('otp-daily')),
      100,
    );
    expect(find.text('15 days'), findsOneWidget);
    expect(find.text('None'), findsOneWidget);

    Future<void> enter(String days) async {
      await tester.enterText(
        find.byKey(const ValueKey('otp-days-field')),
        days,
      );
      await tester.tap(find.byKey(const ValueKey('otp-days-save')));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byKey(const ValueKey('otp-days')));
    await tester.pumpAndSettle();
    await enter('0');
    expect(find.text('A number from 1 to 365'), findsOneWidget);
    await enter('400');
    expect(find.text('A number from 1 to 365'), findsOneWidget);
    await enter('1');
    expect(find.byKey(const ValueKey('otp-days-field')), findsNothing);
    expect(find.text('1 day'), findsOneWidget);
    expect(find.text('Older than a day'), findsOneWidget);
    expect(find.text('1 OTP'), findsOneWidget);
    expect(await repository.otpMaxAgeDays(), 1);
  });

  testSift('a note offers to make Sift SMS the SMS app; once it is, New '
      'message is there', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp(isDefaultApp: false);
    final phone = FakePhone([sms(1, '+919811100022', 'hi')]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final permissions = FakePermissions(Access.granted);
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (repository: repository, permissions: permissions),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(switchNote), findsOneWidget);
    expect(find.text('New message'), findsNothing);
    await tester.tap(find.text('Switch to $siftSms'));
    await tester.pumpAndSettle();
    expect(app.requests, 1);
    expect(find.byKey(switchNote), findsNothing);

    await tester.tap(find.text('New message'));
    await tester.pumpAndSettle();
    expect(find.byType(ComposeScreen), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('compose-to')),
      '+919800000001',
    );
    await tester.enterText(
      find.byKey(const ValueKey('reply-field')),
      'Hello there',
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(app.sent.single.address, '+919800000001');
    // The conversation with that number takes the compose screen's place.
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.byType(ComposeScreen), findsNothing);
  });

  testSift('compose: picking a contact sends to the number as saved, '
      'country code kept', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final phone = FakePhone(const [])
      ..book = [ContactNumber(number: '+44 7700 900-123', name: 'Tom')];
    await tester.pumpWidget(
      MaterialApp(
        home: ComposeScreen(
          repository: SmsRepository(
            db,
            phone,
            contactsAllowed: () async => true,
            sort: sortHere,
            app: app,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('compose-to')), 'to');
    await tester.pump();
    await tester.tap(find.text('Tom'));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('reply-field')), 'Hi');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(app.sent.single.address, '+447700900123'); // not 7700900123
  });

  // ---- The contact card ------------------------------------------

  Future<FakeSmsApp> openChat(
    WidgetTester tester, {
    required String senderKey,
    required String title,
    String? address,
    List<SmsMessage> messages = const [],
    List<ContactNumber> book = const [],
  }) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final phone = FakePhone(messages)..book = book;
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => true,
      sort: sortHere,
      app: app,
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          repository: repository,
          senderKey: senderKey,
          title: title,
          address: address,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return app;
  }

  final asha = [
    ContactNumber(
      number: '+91 90000 12345',
      name: 'Asha',
      contactId: 1,
      label: 'Mobile',
    ),
    ContactNumber(
      number: '+91 98111 22233',
      name: 'Asha',
      contactId: 1,
      label: 'Work',
    ),
  ];

  testSift("a saved contact's chat shows the card: name, the number, its "
      'label, the other number, call', (tester) async {
    final app = await openChat(
      tester,
      senderKey: '9000012345',
      title: 'Asha',
      messages: [sms(1, '+919000012345', 'Reached home')],
      book: asha,
    );
    expect(find.byKey(const ValueKey('contact-card')), findsOneWidget);
    // The name is in the bar only, never twice; the card
    // has the number and its label.
    expect(find.text('Asha'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Asha')),
      findsOneWidget,
    );
    expect(find.text('+919000012345'), findsOneWidget);
    expect(find.text('Mobile'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('contact-card-call')));
    await tester.pump();
    expect(app.dialed, ['+919000012345']);

    await tester.tap(find.text('1 more number'));
    await tester.pumpAndSettle();
    expect(find.text('Other numbers of Asha'), findsOneWidget);
    await tester.tap(find.text('+919811122233'));
    // The chat looks up that number's messages first (a database read).
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    // No messages with the work number yet: New message, To filled in.
    expect(find.byType(ComposeScreen), findsOneWidget);
    expect(find.text('+919811122233'), findsWidgets);
  });

  testSift("an unknown number's chat says Not in contacts and offers Add "
      'contact; a business sender gets no card', (tester) async {
    final app = await openChat(
      tester,
      senderKey: '9800000001',
      title: '+919800000001',
      address: '+919800000001',
      messages: [sms(1, '+919800000001', 'Hello')],
    );
    expect(find.text('Not in contacts'), findsOneWidget);
    await tester.tap(find.text('Add contact'));
    await tester.pump();
    expect(app.addedContacts, ['+919800000001']);

    await openChat(
      tester,
      senderKey: 'HDFCBK',
      title: 'AX-HDFCBK-T',
      messages: [sms(2, 'AX-HDFCBK-T', 'Rs 500 debited')],
    );
    expect(find.byKey(const ValueKey('contact-card')), findsNothing);
    expect(
      find.text('AX-HDFCBK-T'),
      findsOneWidget,
      reason: 'no card: name stays',
    );
  });

  testSift('contacts access off: the card says so, shows the number (not a '
      'cached name) and still offers Add contact', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    final phone = FakePhone([sms(1, '+919000012345', 'Reached home')]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          repository: repository,
          senderKey: '9000012345',
          title: 'Asha', // a name cached from an earlier read
          address: '+919000012345',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Contacts access off'), findsOneWidget);
    expect(find.text('Not in contacts'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('contact-card-call')));
    await tester.pump();
    expect(app.dialed, ['+919000012345']);
    await tester.tap(find.text('Add contact'));
    await tester.pump();
    expect(app.addedContacts, ['+919000012345']);
  });

  testSift('New message: a two-number contact shows two rows with labels; '
      'picking one shows the card under To', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    await tester.pumpWidget(
      MaterialApp(
        home: ComposeScreen(
          repository: SmsRepository(
            db,
            FakePhone(const [])..book = asha,
            contactsAllowed: () async => true,
            sort: sortHere,
            app: FakeSmsApp(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('contact-card')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('compose-to')), 'ash');
    await tester.pump();
    expect(find.text('+919000012345 · Mobile'), findsOneWidget);
    expect(find.text('+919811122233 · Work'), findsOneWidget);
    await tester.tap(find.text('+919811122233 · Work'));
    await tester.pump();
    expect(find.byKey(const ValueKey('contact-card')), findsOneWidget);
    expect(find.text('1 more number'), findsOneWidget);
  });

  testSift('compose won\'t send to a name that is not a number', (
    tester,
  ) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final app = FakeSmsApp();
    await tester.pumpWidget(
      MaterialApp(
        home: ComposeScreen(
          repository: SmsRepository(
            db,
            FakePhone(const []),
            contactsAllowed: () async => false,
            sort: sortHere,
            app: app,
          ),
          to: 'Aarti',
          body: 'hi',
        ),
      ),
    );
    await tester.pumpAndSettle();
    final send = tester.widget<FilledButton>(
      find.byKey(const ValueKey('send')),
    );
    expect(send.onPressed, isNull);
    // And says why.
    const why = 'Contacts access is off, so type a number';
    expect(find.text(why), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('compose-to')),
      '+91 90000 12345',
    );
    await tester.pumpAndSettle();
    expect(find.text(why), findsNothing);
  });

  // ---- Permissions ------------------------------------------------

  Future<void> openWithApp(
    WidgetTester tester,
    FakeSmsApp app,
    FakePermissions permissions,
  ) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone([sms(1, '+919811100022', 'hi')]);
    app.phone = phone;
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: app,
    );
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (repository: repository, permissions: permissions),
      ),
    );
    await tester.pumpAndSettle();
  }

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

  testSift('the red note: only while Sift SMS is the SMS app and something '
      'will not ring; it says what, and opens what fixes it', (tester) async {
    final app = FakeSmsApp()..notifState = notif(app: false);
    final permissions = FakePermissions(Access.granted);
    await openWithApp(tester, app, permissions);
    expect(find.byKey(quietNote), findsOneWidget);
    expect(find.byKey(switchNote), findsNothing); // one note at a time
    expect(find.text('Nothing will ring'), findsOneWidget);
    // Android can ask in a box of its own: one tap.
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(permissions.notificationAsks, 1);
    // A refusal goes to Sift SMS's notification page, not App info.
    expect(permissions.askHadSettingsPage, isTrue);

    app.notifState = notif(codes: false);
    await hideAndReturn(tester);
    expect(find.text('OTPs will not ring'), findsOneWidget);
    // One large line on a screen: the note's, not the unread count's too.
    expect(
      find.textContaining('unread today', findRichText: true),
      findsNothing,
    );
    expect(find.text('OTP notifications are off'), findsOneWidget);

    app.notifState = notif(messages: false);
    await hideAndReturn(tester);
    expect(find.text('New messages will not ring'), findsOneWidget);
    expect(find.text('Message notifications are off'), findsOneWidget);

    // Both kinds off: OTPs don't ring either.
    app.notifState = notif(messages: false, codes: false);
    await hideAndReturn(tester);
    expect(find.text('Nothing will ring'), findsOneWidget);

    await tester.tap(find.text('See how to fix'));
    await tester.pumpAndSettle();
    expect(find.byType(SmsPermissionsScreen), findsOneWidget);
    app.notifState = notif(); // fixed there
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(quietNote), findsNothing);
  });

  testSift('the switch made in Permissions or in a chat: the list under it '
      'doesn’t ask for phone and notifications again', (tester) async {
    for (final inChat in [false, true]) {
      final app = FakeSmsApp(isDefaultApp: false);
      await openWithApp(tester, app, FakePermissions(Access.granted));
      if (inChat) {
        await tester.tap(find.text('+919811100022'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Switch'));
      } else {
        await tester.tap(find.byType(PopupMenuButton<void>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Permissions'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('perm-fix')));
      }
      await tester.pumpAndSettle();
      expect(app.requests, 1, reason: 'in a chat: $inChat');
      await hideAndReturn(tester); // Android's box closing resumes the app
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(app.permissionAsks, 0, reason: 'in a chat: $inChat');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testSift('no quiet card when everything is on', (tester) async {
    await openWithApp(
      tester,
      FakeSmsApp()..notifState = notif(),
      FakePermissions(Access.granted),
    );
    expect(find.byKey(quietNote), findsNothing);
  });

  testSift('no quiet card when Sift SMS is not the SMS app: the default card '
      'stays', (tester) async {
    await openWithApp(
      tester,
      FakeSmsApp(isDefaultApp: false)..notifState = notif(app: false),
      FakePermissions(Access.granted),
    );
    expect(find.byKey(quietNote), findsNothing);
    expect(find.byKey(switchNote), findsOneWidget);
  });

  testSift('no quiet card when the state cannot be read', (tester) async {
    await openWithApp(
      tester,
      FakeSmsApp()
        ..notifState = notif(app: false)
        ..failNotificationState = true,
      FakePermissions(Access.granted),
    );
    expect(find.byKey(quietNote), findsNothing);
  });

  testSift('the red note says so when Android could not ask', (tester) async {
    final app = FakeSmsApp()..notifState = notif(app: false);
    await openWithApp(
      tester,
      app,
      FakePermissions(Access.granted)..failActions = true,
    );
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t open that setting'), findsOneWidget);
  });

  testSift('the red note when Android can’t ask any more: the way there', (
    tester,
  ) async {
    await openWithApp(
      tester,
      FakeSmsApp()..notifState = notif(app: false, canAsk: false),
      FakePermissions(Access.granted),
    );
    expect(find.text('Turn on'), findsNothing);
    expect(find.text('See how to fix'), findsOneWidget);
  });

  testSift('Not now leaves one line with the switch; the note returns with '
      'words of its own once Sift SMS was the SMS app and no longer is', (
    tester,
  ) async {
    final app = FakeSmsApp(isDefaultApp: false);
    await openWithApp(tester, app, FakePermissions(Access.granted));
    expect(find.byKey(switchNote), findsOneWidget);
    expect(find.text('$siftSms is not your SMS app'), findsNothing);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    await hideAndReturn(tester);
    expect(find.byKey(switchNote), findsNothing);
    expect(find.text('$siftSms is not your SMS app'), findsOneWidget);
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(app.requests, 1);
    expect(find.text('$siftSms is not your SMS app'), findsNothing);

    app.isDefaultApp = false;
    await hideAndReturn(tester);
    expect(find.byKey(switchNote), findsOneWidget);
    expect(find.text('$siftSms is no longer your SMS app'), findsOneWidget);
  });

  testSift('⋮ has Permissions while SMS access is off, and it opens the '
      'screen', (tester) async {
    final permissions = FakePermissions(Access.denied);
    await openWithApp(tester, FakeSmsApp(), permissions);
    expect(find.text('Let $siftSms read your messages'), findsOneWidget);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Storage'), findsNothing);
    await tester.tap(find.text('Permissions'));
    await tester.pumpAndSettle();
    expect(find.byType(SmsPermissionsScreen), findsOneWidget);
    expect(find.text('SMS access'), findsOneWidget);
  });

  testSift('⋮ has Permissions above Storage once the inbox is '
      'ready', (tester) async {
    await openWithApp(tester, FakeSmsApp(), FakePermissions(Access.granted));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Permissions')).dy,
      lessThan(tester.getTopLeft(find.text('Storage')).dy),
    );
  });

  // ---- Move a sender ------------------------------------------------

  Finder choice(InboxTab tab) => find.byKey(ValueKey(('move-to', tab)));

  Future<void> moveFromChat(WidgetTester tester, Finder pick) async {
    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to another tab'));
    await tester.pumpAndSettle();
    await tester.tap(pick);
    await tester.pumpAndSettle();
  }

  testSift('move from a chat: the sheet ticks today’s tab, the inbox opens '
      'where it went, Undo brings it back', (tester) async {
    await openChats(tester, threeBanks());
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to another tab'));
    await tester.pumpAndSettle();
    expect(find.text('Move AX-HDFCBK-T to which tab?'), findsOneWidget);
    expect(find.textContaining('What rings stays the same.'), findsOneWidget);
    expect(
      find.descendant(
        of: choice(InboxTab.transactions),
        matching: find.byIcon(Icons.check),
      ),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.text('Let $siftSms sort'), findsNothing); // never moved yet

    await tester.tap(choice(InboxTab.promotions));
    await tester.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsNothing);
    expect(selectedTab(tester), InboxTab.promotions);
    expect(hdfc, findsOneWidget);
    expect(find.text('Moved AX-HDFCBK-T to Offers'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(hdfc, findsNothing);
    await showTab(tester, 'Transactional');
    expect(hdfc, findsOneWidget);
  });

  testSift('move: choosing the tab it is in, or closing the sheet, changes '
      'nothing', (tester) async {
    await openChats(tester, threeBanks());
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    await moveFromChat(tester, choice(InboxTab.transactions));
    expect(find.byType(ConversationScreen), findsOneWidget);
    expect(find.textContaining('Moved'), findsNothing);
  });

  testSift('a moved sender can be sorted by Sift SMS again, long after Undo '
      'is gone', (tester) async {
    await openChats(tester, threeBanks());
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    await moveFromChat(tester, choice(InboxTab.promotions));
    await undoRunsOut(tester);
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    await moveFromChat(tester, find.text('Let $siftSms sort'));
    expect(find.text('$siftSms sorts AX-HDFCBK-T again'), findsOneWidget);
    expect(selectedTab(tester), InboxTab.transactions);
    expect(hdfc, findsOneWidget);
  });

  testSift('a sender in two tabs: the sheet says how many are where and ticks '
      'none', (tester) async {
    await openChats(tester, [
      sms(1, 'AX-HDFCBK-T', 'Rs 500 debited'),
      sms(2, 'AX-HDFCBK-T', 'Rs 600 debited'),
      sms(3, 'AX-HDFCBK-P', 'Flat 50% off'),
    ]);
    await tester.tap(hdfc);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chat-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to another tab'));
    await tester.pumpAndSettle();
    expect(find.text('Now: 1 in Offers, 2 in Transactional.'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testSift('picking: Move takes every ticked chat, opens the tab they went '
      'to, and one Undo brings all back; closing the sheet keeps the ticks', (
    tester,
  ) async {
    await openChats(tester, threeBanks());
    await pick(tester, [hdfc, icici]);
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    expect(find.text('Move 2 chats to which tab?'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    await tester.tap(choice(InboxTab.personal));
    await tester.pumpAndSettle();
    expect(find.textContaining('selected'), findsNothing);
    expect(selectedTab(tester), InboxTab.personal);
    expect(hdfc, findsOneWidget);
    expect(icici, findsOneWidget);
    expect(axis, findsNothing);
    expect(find.text('Moved 2 chats to Personal'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('No personal messages'), findsOneWidget);
  });

  testSift('no Move for a chat whose sender can’t be told from others', (
    tester,
  ) async {
    await openChats(tester, [
      sms(1, '', 'from nobody one'),
      sms(2, 'AX-ICICIB-T', 'Card used for Rs 99'),
    ]);
    await pick(tester, [find.text('Unknown sender')]);
    expect(find.text('Move'), findsNothing);
    // With another ticked, Move takes that one.
    await tester.tap(icici);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move'));
    await tester.pumpAndSettle();
    expect(find.text('Move AX-ICICIB-T to which tab?'), findsOneWidget);
  });

  // ---- The look ------------------------------------------------------

  /// Sift SMS on Personal at [now], which the test can move on.
  Future<FakePhone> openAt(
    WidgetTester tester,
    List<SmsMessage> messages,
    DateTime Function() now,
  ) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone(messages);
    final repository = SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      now: now,
    );
    await tester.pumpWidget(
      MessagesApp(
        smsDeps: () => (
          repository: repository,
          permissions: FakePermissions(Access.granted),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return phone;
  }

  final unreadToday = find.textContaining('unread today', findRichText: true);

  testSift('today’s chats come first, under how many of their messages are '
      'unread; midnight starts it again with the app open', (tester) async {
    var now = DateTime(2026, 11, 21, 23, 50);
    int ago(Duration d) => now.subtract(d).millisecondsSinceEpoch;
    await openAt(tester, [
      sms(
        1,
        '+919800000001',
        'today, twice',
        read: false,
        date: ago(const Duration(hours: 2)),
      ),
      sms(
        2,
        '+919800000001',
        'today, again',
        read: false,
        date: ago(const Duration(hours: 1)),
      ),
      sms(3, '+919800000002', 'read', date: ago(const Duration(hours: 3))),
      sms(
        4,
        '+919800000003',
        'yesterday',
        read: false,
        date: ago(const Duration(days: 1)),
      ),
    ], () => now);
    expect(
      find.textContaining('2 unread today', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Today'), findsNothing); // the count says it
    final earlier = tester.getTopLeft(find.text('Earlier')).dy;
    expect(tester.getTopLeft(find.text('+919800000002')).dy, lessThan(earlier));
    expect(
      tester.getTopLeft(find.text('+919800000003')).dy,
      greaterThan(earlier),
    );
    // The tab counts every unread one, yesterday's too.
    expect(unreadOn(tester, InboxTab.personal), 3);

    now = DateTime(2026, 11, 22, 0, 0, 2);
    await tester.pump(const Duration(minutes: 11));
    await tester.pumpAndSettle();
    expect(unreadToday, findsNothing);
    expect(find.text('Earlier'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('+919800000001')).dy,
      greaterThan(tester.getTopLeft(find.text('Earlier')).dy),
    );
    expect(unreadOn(tester, InboxTab.personal), 3);
  });

  testSift('All says how many of every tab’s are unread today, though the bar '
      'puts no count on it', (tester) async {
    final now = DateTime(2026, 11, 21, 12);
    final at = now.millisecondsSinceEpoch - 1000;
    await openAt(tester, [
      sms(1, 'AD-MYNTRA-P', 'Flat 50% off', read: false, date: at),
      sms(2, 'AX-HDFCBK-T', 'Rs 500 debited', read: false, date: at),
    ], () => now);
    await showTab(tester, 'All');
    expect(
      find.textContaining('2 unread today', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey(InboxTab.all)),
        matching: find.byType(CountBadge),
      ),
      findsNothing,
    );
    expect(unreadOn(tester, InboxTab.promotions), 1);
    expect(unreadOn(tester, InboxTab.personal), 0);

    // Large text has no room for the large count: the label says it where the
    // bar has no number.
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(unreadToday, findsNothing);
    expect(find.text('Today · 2 unread'), findsOneWidget);
    await showTab(tester, 'Offers');
    expect(find.text('Today · 1 unread'), findsOneWidget);
    await showTab(tester, 'Personal');
    expect(find.textContaining('Today'), findsNothing);
  });

  testSift('under a note the small label says how many are unread today', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await openChats(tester, [
      sms(1, 'AX-HDFCBK-T', 'Rs 500 debited', read: false, date: now),
      sms(2, 'AX-ICICIB-T', 'Rs 99 debited', read: false, date: now),
    ], isDefault: false);
    expect(find.text('Not now'), findsOneWidget); // the note
    expect(unreadToday, findsNothing);
    expect(find.text('Today · 2 unread'), findsOneWidget);
  });

  testSift('nothing unread today: a plain Today label; Starred has neither', (
    tester,
  ) async {
    final now = DateTime(2026, 11, 21, 12);
    await openAt(tester, [
      sms(1, '+919800000001', 'hi', date: now.millisecondsSinceEpoch - 1000),
    ], () => now);
    expect(find.text('Today'), findsOneWidget);
    expect(unreadToday, findsNothing);
    expect(find.text('Earlier'), findsNothing);
    await showTab(tester, 'Starred');
    expect(find.text('Today'), findsNothing);
  });

  testSift('a message that just failed offers Retry without a tap; not the '
      'SMS app, it doesn’t', (tester) async {
    final failed = [
      sms(
        1,
        '+919811100022',
        'failed one',
        type: 5,
        date: DateTime.now().millisecondsSinceEpoch - 60000,
      ),
    ];
    final app = FakeSmsApp();
    await openPerson(tester, app, messages: failed);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(app.resent, [1]);
    await tester.pumpWidget(const SizedBox()); // a chat of its own next

    await openPerson(tester, FakeSmsApp(isDefaultApp: false), messages: failed);
    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });

  testSift('Retry sends once, however often it is tapped, also from the chat '
      'opened again, until the phone has answered', (tester) async {
    final at = DateTime.now().millisecondsSinceEpoch - 60000;
    SmsMessage failed(int date) =>
        sms(1, '+919811100022', 'failed one', type: 5, date: date);
    final app = FakeSmsApp()..failResend = true;
    final repository = await openPerson(tester, app, messages: [failed(at)]);
    // Refused at once: said, and Retry is there again.
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not send'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    app
      ..failResend = false
      ..resent.clear();
    await tester.tap(find.text('Retry'));
    await tester.tap(find.text('Retry'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(app.resent, [1]);
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Sending…'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: ConversationScreen(
          repository: repository,
          senderKey: '9811100022',
          title: '+919811100022',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sending…'), findsOneWidget);

    // It failed again: the phone dates it anew, and Retry is back.
    app.phone!.store[1] = failed(at + 30000);
    final syncing = repository.sync();
    await tester.pumpAndSettle();
    await syncing;
    await tester.pumpAndSettle();
    expect(find.text('Sending…'), findsNothing);
    expect(find.text('Retry'), findsOneWidget);
  });

  testSift('typing on a small phone with the largest text: a message in view, '
      'Send above the keyboard', (tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.padding = const FakeViewPadding(top: 48);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await openPerson(
      tester,
      theme: LookTheme.light(),
      FakeSmsApp(
        simCards: [
          SimCard(subId: 1, slot: 0, label: 'Mobile A'),
          SimCard(subId: 2, slot: 1, label: 'Mobile B'),
        ],
      ),
    );
    expect(find.byType(ContactCard), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reply-field')),
      'one\ntwo\nthree\nfour\nfive',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ContactCard), findsNothing); // back with the keyboard
    final send = tester.getRect(find.byKey(const ValueKey('send')));
    expect(send.bottom, lessThanOrEqualTo(640 - 280));
    expect(tester.getSize(find.byType(ListView).first).height, greaterThan(48));
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.byType(ContactCard), findsOneWidget);
    // What was typed stayed.
    expect(find.textContaining('five'), findsOneWidget);

    // Sideways in this text there is no room for the card either.
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ContactCard), findsNothing);
    tester.view.physicalSize = const Size(720, 1280);

    // Usual text: the card stays while typing, and with the phone sideways.
    tester.platformDispatcher.textScaleFactorTestValue = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ContactCard), findsOneWidget);
    tester.view.viewInsets = FakeViewPadding.zero;
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ContactCard), findsOneWidget);
  });

  testSift('the same on Android 14, which grows large text less than small', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.padding = const FakeViewPadding(top: 48);
    addTearDown(tester.view.reset);
    await openPerson(
      tester,
      FakeSmsApp(),
      theme: LookTheme.light(),
      textScaler: const _Android14Largest(),
    );
    expect(find.byType(ContactCard), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 560);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reply-field')),
      'one\ntwo\nthree\nfour\nfive',
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ContactCard), findsNothing);
    expect(tester.getSize(find.byType(ListView).first).height, greaterThan(48));
  });

  testSift('switched in Android’s settings with a chat open: the box takes the '
      'line’s place, and the other way round', (tester) async {
    final app = FakeSmsApp(isDefaultApp: false);
    await openPerson(tester, app);
    final line = find.text('To reply, make $siftSms your SMS app');
    expect(line, findsOneWidget);
    app.isDefaultApp = true;
    await hideAndReturn(tester);
    expect(line, findsNothing);
    expect(find.byKey(const ValueKey('reply-bar')), findsOneWidget);
    app.isDefaultApp = false;
    await hideAndReturn(tester);
    expect(line, findsOneWidget);
    expect(find.byKey(const ValueKey('reply-bar')), findsNothing);
  });

  testSift('a first read cut short: nothing says the messages are all here '
      'until the rest are', (tester) async {
    final db = SiftDb(NativeDatabase.memory());
    _open.add(db);
    final phone = FakePhone(
      [for (var i = 1; i <= 40; i++) sms(i, 'AX-HDFCBK-T', 'Rs $i debited')],
      pageSize: 10,
      failAfterPages: 1,
    );
    SmsRepository open() => SmsRepository(
      db,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
      app: FakeSmsApp(isDefaultApp: false, phone: phone),
    );
    var stopped = false;
    final cut = open().sync().then(
      (_) {},
      onError: (_) {
        stopped = true;
      },
    );
    await tester.pumpAndSettle();
    await cut;
    expect(stopped, isTrue);
    phone.failReads = 1 << 20; // the next one doesn't get through either
    final repository = open();
    await tester.pumpWidget(
      MaterialApp(
        home: InboxScreen(
          repository: repository,
          permissions: FakePermissions(Access.granted),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(switchNote), findsNothing);
    phone.failReads = 0;
    await hideAndReturn(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(switchNote), findsOneWidget);
    expect(find.textContaining('40', findRichText: true), findsWidgets);
  });

  testSift('Old OTP only when the message states how long its code is valid '
      'and that has passed; it still copies', (tester) async {
    await openThread(
      tester,
      '',
      phone: FakePhone([
        sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201. Valid for 10 mins'),
        sms(2, 'AX-HDFCBK-T', 'Your delivery OTP is 4417. Show it at the door'),
      ]),
    );
    expect(find.textContaining('Old OTP · '), findsOneWidget);
    expect(find.text('553201'), findsOneWidget);
    expect(find.text('4417'), findsOneWidget);
  });

  testSift('a number in a message: Copy and Add contact', (tester) async {
    final app = await openChat(
      tester,
      senderKey: '9000012345',
      title: 'Asha',
      messages: [
        sms(1, '+919000012345', 'New number: 98111 22233'),
        sms(2, '+919000012345', 'And mine: 98111 44455', type: 2),
      ],
      book: asha,
    );
    await tester.tapOnText(find.textRange.ofSubstring('98111 22233'));
    await tester.pumpAndSettle();
    expect(find.text('From Asha’s message'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('98111 44455'));
    await tester.pumpAndSettle();
    expect(find.text('From your message'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('98111 22233'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add contact'));
    await tester.pumpAndSettle();
    expect(app.addedContacts, ['98111 22233']);
  });
}

/// Android 14's text at 2.0, from its own table: small sizes double, large ones
/// hardly grow, 100 and up not at all.
class _Android14Largest extends TextScaler {
  const _Android14Largest();

  static const _from = [0, 8, 10, 12, 14, 18, 20, 24, 30, 100];
  static const _to = [0, 16, 20, 24, 26, 30, 34, 36, 38, 100];

  @override
  double scale(double fontSize) {
    if (fontSize >= 100) return fontSize;
    final i = _from.lastIndexWhere((s) => s <= fontSize);
    final part = (fontSize - _from[i]) / (_from[i + 1] - _from[i]);
    return _to[i] + part * (_to[i + 1] - _to[i]);
  }

  @override
  double get textScaleFactor => 2;
}

/// Every [TextSpan] under [span], flattened.
Iterable<TextSpan> _spans(InlineSpan span) sync* {
  if (span is TextSpan) {
    yield span;
    for (final c in span.children ?? const <InlineSpan>[]) {
      yield* _spans(c);
    }
  }
}
