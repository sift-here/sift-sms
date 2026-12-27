import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/features/sms/data/db.dart';

void main() {
  test(
    'schema creates and round-trips a row in an in-memory database',
    () async {
      final db = SiftDb(NativeDatabase.memory());
      addTearDown(db.close);
      await db
          .into(db.messages)
          .insert(
            MessagesCompanion.insert(
              id: const Value(1),
              threadId: 1,
              address: 'AX-HDFCBK-T',
              senderKey: 'HDFCBK',
              body: 'hi',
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
      expect((await db.watchVisible().first).single.senderKey, 'HDFCBK');
    },
  );
}
