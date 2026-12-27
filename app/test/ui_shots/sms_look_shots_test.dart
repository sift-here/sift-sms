// Every Sift SMS screen in its new look, pictured
// (made-up messages only). Runs only with
// --dart-define=UI_SHOTS=<dir>.
import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/compose/compose_screen.dart';
import 'package:sift_sms/features/sms/ui/conversation/conversation_screen.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_screen.dart';
import 'package:sift_sms/features/sms/ui/inbox/inbox_tabs.dart';
import 'package:sift_sms/features/sms/ui/info/old_otps_screen.dart';
import 'package:sift_sms/features/sms/ui/info/sync_info_screen.dart';

import '../support/fakes.dart';
import 'shots.dart';

const _aarti = '+919811100022';

int _ago({int days = 0, int minutes = 0}) => DateTime.now()
    .subtract(Duration(days: days, minutes: minutes))
    .millisecondsSinceEpoch;

/// Today, whatever the hour the pictures are taken at.
int _today(int minutesAgo) {
  final at = _ago(minutes: minutesAgo);
  final n = DateTime.now();
  final start = DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
  return at > start ? at : start + 60000 - minutesAgo;
}

List<SmsMessage> _messages() => [
  sms(
    1,
    'AX-EXBANK-T',
    'Your OTP is 553201 for Rs 1,249 at a shop. Valid for 10 mins. Do not '
        'share it with anyone.',
    read: false,
    date: _today(4),
  ),
  sms(
    2,
    'AX-SAMPBK-S',
    'Rs 540 debited from A/c XX3344 on UPI to Ravi Stores. Not you? Call '
        '1800 123 4567.',
    read: false,
    date: _today(9),
  ),
  sms(
    3,
    'AX-SAMPBK-S',
    'Rs 90 debited from A/c XX3344 on UPI to Metro.',
    read: false,
    date: _today(12),
  ),
  sms(4, 'VM-PARCEL-S', 'Your parcel arrives today.', date: _today(20)),
  sms(
    5,
    'JD-MYTELE-S',
    'Your bill of Rs 799 is due on 30 Dec.',
    date: _ago(days: 1),
  ),
  sms(
    6,
    'AX-EXBANK-T',
    'Your OTP is 208871. Valid for 10 mins.',
    date: _ago(days: 2),
  ),
  sms(
    7,
    'VM-DEMOBK-S',
    'Rs 12,000 credited to A/c XX9921.',
    date: _ago(days: 6),
  ),
  sms(8, 'AD-INSURE-S', 'Your premium was received.', date: _ago(days: 400)),
  sms(
    9,
    'AD-CLOTHS-P',
    'Flat 50% off ends tonight.',
    read: false,
    date: _today(30),
  ),
  sms(10, _aarti, 'Are you coming?', subId: 2, date: _today(16)),
  sms(11, _aarti, 'Yes, 10 minutes', type: 2, subId: 2, date: _today(14)),
  sms(
    12,
    _aarti,
    'Call the driver on 90000 33445 if you are late',
    subId: 1,
    read: false,
    date: _today(8),
  ),
  sms(13, _aarti, 'On it', type: 5, subId: 2, date: _today(6)),
  sms(14, '+919000012345', 'Reached home', date: _ago(days: 1)),
];

class _Scene {
  _Scene(this.tester, this.size, this.db, this.repo, this.app);

  final WidgetTester tester;
  final ShotSize size;
  final SiftDb db;
  final SmsRepository repo;
  final FakeSmsApp app;

  Future<void> show(Widget screen) async {
    await tester.pumpWidget(shotApp(screen, size));
    await tester.pumpAndSettle();
  }

  /// [screen] opened from another one, so it has its Back arrow.
  Future<void> open(Widget screen) async {
    await show(Scaffold(key: UniqueKey()));
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(builder: (_) => screen)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> inbox({InboxTab? tab, FakePermissions? permissions}) async {
    if (tab != null) await tester.runAsync(() => repo.saveLastTab(tab.name));
    await show(
      InboxScreen(
        key: UniqueKey(),
        repository: repo,
        permissions: permissions ?? FakePermissions(Access.granted),
      ),
    );
  }

  Future<void> tap(Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 10));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name, {bool settle = true}) =>
      takeShot(tester, 'look-$name', size, settle: settle);

  /// The keyboard's room at the bottom, or none.
  void keyboard({bool up = true}) =>
      tester.view.viewInsets = FakeViewPadding(bottom: up ? 560 : 0);
}

