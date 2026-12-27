import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/sms_source.dart';

SmsMessage msg(int id, {String address = 'AX-TEST-T', String body = 'hi'}) =>
    SmsMessage(
      id: id,
      threadId: 1,
      address: address,
      body: body,
      date: id * 1000,
      type: 1,
      read: true,
    );

/// Serves [all] in pages exactly like the Kotlin reader: `_id > afterId`,
/// ascending, at most `limit`.
class FakeApi extends SmsHostApi {
  FakeApi(this.all, {this.contacts = const [], this.failAfterCalls});

  final List<SmsMessage> all;
  final List<ContactNumber> contacts;
  final int? failAfterCalls;
  final calls = <(int, int)>[];

  @override
  Future<SmsPage> queryMessages(int afterId, int limit) async {
    calls.add((afterId, limit));
    if (failAfterCalls != null && calls.length > failAfterCalls!) {
      throw PlatformException(code: 'permission_denied');
    }
    final rest = all.where((m) => m.id > afterId).toList();
    final page = rest.take(limit).toList();
    return SmsPage(
      messages: page,
      lastId: page.isEmpty ? afterId : page.last.id,
      hasMore: rest.length > limit,
    );
  }

  @override
  Future<int> countMessages() async => all.length;

  @override
  Future<List<ContactNumber>> queryContactNumbers() async => contacts;

  final byIdBatches = <int>[];

  @override
  Future<List<SmsMessage>> queryMessagesByIds(List<int> ids) async {
    byIdBatches.add(ids.length);
    return [
      for (final m in all)
        if (ids.contains(m.id)) m,
    ];
  }
}

