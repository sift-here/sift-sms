import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';
import 'package:sift_sms/features/sms/data/sms_repository.dart';
import 'package:sms_classifier/sms_classifier.dart';

import 'support/fakes.dart';

/// Above SQLite's 32 766 bound-variable limit: before chunking, a classifier
/// upgrade on a phone this size made every sync fail with "too many SQL
/// variables" and new SMS stopped appearing.
void main() {
  test(
    '33 000 messages: classifier upgrade and mass delete both go through',
    () async {
      const n = 33000;
      final db = SiftDb(NativeDatabase.memory());
      addTearDown(db.close);
      final phone = FakePhone([
        // Real-length bodies, every 10th unread, 3 300 conversations:
        // the list query's cost grows with all of these.
        for (var i = 1; i <= n; i++)
          sms(i, 'AX-S${i % 3300}-T', '$i ${'m' * 300}', read: i % 10 != 0),
      ], pageSize: 2000);
      final rp = SmsRepository(
        db,
        phone,
        contactsAllowed: () async => false,
        sort: sortHere,
      );
      expect((await rp.sync()).added, n);

      // The tab list and the tabs' counts at this size (one query each).
      final watch = Stopwatch()..start();
      final rows = await db.watchConversations(1, limit: 50).first;
      final listMs = watch.elapsedMilliseconds;
      final counts = await db.watchUnreadCounts(todayMs: 0).first;
      // ignore: avoid_print
      print('list $listMs ms, counts ${watch.elapsedMilliseconds - listMs} ms');
      expect(rows, hasLength(50));
      expect(counts.all.keys, [1]);
      expect(counts.today, counts.all);
      expect(rows.first.snippet.length, SiftDb.snippetLength);

      await db
          .update(db.messages)
          .write(const MessagesCompanion(classifierVersion: Value(0)));
      expect((await rp.sync()).resorted, n);

      phone.store.removeWhere((id, _) => id > 10);
      expect((await rp.sync()).deleted, n - 10);
      final left = await db.select(db.messages).get();
      expect(left, hasLength(10));
      expect(left.first.classifierVersion, classifierVersion);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