void _scene(
  String name,
  Future<void> Function(_Scene s) body, {
  List<SmsMessage>? messages,
  bool isDefault = true,
  bool contacts = false,
  bool sync = true,
}) {
  for (final size in [...shotSizes, largestText]) {
    testWidgets('$name — ${size.name}', skip: shotsSkip != null, (
      tester,
    ) async {
      await loadShotFonts();
      setShotView(tester, size);
      final phone = FakePhone(
        messages ?? _messages(),
        contacts: contacts ? const {'9811100022': 'Aarti'} : const {},
      );
      if (contacts) {
        phone.book = [
          ContactNumber(
            number: '+91 98111 00022',
            name: 'Aarti',
            contactId: 1,
            label: 'Mobile',
          ),
          ContactNumber(
            number: '+91 98111 77788',
            name: 'Aarti',
            contactId: 1,
            label: 'Work',
          ),
          ContactNumber(
            number: '+91 90000 12345',
            name: 'Aarav Desai',
            contactId: 2,
            label: 'Mobile',
          ),
        ];
      }
      final app = FakeSmsApp(
        isDefaultApp: isDefault,
        phone: phone,
        simCards: [
          SimCard(subId: 1, slot: 0, label: 'Mobile A'),
          SimCard(subId: 2, slot: 1, label: 'Mobile B'),
        ],
      );
      app.delivery = [
        DeliveryState(
          id: 11,
          date: phone.store[11]?.date ?? 0,
          sentAt: _today(14),
          deliveredAt: _today(13),
          failed: false,
        ),
      ];
      final db = SiftDb(NativeDatabase.memory());
      final repo = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => contacts,
        sort: sortHere,
        app: app,
      );
      if (sync) await tester.runAsync(repo.sync);
      await body(_Scene(tester, size, db, repo, app));
      expect(tester.takeException(), isNull); // nothing overflows
      await tester.pumpWidget(const SizedBox());
      final closing = db.close();
      await tester.pump(const Duration(seconds: 1));
      await closing;
    });
  }
}

SmsNotifState _codesOff() => SmsNotifState(
  appAllowed: true,
  messagesOn: true,
  codesOn: false,
  canAsk: true,
);