void main() {
  test('empty store yields no pages and asks once', () async {
    final api = FakeApi([]);
    final pages = await PigeonSmsSource(api).readAll().toList();
    expect(pages, isEmpty);
    expect(api.calls, [(0, 500)]);
  });

  test(
    'reads every message across pages, in order, with gaps in ids',
    () async {
      final ids = [3, 7, 8, 20, 21, 22, 40];
      final api = FakeApi([for (final i in ids) msg(i)]);
      final pages = await PigeonSmsSource(api).readAll(pageSize: 3).toList();
      expect(pages.map((p) => p.length), [3, 3, 1]);
      expect(pages.expand((p) => p).map((m) => m.id), ids);
      expect(api.calls.map((c) => c.$1), [0, 8, 22]);
    },
  );

  test('a permission error mid-read surfaces to the caller', () async {
    final api = FakeApi([
      for (var i = 1; i <= 10; i++) msg(i),
    ], failAfterCalls: 1);
    final stream = PigeonSmsSource(api).readAll(pageSize: 4);
    await expectLater(
      stream,
      emitsThrough(emitsError(isA<PlatformException>())),
    );
  });

  test(
    'contacts are keyed by the same sender key the classifier uses',
    () async {
      final api = FakeApi(
        [],
        contacts: [
          ContactNumber(number: '+91 90000-12345', name: 'Asha'),
          ContactNumber(number: '09811122233', name: 'Ravi'),
          ContactNumber(number: '121', name: 'Operator'),
        ],
      );
      final byKey = await PigeonSmsSource(api).contactsByKey();
      expect(byKey, {'9000012345': 'Asha', '9811122233': 'Ravi'});
    },
  );

  test('by-id reads go out in batches of at most 500', () async {
    final api = FakeApi([for (var i = 1; i <= 1100; i++) msg(i)]);
    final rows = await PigeonSmsSource(
      api,
    ).messagesByIds([for (var i = 1; i <= 1100; i++) i]);
    expect(rows, hasLength(1100));
    expect(api.byIdBatches, [500, 500, 100]);
  });

  test('New message gets each number as saved, country code kept', () async {
    final api = FakeApi(
      [],
      contacts: [
        ContactNumber(number: '+44 7700 900-123', name: 'Tom'),
        ContactNumber(number: '90000 12345', name: 'Asha'),
        ContactNumber(number: '+91 90000 12345', name: 'Asha'),
        ContactNumber(number: '121', name: 'Operator'),
      ],
    );
    expect(await PigeonSmsSource(api).contactPicks(), {
      '7700900123': (name: 'Tom', number: '+447700900123'),
      '9000012345': (name: 'Asha', number: '+919000012345'),
    });
  });

  test('a number saved under two names always gets the same one', () async {
    final api = FakeApi(
      [],
      contacts: [
        ContactNumber(number: '9000012345', name: 'Zed'),
        ContactNumber(number: '+919000012345', name: 'Asha'),
      ],
    );
    expect(await PigeonSmsSource(api).contactsByKey(), {'9000012345': 'Asha'});
  });

  test("the contact book groups a person's numbers, Mobile first; a number "
      'saved twice keeps the country code', () async {
    final api = FakeApi(
      [],
      contacts: [
        ContactNumber(
          number: '90000 12345',
          name: 'Asha',
          contactId: 1,
          label: 'Mobile',
        ),
        ContactNumber(
          number: '+91 90000 12345',
          name: 'Asha',
          contactId: 1,
          label: 'Mobile',
        ),
        ContactNumber(
          number: '022 2345 6789',
          name: 'Asha',
          contactId: 1,
          label: 'Work',
        ),
        ContactNumber(
          number: '+91 98111 22233',
          name: 'Asha',
          contactId: 1,
          label: 'Home',
        ),
        ContactNumber(number: '+44 7700 900123', name: 'Tom', contactId: 2),
        ContactNumber(
          number: '121',
          name: 'Operator',
          contactId: 3,
          label: 'Other',
        ),
      ],
    );
    final book = await PigeonSmsSource(api).contactBook();
    final asha = book.forKey('9000012345')!;
    expect(asha.number, '+919000012345');
    expect(asha.label, 'Mobile');
    expect(
      [for (final o in book.othersOf('9000012345')) o.label],
      ['Home', 'Work'],
    );
    expect(
      [for (final o in book.othersOf('9811122233')) o.label],
      ['Mobile', 'Work'],
    );
    expect(book.othersOf('7700900123'), isEmpty, reason: 'one number only');
    expect(book.forKey('9999999999'), isNull);
    expect(book.forKey('121'), isNull, reason: 'not a phone number');
    expect(ContactBook.empty().entries, isEmpty);
  });

  test('a number saved under two people: one person wins as a whole, the '
      'same every time; Mobile ranks first in any language', () async {
    final api = FakeApi(
      [],
      contacts: [
        // "Home" read first, "Mom" alphabetically after: Home wins whole.
        ContactNumber(
          number: '022 2345 6789',
          name: 'Home',
          contactId: 7,
          label: 'Main',
        ),
        ContactNumber(
          number: '+91 22 2345 6789',
          name: 'Mom',
          contactId: 3,
          label: 'Landline',
        ),
        ContactNumber(
          number: '+91 90000 12345',
          name: 'Mom',
          contactId: 3,
          label: 'मोबाइल',
          type: 2,
        ),
        ContactNumber(
          number: '+91 98111 22233',
          name: 'Mom',
          contactId: 3,
          label: 'Work',
          type: 3,
        ),
      ],
    );
    final book = await PigeonSmsSource(api).contactBook();
    final shared = book.forKey('2223456789')!;
    expect((shared.name, shared.contactId, shared.label), ('Home', 7, 'Main'));
    expect(
      shared.number,
      '+912223456789',
      reason: 'the form with a country code',
    );
    expect(book.othersOf('2223456789'), isEmpty, reason: "not Mom's numbers");
    expect(
      [for (final o in book.othersOf('9811122233')) o.label],
      ['मोबाइल'],
      reason: 'Mobile by its type, whatever the label says',
    );
  });
}
