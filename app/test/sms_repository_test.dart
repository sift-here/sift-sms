import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sms_classifier/sms_classifier.dart';

import 'support/fakes.dart';

void main() {
  late SiftDb db;
  late FakePhone phone;
  late bool contactsAllowed;
  var clock = DateTime(2026, 11, 20, 12);

  SmsRepository repo({int batchSize = 2000, int sqlChunk = 500}) =>
      SmsRepository(
        db,
        phone,
        contactsAllowed: () async => contactsAllowed,
        sort: sortHere,
        batchSize: batchSize,
        sqlChunk: sqlChunk,
        now: () => clock,
      );

  Future<Message> row(int id) =>
      (db.select(db.messages)..where((m) => m.id.equals(id))).getSingle();

  setUp(() {
    db = SiftDb(NativeDatabase.memory());
    contactsAllowed = false;
    phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201. Valid for 10 mins'),
      sms(2, 'AD-MYNTRA-P', 'Flat 50% off. Shop now'),
      sms(3, '+919000012345', 'Reached home'),
    ], pageSize: 2);
  });
  tearDown(() => db.close());

  test('first sync pages through everything and stores the sorting', () async {
    final r = await repo().sync();
    expect(r.added, 3);
    expect(phone.readAllCalls, 1);
    expect(phone.byIdCalls, isEmpty);
    final otp = await row(1);
    expect(SmsCategory.values[otp.category], SmsCategory.transactions);
    expect(otp.otpCode, '553201');
    expect(otp.otpValidMs, const Duration(minutes: 10).inMilliseconds);
    expect(otp.senderKey, 'HDFCBK');
    expect(SmsCategory.values[(await row(2)).category], SmsCategory.promotions);
    expect(SmsCategory.values[(await row(3)).category], SmsCategory.personal);
  });

  test('a second sync with nothing changed reads no messages', () async {
    final rp = repo();
    await rp.sync();
    final r = await rp.sync();
    expect(r.changedAnything, isFalse);
    expect(phone.readAllCalls, 1);
    expect(phone.byIdCalls, isEmpty);
  });

  test('a new SMS is fetched by id, not by re-reading everything', () async {
    final rp = repo();
    await rp.sync();
    phone.store[4] = sms(4, 'VM-ICICIB', 'Dear Customer, 228834 is your OTP');
    final r = await rp.sync();
    expect(r.added, 1);
    expect(phone.byIdCalls, [
      [4],
    ]);
    expect((await row(4)).otpCode, '228834');
  });

  test('an id reused for a different message is replaced', () async {
    phone.store[3] = sms(
      3,
      '+919000012345',
      'Reached home',
      subId: 2,
      dateSent: 5,
    );
    final rp = repo();
    await rp.sync();
    expect((await row(3)).subId, 2);
    phone.store.remove(3);
    phone.store[3] = sms(3, 'AD-MYNTRA-P', 'New sale', date: 999);
    final r = await rp.sync();
    expect(r.added, 1);
    final replaced = await row(3);
    expect(replaced.body, 'New sale');
    expect(
      replaced.subId,
      isNull,
      reason: 'old SIM must not stick to a reused id',
    );
    expect(replaced.dateSent, isNull);
    expect(SmsCategory.values[replaced.category], SmsCategory.promotions);
  });

  test('read and type changes update in place', () async {
    final rp = repo();
    await rp.sync();
    final old = phone.store[2]!;
    phone.store[2] = sms(2, old.address, old.body, date: old.date, read: false);
    final r = await rp.sync();
    expect(r.updated, 1);
    expect(r.added, 0);
    expect((await row(2)).read, isFalse);
  });

  test('a deleted SMS is deleted', () async {
    final rp = repo();
    await rp.sync();
    phone.store.remove(2);
    final r = await rp.sync();
    expect(r.deleted, 1);
    expect(await db.select(db.messages).get(), hasLength(2));
  });

  test('gaining a contact re-sorts that sender without fetching', () async {
    final rp = repo();
    phone.store[5] = sms(5, '+919811100000', 'Your OTP for login is 553201');
    await rp.sync();
    expect(
      SmsCategory.values[(await row(5)).category],
      SmsCategory.transactions,
    );
    contactsAllowed = true;
    phone.contacts = {'9811100000': 'Ravi'};
    final r = await rp.sync();
    expect(r.resorted, 1);
    expect(r.added, 0);
    final now = await row(5);
    expect(now.contactName, 'Ravi');
    expect(now.isContact, isTrue);
    expect(SmsCategory.values[now.category], SmsCategory.personal);
    expect(now.otpCode, isNull);
  });

  test('rows sorted by an older classifier are re-sorted', () async {
    final rp = repo();
    await rp.sync();
    await (db.update(db.messages)..where((m) => m.id.equals(1))).write(
      const MessagesCompanion(classifierVersion: Value(0)),
    );
    final r = await rp.sync();
    expect(r.resorted, 1);
    expect((await row(1)).classifierVersion, classifierVersion);
  });

  test('drafts are stored but kept out of the visible list', () async {
    phone.store[6] = sms(6, '', 'half-written reply', type: 3);
    await repo().sync();
    expect(await db.select(db.messages).get(), hasLength(4));
    final visible = await db.watchVisible().first;
    expect(visible.map((m) => m.id), isNot(contains(6)));
  });

  test('a sync asked for during a sync runs exactly once more', () async {
    final rp = repo();
    final a = rp.sync();
    final b = rp.sync();
    final c = rp.sync();
    await Future.wait([a, b, c]);
    expect(phone.idStateCalls, 2);
  });

  test('a failing contacts read does not stop the sync', () async {
    contactsAllowed = true;
    phone.contactsThrow = true;
    final r = await repo().sync();
    expect(r.added, 3);
  });

  test('sorting in the background isolate gives the same answers', () async {
    final batch = [
      ('AX-HDFCBK-T', 'Your OTP is 553201', false),
      ('+919000012345', 'hi', true),
    ];
    expect(await sortInIsolate(batch), await sortHere(batch));
  });

  group('move a sender', () {
    const personal = 0, money = 1, offers = 2;

    /// Sorting that waits for [gate] whenever it is set: a sync caught in the
    /// middle, with its messages sorted and not yet written.
    Completer<void>? gate;
    Completer<void>? reached;
    SmsRepository slow() => SmsRepository(
      db,
      phone,
      contactsAllowed: () async => contactsAllowed,
      sort: (batch) async {
        final sorted = await sortHere(batch);
        final g = gate;
        if (g != null) {
          gate = null; // only the first batch waits
          reached?.complete();
          await g.future;
        }
        return sorted;
      },
      now: () => clock,
    );
    setUp(() => gate = reached = null);

    test('old and new messages go, the rule beats the sorting and a contact '
        'read, and it lasts', () async {
      final rp = repo();
      await rp.sync();
      expect(await rp.moveSenders({'MYNTRA': money, '9000012345': offers}), {
        'MYNTRA': null,
        '9000012345': null,
      });
      expect((await row(2)).category, money);
      expect((await row(2)).rule, 'sender_rule');
      expect((await row(3)).category, offers);

      phone.store[4] = sms(4, 'VM-MYNTRA-P', 'Sale ends today');
      phone.store[5] = sms(5, '+919000012345', 'Home now');
      phone.contacts = {'9000012345': 'Asha'};
      contactsAllowed = true;
      await rp.sync();
      expect((await row(4)).category, money);
      expect((await row(5)).category, offers);
      expect((await row(3)).category, offers);
      expect((await row(3)).contactName, 'Asha');
      // Nothing left to do: a sync that changes nothing sorts nothing.
      expect((await rp.sync()).resorted, 0);
    });

    test('codes: kept when a bank leaves Money, found when a sender comes '
        'in', () async {
      phone.store[4] = sms(4, 'AD-MYNTRA-P', 'Your OTP is 771204');
      final rp = repo();
      await rp.sync();
      expect((await row(4)).otpCode, isNull);
      await rp.moveSenders({'HDFCBK': personal, 'MYNTRA': money});
      expect((await row(1)).category, personal);
      expect((await row(1)).otpCode, '553201');
      expect(
        (await row(1)).otpValidMs,
        const Duration(minutes: 10).inMilliseconds,
      );
      expect((await row(4)).otpCode, '771204');
    });

    test('a person moved to Money: the daily clear takes none of their '
        'messages', () async {
      phone = FakePhone(
        [
          sms(1, '+919811100022', 'The gate code is 4821', date: 1000),
          sms(2, '+919000012345', 'The locker code is 7781', date: 1000),
        ],
        contacts: {'9811100022': 'Asha'},
      );
      contactsAllowed = true;
      final app = FakeSmsApp(phone: phone);
      final rp = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => true,
        sort: sortHere,
        app: app,
        now: () => clock,
      );
      await rp.sync();
      await rp.setOtpClearDaily(true);
      await rp.moveSenders({'9811100022': money, '9000012345': money});
      expect((await row(1)).category, money);
      expect(await rp.oldOtps(), isEmpty);
      expect(await rp.clearOldOtpsIfDue(), 0);
      expect(phone.store, hasLength(2));
    });

    test('Undo: to no rule, and to the rule before', () async {
      final rp = repo();
      await rp.sync();
      final none = await rp.moveSenders({'HDFCBK': offers});
      final older = await rp.moveSenders({'HDFCBK': personal});
      expect(older, {'HDFCBK': offers});
      await rp.moveSenders(older);
      expect((await row(1)).category, offers);
      expect((await rp.tabsOf('HDFCBK')).chosen, offers);
      await rp.moveSenders(none);
      expect((await row(1)).category, money);
      expect((await row(1)).rule, 'suffix_t');
      expect((await rp.tabsOf('HDFCBK')).chosen, isNull);
      expect((await rp.sync()).resorted, 0);
    });

    test('a move while the first read is writing isn’t lost', () async {
      final rp = slow();
      final hold = gate = Completer();
      final at = reached = Completer();
      final reading = rp.sync();
      await at.future; // sorted, not written
      await rp.moveSenders({'HDFCBK': personal, 'MYNTRA': money});
      hold.complete();
      await reading;
      expect((await row(1)).category, personal);
      expect((await row(1)).otpCode, '553201');
      expect((await row(2)).category, money);
      expect((await rp.sync()).resorted, 0);
    });

    test(
      'an Undo while a sync sorts the moved ones isn’t written over',
      () async {
        final rp = slow();
        await rp.sync();
        final before = await rp.moveSenders({'HDFCBK': offers});
        // A newer classifier: the sync sorts everything again.
        await db
            .update(db.messages)
            .write(const MessagesCompanion(classifierVersion: Value(0)));
        final hold = gate = Completer();
        final at = reached = Completer();
        final syncing = rp.sync();
        await at.future;
        await rp.moveSenders(before);
        hold.complete();
        await syncing;
        expect((await row(1)).category, money);
        expect((await row(1)).rule, 'suffix_t');
      },
    );

    test('closed right after the choice was saved: the next sync does the '
        'rest', () async {
      phone.store[4] = sms(4, 'AD-MYNTRA-P', 'Your OTP is 771204');
      final rp = repo();
      await rp.sync();
      await db.setSenderTabs({'MYNTRA': money}); // and no more
      expect((await row(4)).category, money); // shows there already
      expect((await row(4)).otpCode, isNull);
      expect((await rp.sync()).resorted, 2);
      expect((await row(4)).otpCode, '771204');
    });

    test('a message that could not be sorted takes the chosen tab and is '
        'still tried again', () async {
      var failing = true;
      final rp = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => false,
        sort: (batch) async => failing
            ? [for (final (address, _, _) in batch) unsortedFallback(address)]
            : await sortHere(batch),
      );
      await rp.sync();
      await rp.moveSenders({'MYNTRA': offers});
      expect((await row(2)).category, offers);
      expect((await row(2)).rule, 'unsorted');
      failing = false;
      expect((await rp.sync()).resorted, 3);
      expect((await row(2)).rule, 'sender_rule');
      expect((await rp.sync()).resorted, 0);
    });

    test('where a sender’s messages are, the latest one’s tab first; drafts '
        'left out', () async {
      phone = FakePhone([
        sms(1, 'AX-HDFCBK-T', 'Rs 500 debited', date: 1000),
        sms(2, 'AX-HDFCBK-T', 'Rs 600 debited', date: 2000),
        sms(3, 'AX-HDFCBK-P', 'Flat 50% off', date: 3000),
        sms(4, 'AX-HDFCBK-T', 'draft', type: 3, date: 4000),
      ]);
      final rp = repo();
      await rp.sync();
      final t = await rp.tabsOf('HDFCBK');
      expect(t.chosen, isNull);
      expect(t.counts.entries.map((e) => (e.key, e.value)), [
        (offers, 1),
        (money, 2),
      ]);
    });

    test('a sender with % or _ in its name moves alone', () async {
      phone = FakePhone([sms(1, 'A_B', 'one'), sms(2, 'AXB', 'two')]);
      final rp = repo();
      await rp.sync();
      final key = (await row(1)).senderKey;
      await rp.moveSenders({key: offers});
      expect((await db.senderTabs()), {key: offers});
      expect((await row(1)).category, offers);
      expect((await row(2)).category, isNot(offers));
    });
  });

  group('edge cases', () {
    test('re-sorts and deletes in chunks (no giant IN lists)', () async {
      for (var i = 10; i < 30; i++) {
        phone.store[i] = sms(i, 'AX-S$i-T', 'm$i');
      }
      final rp = repo(batchSize: 3, sqlChunk: 4);
      await rp.sync();
      await db
          .update(db.messages)
          .write(const MessagesCompanion(classifierVersion: Value(0)));
      for (var i = 10; i < 25; i++) {
        phone.store.remove(i);
      }
      final r = await rp.sync();
      expect(r.deleted, 15);
      expect(r.resorted, 8);
      final left = await db.select(db.messages).get();
      expect(left, hasLength(8));
      expect(
        left.every((m) => m.classifierVersion == classifierVersion),
        isTrue,
      );
    });

    test(
      'a phone that suddenly reports nothing is an error, not a wipe',
      () async {
        final rp = repo();
        await rp.sync();
        phone.store.clear();
        await expectLater(rp.sync(), throwsA(isA<EmptyPhoneRead>()));
        expect(await db.select(db.messages).get(), hasLength(3));
      },
    );

    test(
      'a phone that stays empty past the grace period is believed',
      () async {
        final rp = repo();
        await rp.sync();
        phone.store.clear();
        await expectLater(rp.sync(), throwsA(isA<EmptyPhoneRead>()));
        clock = clock.add(const Duration(minutes: 1));
        await expectLater(rp.sync(), throwsA(isA<EmptyPhoneRead>()));
        clock = clock.add(SmsRepository.emptyGrace);
        final r = await rp.sync();
        expect(r.deleted, 3);
        expect(await db.select(db.messages).get(), isEmpty);
      },
    );

    test('a brief empty read then real data resets the grace clock', () async {
      final rp = repo();
      await rp.sync();
      final saved = Map.of(phone.store);
      phone.store.clear();
      await expectLater(rp.sync(), throwsA(isA<EmptyPhoneRead>()));
      phone.store.addAll(saved);
      await rp.sync();
      expect(await db.metaValue('empty_since'), isNull);
    });

    test('a message the classifier cannot sort is retried next sync', () async {
      var failing = true;
      Future<List<Sorted>> flaky(List<SortInput> batch) async {
        if (!failing) return sortHere(batch);
        return [
          for (final (address, body, isContact) in batch)
            body == 'boom'
                ? unsortedFallback(address)
                : (await sortHere([(address, body, isContact)])).single,
        ];
      }

      phone.store[9] = sms(9, 'AX-HDFCBK-T', 'boom');
      final rp = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => false,
        sort: flaky,
      );
      await rp.sync();
      final first = await row(9);
      expect(first.rule, 'unsorted');
      expect(first.senderKey, 'HDFCBK', reason: 'groups with its sender');
      failing = false;
      final r = await rp.sync();
      expect(r.resorted, 1);
      expect((await row(9)).rule, 'suffix_t');
    });

    test('first sync writes page by page and reports progress', () async {
      for (var i = 10; i < 17; i++) {
        phone.store[i] = sms(i, 'AX-S$i-T', 'm$i');
      }
      final rp = repo();
      final seen = <(int, int)?>[];
      rp.progress.addListener(() => seen.add(rp.progress.value));
      await rp.sync();
      expect(seen.first, (0, 10));
      expect(seen, contains((2, 10)));
      expect(seen, contains((10, 10)));
      expect(seen.last, isNull);
    });

    test(
      'a first sync killed part-way keeps its pages; the next finishes it',
      () async {
        for (var i = 10; i < 17; i++) {
          phone.store[i] = sms(i, 'AX-S$i-T', 'm$i');
        }
        phone.failAfterPages = 2;
        final rp = repo();
        await expectLater(rp.sync(), throwsStateError);
        expect(await db.select(db.messages).get(), hasLength(4));
        final r = await rp.sync();
        expect(r.added, 6);
        expect(phone.byIdCalls, hasLength(1));
        expect(await db.select(db.messages).get(), hasLength(10));
      },
    );

    test('a failed contacts read keeps existing contact names', () async {
      contactsAllowed = true;
      phone.contacts = {'9000012345': 'Asha'};
      final rp = repo();
      await rp.sync();
      expect((await row(3)).contactName, 'Asha');
      phone.contactsThrow = true;
      final r = await rp.sync();
      expect(r.resorted, 0);
      expect((await row(3)).contactName, 'Asha');
    });

    test('a change during a failed sync gets one more try', () async {
      phone.failReads = 1;
      final rp = repo();
      final first = rp.sync();
      final second = rp.sync();
      final r = await first;
      expect(r.added, 3);
      expect(await second, same(r));
    });

    test('version 1 databases gain the new index on upgrade', () async {
      // Two SiftDb instances on purpose here (old and upgraded file).
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('sift_db_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/sift.sqlite');
      final v2 = SiftDb(NativeDatabase(file));
      await v2.select(v2.messages).get(); // creates the file at v2
      await v2.close();
      final upgraded = SiftDb(
        NativeDatabase(
          file,
          setup: (raw) {
            // v1 had neither messages_category_read nor
            // messages_sender_date, but had messages_sender.
            raw.execute('DROP INDEX IF EXISTS messages_category_read');
            raw.execute('DROP INDEX IF EXISTS messages_sender_date');
            raw.execute(
              'CREATE INDEX messages_sender ON messages (sender_key)',
            );
            raw.userVersion = 1; // pretend to be a v1 install
          },
        ),
      );
      addTearDown(upgraded.close);
      final indexes = await upgraded
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND tbl_name = 'messages'",
          )
          .map((r) => r.read<String>('name'))
          .get();
      expect(
        indexes,
        containsAll([
          'messages_date',
          'messages_category_date',
          'messages_category_read',
          'messages_thread',
          'messages_sender_date',
        ]),
      );
      expect(indexes, isNot(contains('messages_sender')));
    });

    test(
      'version 2 databases swap the sender index and keep their rows',
      () async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final dir = await Directory.systemTemp.createTemp('sift_db_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/sift.sqlite');
        final old = SiftDb(NativeDatabase(file));
        await old
            .into(old.messages)
            .insert(
              MessagesCompanion.insert(
                id: const Value(7),
                threadId: 7,
                address: 'AX-HDFCBK-T',
                senderKey: 'HDFCBK',
                body: 'kept across the upgrade',
                date: 1,
                type: 1,
                read: true,
                isContact: false,
                category: 1,
                rule: 'suffix_t',
                confidence: 0.95,
                classifierVersion: 1,
              ),
            );
        await old.close();
        final upgraded = SiftDb(
          NativeDatabase(
            file,
            setup: (raw) {
              // v2 shape: the single-column sender index, no sender_date.
              raw.execute('DROP INDEX IF EXISTS messages_sender_date');
              raw.execute(
                'CREATE INDEX messages_sender ON messages (sender_key)',
              );
              raw.userVersion = 2;
            },
          ),
        );
        addTearDown(upgraded.close);
        final indexes = await upgraded
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND tbl_name = 'messages'",
            )
            .map((r) => r.read<String>('name'))
            .get();
        expect(indexes, contains('messages_sender_date'));
        expect(indexes, isNot(contains('messages_sender')));
        final rows = await upgraded.watchConversation('HDFCBK').first;
        expect(rows.single.body, 'kept across the upgrade');
        // The conversation query now reads the index in order: no temp sort.
        final plan = await upgraded
            .customSelect(
              'EXPLAIN QUERY PLAN SELECT * FROM messages '
              "WHERE sender_key = 'HDFCBK' AND type IN (1, 2) ORDER BY date, id",
            )
            .map((r) => r.read<String>('detail'))
            .get();
        expect(plan.join(' | '), contains('messages_sender_date'));
        expect(plan.join(' | '), isNot(contains('TEMP B-TREE')));
      },
    );

    test('an upgrade killed half-way runs again without failing', () async {
      // The indexes were created but the version not saved (Drift saves it
      // after onUpgrade): the next start repeats from < 2 and from < 3.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('sift_db_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/sift.sqlite');
      final first = SiftDb(NativeDatabase(file));
      await first.select(first.messages).get(); // every v3 index exists
      await first.close();
      final again = SiftDb(
        NativeDatabase(file, setup: (raw) => raw.userVersion = 1),
      );
      addTearDown(again.close);
      expect(await again.select(again.messages).get(), isEmpty);
    });
  });

  group('conversation list', () {
    int at(int minute) =>
        DateTime(2026, 11, 20, 10, minute).millisecondsSinceEpoch;

    Future<List<ConversationRow>> tab(int category, {int limit = 50}) =>
        db.watchConversations(category, limit: limit).first;

    test(
      'one row per sender across routes, showing its latest message',
      () async {
        phone = FakePhone([
          sms(1, 'AX-HDFCBK-T', 'Your OTP is 111111', date: at(1)),
          sms(2, 'VM-HDFCBK-S', 'Your OTP is 222222', date: at(5)),
          sms(3, 'AX-AXISBK-T', 'Your OTP is 333333', date: at(3)),
        ]);
        await repo().sync();
        final rows = await tab(SmsCategory.transactions.index);
        expect(rows.map((r) => r.convKey), ['HDFCBK', 'AXISBK']);
        expect(rows.first.address, 'VM-HDFCBK-S');
        expect(rows.first.snippet, contains('222222'));
        expect(rows.first.lastDate, at(5));
      },
    );

    test(
      'a sender in two tabs shows in each with that tab\'s latest',
      () async {
        phone = FakePhone([
          sms(1, 'AX-HDFCBK-T', 'Your OTP is 111111', date: at(1)),
          sms(
            2,
            'AX-HDFCBK-P',
            'Get a personal loan at 10.5%. Apply now',
            date: at(9),
          ),
        ]);
        await repo().sync();
        final promo = (await row(2)).category;
        expect(promo, isNot(SmsCategory.transactions.index), reason: 'fixture');
        final txn = await tab(SmsCategory.transactions.index);
        final other = await tab(promo);
        expect(txn.single.snippet, contains('111111'));
        expect(other.single.snippet, contains('personal loan'));
        expect(txn.single.convKey, other.single.convKey);
      },
    );

    test('a row carries a snippet, never the full body', () async {
      final body = 'x' * 1000;
      phone = FakePhone([sms(1, '+919000012345', body)]);
      await repo().sync();
      final r = (await tab(SmsCategory.personal.index)).single;
      expect(r.snippet.length, SiftDb.snippetLength);
    });

    test(
      'equal dates keep a stable order, so pages never skip or repeat',
      () async {
        phone = FakePhone([
          for (var i = 1; i <= 7; i++)
            sms(i, '+9190000123${40 + i}', 'hi', date: at(1)),
        ]);
        await repo().sync();
        final all = (await tab(0)).map((r) => r.convKey).toList();
        expect(all, hasLength(7));
        expect(all, [...all]..sort());
        final firstPage = (await tab(0, limit: 3)).map((r) => r.convKey);
        expect(firstPage, all.take(3));
      },
    );

    test('drafts and other boxes are not listed', () async {
      phone = FakePhone([sms(1, '+919000012345', 'draft', type: 3)]);
      await repo().sync();
      expect(await tab(0), isEmpty);
    });

    test(
      'senders with no usable address get one row per phone thread',
      () async {
        final a = sms(1, '', 'one');
        final b = SmsMessage(
          id: 2,
          threadId: 9,
          address: '',
          body: 'two',
          date: a.date + 1,
          type: 1,
          read: false,
        );
        phone = FakePhone([a, b]);
        await repo().sync();
        final category = (await row(1)).category;
        final rows = await tab(category);
        expect(
          rows.map((r) => r.convKey),
          ['$unknownKey#9', '$unknownKey#1'], // newest first
        );
        expect(rows.every((r) => r.title == 'Unknown sender'), isTrue);
        expect(conversationKey(unknownKey, 9), '$unknownKey#9');
      },
    );

    test('unread counts received, unread, not-yet-seen messages', () async {
      phone = FakePhone([
        sms(1, '+919000012345', 'a', date: at(1), read: false),
        sms(2, '+919000012345', 'b', date: at(2), read: false),
        sms(3, '+919000012345', 'c', date: at(3)), // read on the phone
        sms(4, '+919000012345', 'mine', date: at(4), type: 2, read: false),
      ]);
      final rp = repo();
      await rp.sync();
      expect((await tab(0)).single.unread, 2);
      final counts = await db.watchUnreadCounts(todayMs: at(2)).first;
      expect(counts.all, {0: 2});
      expect(counts.today, {0: 1}); // from the given moment on
      expect(
        (await db.watchUnreadCounts(todayMs: 0, except: {'9000012345'}).first)
            .all,
        isEmpty,
      );

      await rp.markSeen('9000012345', at(2));
      expect((await tab(0)).single.unread, 0);
      expect((await db.watchUnreadCounts(todayMs: 0).first).all, isEmpty);

      // A newer message is unread again; the mark never moves back.
      phone.store[5] = sms(5, '+919000012345', 'd', date: at(5), read: false);
      await rp.sync();
      await rp.markSeen('9000012345', at(1));
      expect((await tab(0)).single.unread, 1);
    });

    test('marking seen wakes the list stream', () async {
      phone = FakePhone([sms(1, '+919000012345', 'a', read: false)]);
      final rp = repo();
      await rp.sync();
      final seen = db
          .watchConversations(0, limit: 50)
          .map((r) => r.single.unread);
      final next = expectLater(seen, emitsInOrder([1, 0]));
      await rp.markSeen('9000012345', DateTime(2027).millisecondsSinceEpoch);
      await next;
    });

    test('marking seen again with no newer message writes nothing', () async {
      phone = FakePhone([sms(1, '+919000012345', 'a', read: false)]);
      final rp = repo();
      await rp.sync();
      final until = DateTime(2027).millisecondsSinceEpoch;
      await rp.markSeen('9000012345', until);
      var emissions = 0;
      final sub = db
          .watchConversations(0, limit: 50)
          .listen((_) => emissions++);
      await pumpEventQueue();
      final before = emissions;
      await rp.markSeen('9000012345', until);
      await rp.markSeen('9000012345', until - 1);
      await pumpEventQueue();
      await sub.cancel();
      expect(emissions, before, reason: 'no write, so no re-query');
      final mark = await db.select(db.seen).getSingle();
      expect(mark.untilMs, until);
    });

    test('the last tab round-trips; null on first run', () async {
      final rp = repo();
      expect(await rp.lastTab(), isNull);
      await rp.saveLastTab('promotions');
      expect(await rp.lastTab(), 'promotions');
    });

    test(
      'version 3 databases gain the seen table and keep their rows',
      () async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final dir = await Directory.systemTemp.createTemp('sift_db_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/sift.sqlite');
        final old = SiftDb(NativeDatabase(file));
        phone = FakePhone([sms(1, '+919000012345', 'kept', read: false)]);
        await SmsRepository(
          old,
          phone,
          contactsAllowed: () async => false,
          sort: sortHere,
        ).sync();
        await old.close();
        final upgraded = SiftDb(
          NativeDatabase(
            file,
            setup: (raw) {
              raw.execute('DROP TABLE seen'); // v3 had none
              raw.userVersion = 3;
            },
          ),
        );
        addTearDown(upgraded.close);
        expect(
          (await upgraded.watchConversations(0, limit: 50).first).single.unread,
          1,
        );
        await upgraded.markSeen(
          '9000012345',
          DateTime(2027).millisecondsSinceEpoch,
        );
        expect(
          (await upgraded.watchConversations(0, limit: 50).first).single.unread,
          0,
        );
      },
    );
  });

  group('stars', () {
    int at(int minute) =>
        DateTime(2026, 11, 20, 10, minute).millisecondsSinceEpoch;

    Future<Message> msg(int id) => row(id);

    test('a star survives syncs and lists newest message first', () async {
      phone = FakePhone([
        sms(1, 'AX-HDFCBK-T', 'old one', date: at(1)),
        sms(2, '+919000012345', 'new one ${'x' * 500}', date: at(9)),
      ]);
      final rp = repo();
      await rp.sync();
      await rp.setStar(await msg(1), true);
      await rp.setStar(await msg(2), true);
      phone.store[3] = sms(3, 'AX-HDFCBK-T', 'unrelated', date: at(5));
      await rp.sync();
      final rows = await db.watchStarred(limit: 50).first;
      expect(rows.map((r) => r.id), [2, 1]);
      expect(rows.first.snippet.length, SiftDb.messageSnippetLength);
      expect(await db.watchStarred(limit: 1).first, hasLength(1));
    });

    test(
      'a reused id does not inherit the star; the orphan is dropped',
      () async {
        phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'starred one', date: at(1))]);
        final rp = repo();
        await rp.sync();
        await rp.setStar(await msg(1), true);
        // The phone deletes it and reuses _id 1 for a different message.
        phone.store[1] = sms(1, 'AX-AXISBK-T', 'different', date: at(7));
        await rp.sync();
        expect(await db.watchStarred(limit: 50).first, isEmpty);
        expect(await db.watchStarredIds('AXISBK').first, isEmpty);
        expect(await db.select(db.stars).get(), isEmpty);
      },
    );

    test('a sync that fails part-way keeps every star', () async {
      phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'a', date: at(1))]);
      final rp = repo();
      await rp.sync();
      await rp.setStar(await msg(1), true);
      phone.store[2] = sms(2, 'AX-HDFCBK-T', 'b', date: at(2));
      phone.failReads = 1;
      await expectLater(rp.sync(), throwsStateError);
      expect(await db.select(db.stars).get(), hasLength(1));
    });

    test('a deleted message takes its star with it', () async {
      phone = FakePhone([
        sms(1, 'AX-HDFCBK-T', 'a', date: at(1)),
        sms(2, 'AX-HDFCBK-T', 'b', date: at(2)),
      ]);
      final rp = repo();
      await rp.sync();
      await rp.setStar(await msg(1), true);
      await rp.setStar(await msg(2), true);
      phone.store.remove(1);
      await rp.sync();
      final left = await db.select(db.stars).get();
      expect(left.map((s) => s.messageId), [2]);
    });

    test(
      'starred ids are per conversation; unknown senders per thread',
      () async {
        final a = sms(1, '', 'nobody one');
        final b = SmsMessage(
          id: 2,
          threadId: 9,
          address: '',
          body: 'nobody two',
          date: a.date + 1,
          type: 1,
          read: true,
        );
        phone = FakePhone([a, b, sms(3, 'AX-HDFCBK-T', 'bank')]);
        final rp = repo();
        await rp.sync();
        for (final id in [1, 2, 3]) {
          await rp.setStar(await msg(id), true);
        }
        expect(await db.watchStarredIds('HDFCBK').first, {3});
        expect(await db.watchStarredIds(unknownKey, threadId: 9).first, {2});
        expect(await db.watchStarredIds(unknownKey, threadId: 1).first, {1});
        await rp.setStar(await msg(3), false);
        expect(await db.watchStarredIds('HDFCBK').first, isEmpty);
      },
    );

    test(
      'version 4 databases gain the stars table and keep their rows',
      () async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final dir = await Directory.systemTemp.createTemp('sift_db_');
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/sift.sqlite');
        final old = SiftDb(NativeDatabase(file));
        phone = FakePhone([sms(1, '+919000012345', 'kept')]);
        await SmsRepository(
          old,
          phone,
          contactsAllowed: () async => false,
          sort: sortHere,
        ).sync();
        await old.close();
        final upgraded = SiftDb(
          NativeDatabase(
            file,
            setup: (raw) {
              raw.execute('DROP TABLE stars'); // v4 had none
              raw.userVersion = 4;
            },
          ),
        );
        addTearDown(upgraded.close);
        final m = (await upgraded.select(upgraded.messages).get()).single;
        expect(m.body, 'kept');
        await upgraded.setStar(m, true, now: 1);
        expect((await upgraded.watchStarred(limit: 50).first).single.id, 1);
      },
    );
  });

  test(
    'a conversation also shows messages sending, failed or queued, never drafts',
    () async {
      phone = FakePhone([
        sms(1, '+919000012345', 'hi'),
        sms(2, '+919000012345', 'sending', type: 4),
        sms(3, '+919000012345', 'failed', type: 5),
        sms(4, '+919000012345', 'queued', type: 6),
        sms(5, '+919000012345', 'draft', type: 3),
      ]);
      await repo().sync();
      final rows = await db.watchConversation('9000012345').first;
      expect([for (final m in rows) m.id], [1, 2, 3, 4]);
    },
  );

  test('a chat whose only message failed is still listed, found by search '
      'and shown in All, so it can be retried', () async {
    phone = FakePhone([
      sms(1, '+919000012345', 'never sent', type: 5),
      sms(2, '+919811100022', 'a draft', type: 3),
    ]);
    await repo().sync();
    final listed = [
      for (final c in SmsCategory.values)
        ...await db.watchConversations(c.index, limit: 50).first,
    ];
    expect([for (final r in listed) r.senderKey], ['9000012345']);
    expect(listed.single.lastType, 5);
    expect(outgoingPrefix(listed.single.lastType), 'Not sent: ');
    expect(
      [
        for (final t in [1, 2, 4, 6]) outgoingPrefix(t),
      ],
      ['', 'You: ', 'Sending: ', 'Sending: '],
    );
    final all = await db.watchAll(limit: 50).first;
    expect([for (final m in all) m.id], [1]); // never the draft
    final hits = await db.watchSearch('never', limit: 50).first;
    expect([for (final h in hits) h.message.id], [1]);
  });
  // ---- Delete, mark read, old OTPs --------------------------------

  SmsRepository repoWith(FakeSmsApp app) => SmsRepository(
    db,
    phone,
    contactsAllowed: () async => contactsAllowed,
    sort: sortHere,
    now: () => clock,
    app: app..phone = phone,
  );

  test(
    'delete removes a message from the phone and from Sift SMS, only when id '
    'and date both match; not the SMS app: nothing',
    () async {
      final app = FakeSmsApp();
      final rp = repoWith(app);
      await rp.sync();
      final three = await row(3);
      expect(await rp.deleteMessages([(id: 3, date: three.date)]), 1);
      expect(phone.store.containsKey(3), isFalse);
      expect(
        await (db.select(db.messages)..where((m) => m.id.equals(3))).get(),
        isEmpty,
      );

      // A reused id with another date is a different message: left alone.
      expect(await rp.deleteMessages([(id: 1, date: 0)]), 0);
      expect((await row(1)).id, 1);

      app.isDefaultApp = false;
      final one = await row(1);
      expect(await rp.deleteMessages([(id: 1, date: one.date)]), 0);
      expect(phone.store.containsKey(1), isTrue);
      expect((await row(1)).id, 1);
    },
  );

  test('Delete chat takes every listed message of the chat but the starred '
      'ones', () async {
    phone = FakePhone([
      sms(3, '+919000012345', 'hi'),
      sms(4, '+919000012345', 'keep this'),
      sms(5, '+919000012345', 'sent', type: 2),
      sms(6, '+919000012345', 'draft', type: 3),
      sms(7, '+919811100022', 'someone else'),
    ]);
    final rp = repoWith(FakeSmsApp());
    await rp.sync();
    await rp.setStar(await row(4), true);
    final keys = await rp.conversationToDelete('9000012345');
    expect({for (final k in keys) k.id}, {3, 5});
  });

  test('old OTPs: received, code found, older than 15 days (the default), '
      'never starred or sent', () async {
    clock = DateTime(2026, 11, 21, 12);
    final old = DateTime(2026, 11, 6, 11).millisecondsSinceEpoch; // 15 d 1 h
    final fresh = DateTime(2026, 11, 6, 13).millisecondsSinceEpoch; // 14 d 23 h
    phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201', date: old),
      sms(2, 'AX-HDFCBK-T', 'Your OTP is 112233', date: fresh),
      sms(3, 'AX-ICICIB-T', 'Your OTP is 445566', date: old),
      sms(4, 'AX-HDFCBK-T', 'Your OTP is 778899', type: 2, date: old),
      sms(5, 'AX-HDFCBK-T', 'Balance is Rs 500', date: old),
      // A bank alert: the warning + a balance give it a guessed code (a
      // Copy chip) but it states none — never cleared.
      sms(
        6,
        'AX-HDFCBK-T',
        'INR 2,000.00 debited from A/c XX1234 on 20-11-26. Avl Bal 45000. '
            'Never share OTP with anyone. -Bank',
        date: old,
      ),
    ]);
    final rp = repoWith(FakeSmsApp());
    await rp.sync();
    await rp.setStar(await row(3), true);
    expect((await row(6)).otpCode, isNotNull, reason: 'the trap is real');
    expect([for (final m in await rp.oldOtps()) m.id], [1]);
  });

  test('the number of days: 15 until set, 1–365 only, a bad stored value '
      'reads as 15; the list follows it', () async {
    clock = DateTime(2026, 11, 21, 12);
    final dayAndHour = DateTime(2026, 11, 20, 11).millisecondsSinceEpoch;
    phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201', date: dayAndHour),
    ]);
    final rp = repoWith(FakeSmsApp());
    await rp.sync();
    expect(await rp.otpMaxAgeDays(), 15);
    expect(await rp.oldOtps(), isEmpty);

    await rp.setOtpMaxAgeDays(1);
    expect(await rp.otpMaxAgeDays(), 1);
    expect([for (final m in await rp.oldOtps()) m.id], [1]);

    expect(() => rp.setOtpMaxAgeDays(0), throwsArgumentError);
    expect(() => rp.setOtpMaxAgeDays(366), throwsArgumentError);
    expect(
      await rp.otpMaxAgeDays(),
      1,
      reason: 'refused values change nothing',
    );

    // Fewer days with the daily clear on: off again, and the list must be
    // looked at again before it can go back on.
    await rp.setOtpMaxAgeDays(30);
    await rp.markOtpsReviewed();
    await rp.setOtpClearDaily(true);
    await rp.setOtpMaxAgeDays(60);
    expect(await rp.otpClearDaily(), isTrue, reason: 'more days: unchanged');
    await rp.setOtpMaxAgeDays(10);
    expect(await rp.otpClearDaily(), isFalse);
    expect(await rp.otpsReviewed(), isFalse);

    await rp.db.setMeta(SmsRepository.otpDaysKey, 'many');
    expect(await rp.otpMaxAgeDays(), 15);
    await rp.db.setMeta(SmsRepository.otpDaysKey, '9999');
    expect(await rp.otpMaxAgeDays(), 15);
  });

  test(
    'the daily OTP clear is off at first; on, it runs at most hourly',
    () async {
      clock = DateTime(2026, 11, 21, 12);
      final old = DateTime(2026, 11, 5, 11).millisecondsSinceEpoch; // 16 days
      phone = FakePhone([
        sms(1, 'AX-HDFCBK-T', 'Your OTP is 553201', date: old),
      ]);
      final app = FakeSmsApp();
      final rp = repoWith(app);
      await rp.sync();
      expect(await rp.otpClearDaily(), isFalse);
      expect(await rp.clearOldOtpsIfDue(), 0);
      expect(app.deleted, isEmpty);

      await rp.setOtpClearDaily(true);
      expect(await rp.clearOldOtpsIfDue(), 1);
      expect(phone.store, isEmpty);

      phone.store[2] = sms(2, 'AX-HDFCBK-T', 'Your OTP is 112233', date: old);
      await rp.sync();
      clock = clock.add(const Duration(minutes: 30));
      expect(await rp.clearOldOtpsIfDue(), 0, reason: 'ran 30 min ago');
      clock = clock.add(const Duration(minutes: 31));
      expect(await rp.clearOldOtpsIfDue(), 1);
    },
  );

  test(
    'mark read: one chat, then a whole tab — seen in Sift SMS and read on the '
    'phone; other chats and tabs untouched',
    () async {
      phone = FakePhone([
        sms(1, 'AX-HDFCBK-T', 'Balance is Rs 500', read: false),
        sms(2, 'AX-HDFCBK-T', 'Balance is Rs 400', read: false),
        sms(3, 'AX-ICICIB-T', 'Card used for Rs 99', read: false),
        sms(4, '+919000012345', 'Reached home', read: false),
      ]);
      final app = FakeSmsApp();
      final rp = repoWith(app);
      await rp.sync();
      Future<Map<String, int>> unread(SmsCategory c) async => {
        for (final r in await db.watchConversations(c.index, limit: 50).first)
          r.senderKey: r.unread,
      };

      final bank = await db
          .watchConversations(SmsCategory.transactions.index, limit: 50)
          .first;
      await rp.markChatsRead(bank.where((r) => r.senderKey == 'HDFCBK'));
      expect(app.readIds..sort(), [1, 2]);
      expect(await unread(SmsCategory.transactions), {
        'HDFCBK': 0,
        'ICICIB': 1,
      });

      await rp.markAllRead(SmsCategory.transactions.index);
      expect(app.readIds, contains(3));
      expect(await unread(SmsCategory.transactions), {
        'HDFCBK': 0,
        'ICICIB': 0,
      });
      expect(await unread(SmsCategory.personal), {'9000012345': 1});
    },
  );

  test('deleting a chat with no address takes only its nameless messages, '
      'never a known sender’s in the same thread', () async {
    SmsMessage at(int id, String address) => SmsMessage(
      id: id,
      threadId: 0,
      address: address,
      body: 'message $id',
      date: DateTime(2026, 11, 20, 10, id).millisecondsSinceEpoch,
      type: 1,
      read: false,
    );
    phone = FakePhone([at(1, ''), at(2, 'AX-HDFCBK-T'), at(3, '')]);
    final app = FakeSmsApp();
    final rp = repoWith(app);
    await rp.sync();
    final rows = await db
        .watchConversations(SmsCategory.transactions.index, limit: 50)
        .first;
    final nameless = rows.where((r) => r.ownThread == 0);
    final found = await rp.chatsToDelete(
      nameless,
      category: SmsCategory.transactions.index,
    );
    expect({for (final k in found.keys) k.id}, {1, 3});
    await rp.markChatsRead(nameless);
    expect(app.readIds.toSet(), {1, 3});
    final chat = await rp
        .watchConversation(rows.last.senderKey, threadId: rows.last.ownThread)
        .first;
    expect(chat, isNotEmpty);
  });
}
