import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/info/sync_info_screen.dart';
import 'package:sift_sms/shell/format.dart';

import 'support/fakes.dart';

/// What the Storage screen reads. Synthetic messages only.
void main() {
  late SiftDb db;
  late FakePhone phone;
  var clock = DateTime(2026, 11, 21, 18);

  SmsRepository repo() => SmsRepository(
    db,
    phone,
    contactsAllowed: () async => false,
    sort: sortHere,
    now: () => clock,
  );

  setUp(() {
    db = SiftDb(NativeDatabase.memory());
    phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Rs 500 debited'),
      sms(2, 'AD-MYNTRA-P', 'Flat 50% off'),
      sms(3, '+919811100022', 'Reached home'),
      sms(4, '+919811100022', 'On my way', type: 2),
      sms(5, 'AX-HDFCBK-T', 'Draft', type: 3),
    ], pageSize: 2);
  });

  tearDown(() => db.close());

  test('the first read is recorded once; later syncs keep it', () async {
    await repo().sync();
    final info = await repo().syncInfo();
    expect(info.firstSync?.count, 5); // every row read, drafts too
    expect(info.firstSync!.ms, greaterThanOrEqualTo(0));
    expect(info.lastSyncAt, clock.millisecondsSinceEpoch);
    expect(info.lastSyncTookMs, isNotNull);

    phone.store[6] = sms(6, '+919811100022', 'Later one');
    clock = clock.add(const Duration(minutes: 5));
    await repo().sync();
    final later = await repo().syncInfo();
    expect(later.firstSync, info.firstSync);
    expect(later.lastSyncAt, clock.millisecondsSinceEpoch);
    expect(later.lastSyncTookMs, isNotNull);
    // The duration is the latest sync's own, written every time.
    await db.setMeta(SmsRepository.lastSyncTookKey, '-1');
    await repo().sync();
    expect((await repo().syncInfo()).lastSyncTookMs, greaterThanOrEqualTo(0));
  });

  test(
    'the first read stays recorded after an emptied phone refills',
    () async {
      await repo().sync();
      final info = await repo().syncInfo();
      final saved = phone.store.values.toList();
      phone.store.clear(); // every SMS deleted on the phone
      await expectLater(repo().sync(), throwsA(isA<EmptyPhoneRead>()));
      clock = clock.add(SmsRepository.emptyGrace * 2);
      await repo().sync(); // believed: Sift SMS's copy is cleared too
      expect((await repo().syncInfo()).total, 0);
      for (final m in saved.take(2)) {
        phone.store[m.id] = m;
      }
      await repo().sync(); // a read into an empty copy — not a first read
      expect((await repo().syncInfo()).firstSync, info.firstSync);
    },
  );

  test('a first read killed part-way is not measured', () async {
    phone = FakePhone(phone.store.values, pageSize: 2, failAfterPages: 1);
    await expectLater(repo().sync(), throwsA(isA<StateError>()));
    expect((await repo().syncInfo()).firstSync, isNull);
    expect((await repo().syncInfo()).lastSyncAt, isNull);
    await repo().sync(); // finishes the read the ordinary way
    final info = await repo().syncInfo();
    expect(info.firstSync, isNull);
    expect(info.total, 4);
    expect(info.lastSyncAt, isNotNull);
  });

  test('a failed sync leaves the last good one', () async {
    await repo().sync();
    final before = await repo().syncInfo();
    phone.failReads = 1;
    clock = clock.add(const Duration(minutes: 5));
    await expectLater(repo().sync(), throwsA(isA<StateError>()));
    final after = await repo().syncInfo();
    expect(after.lastSyncAt, before.lastSyncAt);
    expect(after.lastSyncTookMs, before.lastSyncTookMs);
  });

  test('counts by tab leave drafts out; the size is read', () async {
    await repo().sync();
    final info = await repo().syncInfo();
    final hdfc = await (db.select(
      db.messages,
    )..where((m) => m.id.equals(1))).getSingle();
    expect(info.byCategory, {0: 2, 2: 1, hdfc.category: 1});
    expect(info.total, 4);
    expect(info.sizeBytes, greaterThan(0));
    expect(info.indexBuild, isNull); // fresh install: no rebuild
  });

  test('the v6 upgrade records how long the index build took', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = await Directory.systemTemp.createTemp('sift_db_');
    addTearDown(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
      await db.close();
      await dir.delete(recursive: true);
    });
    final file = File('${dir.path}/sift.sqlite');
    final old = SiftDb(NativeDatabase(file));
    await SmsRepository(
      old,
      phone,
      contactsAllowed: () async => false,
      sort: sortHere,
    ).sync();
    for (final sql in [
      'DROP TRIGGER messages_fts_insert',
      'DROP TRIGGER messages_fts_delete',
      'DROP TRIGGER messages_fts_update',
      'DROP TABLE messages_fts',
      'PRAGMA user_version = 5',
    ]) {
      await old.customStatement(sql);
    }
    await old.close();
    await db.close();
    db = SiftDb(NativeDatabase(file));
    final info = await repo().syncInfo();
    expect(info.indexBuild?.count, 5);
    expect(info.indexBuild!.ms, greaterThanOrEqualTo(0));
  });

  test('stored values that are not "count,ms" read as not measured', () {
    expect(parseCountMs('12345,42300'), (count: 12345, ms: 42300));
    for (final bad in [null, '', '12', 'a,b', '1,2,3']) {
      expect(parseCountMs(bad), isNull, reason: '$bad');
    }
  });

  test('numbers and sizes in plain words', () {
    expect(formatCount(0), '0');
    expect(formatCount(999), '999');
    expect(formatCount(12345), '12,345');
    expect(formatCount(1234567), '1,234,567');
    expect(formatBytes(4096), '4 kB');
    expect(formatBytes(5242880), '5.0 MB');
  });
}
