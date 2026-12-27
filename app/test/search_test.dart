import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sift_sms/features/sms/ui/search/search_tile.dart';

import 'support/fakes.dart';

/// The search index, the search query, the All tab. Synthetic
/// messages only.
void main() {
  late SiftDb db;
  late FakePhone phone;

  SmsRepository repo() => SmsRepository(
    db,
    phone,
    contactsAllowed: () async => phone.contacts.isNotEmpty,
    sort: sortHere,
  );

  Future<List<int>> ids(
    String query, {
    int? category,
    bool starredOnly = false,
    int limit = 50,
  }) async => [
    for (final r
        in await db
            .watchSearch(
              query,
              category: category,
              starredOnly: starredOnly,
              limit: limit,
            )
            .first)
      r.message.id,
  ];

  setUp(() {
    db = SiftDb(NativeDatabase.memory());
    phone = FakePhone([
      sms(1, 'AX-HDFCBK-T', 'Rs 500 debited from A/c XX1234 on 20-Nov'),
      sms(2, 'AD-MYNTRA-P', 'Flat 50% off on shoes. Shop now'),
      sms(3, '+919811100022', 'Reached home, call me'),
      sms(4, 'VM-SBIUPI-S', 'आपके खाते से Rs 200 कट गए'),
      sms(5, '+919811100022', 'Sent from me', type: 2),
      sms(6, 'AX-HDFCBK-T', 'Draft never shown', type: 3),
    ]);
  });

  tearDown(() => db.close());

  group('search query', () {
    setUp(() => repo().sync());

    test('part of a word, any case, sender and Devanagari text', () async {
      expect(await ids('1234'), [1]); // inside "XX1234"
      expect(await ids('hdfc'), [1]); // sender, any case, draft left out
      expect(await ids('खाते'), [4]);
      expect(await ids('debit'), [1]);
      expect(await ids('nothing-like-this'), isEmpty);
    });

    test('sent messages are found, drafts are not', () async {
      expect(await ids('from'), [5, 1]); // newest first at equal matches
      expect(await ids('never'), isEmpty);
    });

    test('contact name is searched', () async {
      phone.contacts = {'9811100022': 'Ravi Kumar'};
      await repo().sync(); // contact found → rows re-sorted, index follows
      expect(await ids('ravi'), [5, 3]);
      phone.contacts = {'9811100022': 'Asha'};
      await repo().sync();
      expect(await ids('ravi'), isEmpty);
      expect(await ids('asha'), [5, 3]);
    });

    test('any word matches; more words matched rank first', () async {
      // "home" only in 3, "Rs" in 1 and 4, "500" only in 1.
      final rows = await db.watchSearch('rs 500 home', limit: 50).first;
      expect([for (final r in rows) r.message.id], [1, 4, 3]);
      expect([for (final r in rows) r.matched], [2, 1, 1]);
    });

    test('one or two characters use the plain scan', () async {
      expect(await ids('%'), [2]); // "50%" — % is literal, not a wildcard
      expect(await ids('_'), isEmpty);
      expect(await ids('Rs'), [4, 1]);
      expect(await ids('rs xx1234'), [1, 4]); // a short and a long word
    });

    test('query syntax typed by the user never throws', () async {
      for (final q in [
        '"',
        '""',
        '"debited',
        '*',
        'deb*',
        '-',
        '-shoes',
        'OR',
        'AND NOT',
        'NEAR(a b)',
        'body:x',
        '^shoes',
        r'\',
        "it's",
        '(',
        '  ',
      ]) {
        await expectLater(ids(q), completes, reason: q);
      }
      expect(await ids('shop OR'), [2]); // "OR" is a word, not an operator
      expect(await ids('   '), isEmpty);
    });

    test('a tab narrows the results', () async {
      // "on" is in 1 (Transactions) and 2 (Promotions).
      expect(await ids('on'), [2, 1]);
      expect(await ids('on', category: 2), [2]);
      expect(await ids('on', category: 1), [1]);
      expect(await ids('on', category: 0), isEmpty);
    });

    test('Starred narrows to starred messages', () async {
      final m = await (db.select(
        db.messages,
      )..where((m) => m.id.equals(4))).getSingle();
      await db.setStar(m, true, now: 1);
      expect(await ids('rs', starredOnly: true), [4]);
      final rows = await db.watchSearch('rs', limit: 50).first;
      expect(
        {for (final r in rows) r.message.id: r.message.starred},
        {4: true, 1: false},
      );
    });

    test('pages by the limit', () async {
      expect(await ids('rs', limit: 1), [4]);
    });
  });

  group('index stays in step', () {
    test('insert, re-sort, delete and a reused id', () async {
      await repo().sync();
      expect(await ids('shoes'), [2]);
      phone.store.remove(2); // deleted on the phone
      await repo().sync();
      expect(await ids('shoes'), isEmpty);
      // id 1 reused for a different message
      phone.store[1] = sms(
        1,
        'AX-ICICIB-T',
        'Card ending 9876 used',
        date: DateTime(2026, 11, 21).millisecondsSinceEpoch,
      );
      await repo().sync();
      expect(await ids('1234'), isEmpty);
      expect(await ids('9876'), [1]);
      expect(await ids('icici'), [1]);
      // A read-flag change leaves the index (and the hit) as it is.
      phone.store[3] = sms(
        3,
        '+919811100022',
        'Reached home, call me',
        read: false,
      );
      await repo().sync();
      expect(await ids('home'), [3]);
      // FTS5's own check that the index matches the messages table.
      await expectLater(
        db.customStatement(
          'INSERT INTO messages_fts(messages_fts, rank) '
          "VALUES ('integrity-check', 1)",
        ),
        completes,
      );
    });
  });

  group('All tab', () {
    test('every inbox and sent message, newest first, one row each', () async {
      await repo().sync();
      final rows = await db.watchAll(limit: 50).first;
      expect([for (final r in rows) r.id], [5, 4, 3, 2, 1]);
      expect(rows.first.type, 2);
      expect(rows.every((r) => !r.starred), isTrue);
      expect([for (final r in await db.watchAll(limit: 2).first) r.id], [5, 4]);
    });

    test('shows which messages are starred', () async {
      await repo().sync();
      final m = await (db.select(
        db.messages,
      )..where((m) => m.id.equals(3))).getSingle();
      await db.setStar(m, true, now: 1);
      final rows = await db.watchAll(limit: 50).first;
      expect(
        {
          for (final r in rows)
            if (r.starred) r.id,
        },
        {3},
      );
    });
  });

  group('upgrade to v6', () {
    late Directory dir;
    late File file;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      dir = await Directory.systemTemp.createTemp('sift_db_');
      file = File('${dir.path}/sift.sqlite');
    });

    tearDown(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
      await db.close(); // the file is locked while open
      await dir.delete(recursive: true);
    });

    /// A file holding [rows], reshaped by [older] to an older schema and
    /// marked [version]; `db` then opens it, which runs the upgrade.
    Future<void> openOld(
      List<SmsMessage> rows,
      int version,
      List<String> older,
    ) async {
      final old = SiftDb(NativeDatabase(file));
      phone = FakePhone(rows);
      await SmsRepository(
        old,
        phone,
        contactsAllowed: () async => false,
        sort: sortHere,
      ).sync();
      for (final sql in older) {
        await old.customStatement(sql);
      }
      await old.customStatement('PRAGMA user_version = $version');
      await old.close();
      await db.close();
      db = SiftDb(NativeDatabase(file));
    }

    const noSearch = [
      'DROP TRIGGER messages_fts_insert',
      'DROP TRIGGER messages_fts_delete',
      'DROP TRIGGER messages_fts_update',
      'DROP TABLE messages_fts',
    ];

    test('a v5 file builds the index from the rows it has', () async {
      await openOld(
        [sms(1, 'AX-HDFCBK-T', 'Rs 500 debited XX1234')],
        5,
        noSearch,
      );
      expect(await ids('1234'), [1]);
    });

    test('a true v2 file comes up to v6 with its rows searchable', () async {
      // v2 shape: no seen, no stars, no search index, the old sender index.
      await openOld(
        [
          sms(1, 'AX-HDFCBK-T', 'Rs 500 debited XX1234'),
          sms(2, '+919811100022', 'Reached home'),
        ],
        2,
        [
          ...noSearch,
          'DROP TABLE seen',
          'DROP TABLE stars',
          'DROP INDEX messages_sender_date',
          'CREATE INDEX messages_sender ON messages (sender_key)',
        ],
      );
      expect(await ids('xx1234'), [1]);
      expect(await ids('home'), [2]);
      final m = (await db.select(db.messages).get()).first;
      await db.setStar(m, true, now: 1);
      await db.markSeen('HDFCBK', 1);
      expect((await db.watchStarred(limit: 50).first).single.id, m.id);
      // Later writes keep the rebuilt index in step.
      phone.store[3] = sms(3, 'AD-MYNTRA-P', 'Flat 50% off on shoes');
      await repo().sync();
      expect(await ids('shoes'), [3]);
    });

    test('the v6 step run twice is harmless', () async {
      // Killed after the index was built, before the version was saved.
      await openOld([sms(1, 'AX-HDFCBK-T', 'Rs 500 debited XX1234')], 5, []);
      expect(await ids('1234'), [1]);
      final triggers = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'")
          .map((r) => r.read<String>('name'))
          .get();
      expect(triggers.length, 3);
    });

    test('a fresh install has the index and the triggers', () async {
      await db.close();
      db = SiftDb(NativeDatabase(file));
      phone = FakePhone([sms(1, 'AX-HDFCBK-T', 'Rs 500 debited XX1234')]);
      await repo().sync();
      expect(await ids('debited'), [1]);
      final triggers = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'trigger'")
          .map((r) => r.read<String>('name'))
          .get();
      expect(
        triggers,
        unorderedEquals([
          'messages_fts_insert',
          'messages_fts_delete',
          'messages_fts_update',
        ]),
      );
    });
  });

  group('words and highlighting', () {
    test('words split on spaces, repeats dropped, capped', () {
      expect(searchWords('  Rs  rs RS 500\thome\n'), ['Rs', '500', 'home']);
      expect(searchWords('a b c d e f g h i j').length, SiftDb.maxSearchWords);
      expect(searchWords('   '), isEmpty);
      // A long paste is cut, never split inside an emoji.
      final long = searchWords('${'🎉' * 100} x').first;
      expect(long.runes.length, SiftDb.maxWordLength);
      expect(long, '🎉' * SiftDb.maxWordLength);
    });

    test('matches are marked in any case, longest word first', () {
      final p = wordsPattern(['rs', 'deb', 'debit']);
      expect(highlightParts('Rs 500 debited', p), [
        ('Rs', true),
        (' 500 ', false),
        ('debit', true), // not just "deb"
        ('ed', false),
      ]);
      expect(highlightParts('a.b', wordsPattern(['.'])), [
        ('a', false),
        ('.', true),
        ('b', false),
      ]); // regex characters are literal
      expect(highlightParts('plain', null), [('plain', false)]);
    });

    test('a far match is brought into view, starting on a word', () {
      final text = '${'word ' * 20}target here';
      final shown = aroundFirstMatch(text, wordsPattern(['target']));
      expect(shown, startsWith('…word'));
      expect(shown, contains('target here'));
      expect(shown.indexOf('target'), lessThan(40));
      expect(
        aroundFirstMatch('target first', wordsPattern(['target'])),
        'target first',
      );
      expect(aroundFirstMatch(text, wordsPattern(['absent'])), text);
      // No space to start on: the cut never lands inside an emoji.
      for (var n = 15; n <= 30; n++) {
        final emoji = '${'🎉' * n}!OFFER';
        final cut = aroundFirstMatch(emoji, wordsPattern(['offer']));
        expect(_wellFormed(cut), isTrue, reason: 'n=$n: $cut');
        expect(cut, contains('OFFER'));
      }
    });
  });
}

/// No lone surrogate: text Flutter can draw.
bool _wellFormed(String s) {
  for (var i = 0; i < s.length; i++) {
    final u = s.codeUnitAt(i);
    if (u >= 0xD800 && u <= 0xDBFF) {
      if (i + 1 >= s.length) return false;
      final next = s.codeUnitAt(i + 1);
      if (next < 0xDC00 || next > 0xDFFF) return false;
      i++;
    } else if (u >= 0xDC00 && u <= 0xDFFF) {
      return false;
    }
  }
  return true;
}