void main() {
  _scene('First run', sync: false, (s) async {
    await s.inbox(permissions: FakePermissions(Access.denied));
    await s.shot('m01-first-run');
  });

  _scene('Access off', sync: false, (s) async {
    await s.inbox(permissions: FakePermissions(Access.permanentlyDenied));
    await s.shot('m01d-access-off');
  });

  _scene('Reading, then the switch', isDefault: false, (s) async {
    await s.inbox(tab: InboxTab.transactions);
    await s.shot('m04-switch-note');
    s.repo.progress.value = (4210, 9412);
    await s.shot('m03-reading');
    s.repo.progress.value = null;
    await s.tester.pumpAndSettle();
    await s.tap(find.text('Not now'));
    await s.shot('m04-after-not-now');
  });

  _scene('Red note', (s) async {
    s.app.notifState = _codesOff();
    await s.inbox(tab: InboxTab.transactions);
    await s.shot('m29-otps-will-not-ring');
    await s.tap(find.text('See how to fix'));
    await s.shot('m28-permissions-codes-off');
  });

  _scene('The tabs', contacts: true, (s) async {
    await s.inbox(tab: InboxTab.transactions);
    await s.shot('m07-money');
    await s.tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await s.shot('m07-money-end');
    await s.inbox(tab: InboxTab.personal);
    await s.shot('m05-personal');
    await s.inbox(tab: InboxTab.all);
    await s.shot('m10-all');
    await s.inbox(tab: InboxTab.starred);
    await s.shot('m11-starred-empty');
  });

  _scene('Picking and moving', (s) async {
    await s.inbox(tab: InboxTab.transactions);
    final chats = find.textContaining('AX-', findRichText: true);
    await s.tester.ensureVisible(chats.first);
    await s.tester.pumpAndSettle();
    await s.tester.longPress(chats.first);
    await s.tester.pumpAndSettle();
    await s.shot('m15-picking');
    await s.tap(find.text('Move'));
    await s.shot('m16-move-sheet');
    await s.tester.ensureVisible(find.text('Offers').last);
    await s.tap(find.text('Offers').last);
    await s.shot('m17-moved');
  });

  _scene('A bank’s chat', (s) async {
    await s.open(
      ConversationScreen(
        repository: s.repo,
        senderKey: 'EXBANK',
        title: 'AX-EXBANK-T',
      ),
    );
    await s.shot('m12-codes');
    final text = find.textContaining('208871', findRichText: true).first;
    await s.tester.ensureVisible(text);
    await s.tester.pumpAndSettle();
    await s.tap(text);
    await s.shot('m12-tapped');
  });

  _scene('A person’s chat', contacts: true, (s) async {
    await s.open(
      ConversationScreen(
        repository: s.repo,
        senderKey: '9811100022',
        title: 'Aarti',
        address: _aarti,
      ),
    );
    await s.shot('m18-person');
    await s.tester.ensureVisible(
      find.textContaining('90000 33445', findRichText: true).first,
    );
    await s.tester.pumpAndSettle();
    await s.tester.tapOnText(find.textRange.ofSubstring('90000 33445'));
    await s.tester.pumpAndSettle();
    await s.shot('m27-number');
  });

  _scene('New message', contacts: true, (s) async {
    await s.open(ComposeScreen(repository: s.repo));
    await s.shot('m19-new-message');
    await s.tester.enterText(find.byKey(const ValueKey('compose-to')), 'aar');
    await s.shot('m19-contacts');
    await s.tap(find.textContaining('+919811177788'));
    await s.tester.enterText(
      find.byKey(const ValueKey('reply-field')),
      'Reaching in 10 minutes',
    );
    await s.shot('m20-ready');
  });

  _scene('The tabs with no count, small ones and large ones', (s) async {
    await s.open(
      Scaffold(
        body: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 12,
          children: [
            for (final (open, unread) in const [
              (InboxTab.personal, <InboxTab, int>{}),
              (
                InboxTab.transactions,
                {InboxTab.transactions: 3, InboxTab.all: 3},
              ),
              (
                InboxTab.personal,
                {
                  InboxTab.personal: 128,
                  InboxTab.promotions: 42,
                  InboxTab.all: 170,
                },
              ),
            ])
              InboxTabs(selected: open, unread: unread, onSelected: (_) {}),
          ],
        ),
      ),
    );
    for (final bar in find.byType(InboxTabs).evaluate()) {
      expect(bar.size!.height, lessThan(s.size.size.height / 3));
    }
    await s.shot('tabs');
  });

  _scene('Not the SMS app: a chat, and a name with no contacts', (s) async {
    await s.open(
      ConversationScreen(
        repository: s.repo,
        senderKey: '9811100022',
        title: 'Aarti',
      ),
    );
    await s.shot('m18-not-sms-app');
    await s.open(ComposeScreen(repository: s.repo, to: 'Aarti'));
    await s.shot('m19-no-contacts');
  }, isDefault: false);

  _scene('Search, from the button beside New message', (s) async {
    await s.inbox(tab: InboxTab.transactions);
    await s.shot('m13-1-button');
    await s.tester.tap(find.byTooltip('Search'));
    await s.tester.pump();
    await s.tester.pump();
    for (final at in const [1, 2, 3]) {
      await s.tester.pump(const Duration(milliseconds: 60));
      await s.shot('m13-2-opening-$at', settle: false);
    }
    s.keyboard();
    await s.shot('m13-3-search');
    await s.tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'debited',
    );
    await s.tester.pump(const Duration(seconds: 1));
    await s.shot('m13-4-results');
    // The largest text on a small phone has no room for the tabs over it.
    if (s.size.text == 2) s.keyboard(up: false);
    await s.tester.pumpAndSettle();
    await s.tap(find.byKey(const ValueKey(InboxTab.transactions)));
    await s.shot('m13-5-narrowed');
    s.keyboard(up: false);
    await s.shot('m13-6-no-keyboard');
    await s.tap(find.byKey(const ValueKey(InboxTab.starred)));
    await s.shot('m14-nothing-starred');
    await s.tap(find.byKey(const ValueKey(InboxTab.all)));
    s.keyboard();
    await s.tester.enterText(find.byKey(const ValueKey('search-field')), 'zzz');
    await s.tester.pump(const Duration(seconds: 1));
    await s.shot('m14-nothing');
    await s.tester.enterText(
      find.byKey(const ValueKey('search-field')),
      'debited',
    );
    s.keyboard(up: false);
    await s.tester.pumpAndSettle();
    await s.tester.tap(find.byType(BackButton));
    await s.tester.pump();
    await s.tester.pump(const Duration(milliseconds: 110));
    await s.shot('m13-7-closing', settle: false);
    await s.shot('m13-8-back');
  });

  _scene(
    'Storage',
    messages: [
      for (var i = 1; i <= 14; i++)
        sms(
          i,
          i.isEven ? 'AX-EXBANK-T' : 'JM-PAYAPP-S',
          'Your OTP is ${440000 + i * 37}. Valid for 10 mins.',
          date: _ago(days: 15 + i),
        ),
      ..._messages().map(
        (m) => sms(m.id + 100, m.address, m.body, date: m.date, type: m.type),
      ),
    ],
    (s) async {
      await s.open(SyncInfoScreen(repository: s.repo));
      await s.shot('m25-storage');
      await s.open(OldOtpsScreen(repository: s.repo));
      await s.shot('m26-old-otps');
      await s.tap(find.byKey(const ValueKey('clear-otps')));
      await s.shot('m26-clear');
    },
  );
}
