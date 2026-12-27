import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:sms_classifier/sms_classifier.dart';
import 'package:test/test.dart';

/// Runs every case in test/fixtures/synthetic.jsonl (invented messages only —
/// real SMS never enter this repo) and reports each miss with the rule that
/// fired, so a failure says why, not just that.
void main() {
  // Resolved from the package root, so `dart test` works from any directory.
  final lib = Isolate.resolvePackageUriSync(
    Uri.parse('package:sms_classifier/sms_classifier.dart'),
  )!;
  final cases = File.fromUri(lib.resolve('../test/fixtures/synthetic.jsonl'))
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .map((l) => jsonDecode(l) as Map<String, dynamic>)
      .toList();

  test('fixtures file has at least 100 cases', () {
    expect(cases.length, greaterThanOrEqualTo(100));
  });

  test('every fixture case is sorted, sub-labelled and OTP-read correctly', () {
    final misses = <String>[];
    for (final c in cases) {
      final r = classify(
        SmsInput(
          sender: c['sender'] as String,
          body: c['body'] as String,
          senderIsContact: c['contact'] as bool,
        ),
      );
      final want = (
        c['category'] as String,
        c['sub'] as String?,
        c['otp'] as String?,
      );
      final got = (r.category.name, r.sub?.name, r.otp?.code);
      if (want != got) {
        misses.add('${c['id']}: want $want got $got via ${r.rule}');
      }
    }
    expect(misses, isEmpty, reason: misses.join('\n'));
  });

  group('sender', () {
    test('header with suffix keeps only the sender id', () {
      final s = parseSender('AX-HDFCBK-T');
      expect(s.kind, SenderKind.header);
      expect(s.key, 'HDFCBK');
      expect(s.suffix, TraiSuffix.t);
    });

    test('header without suffix and bare name share the same key', () {
      expect(parseSender('VM-HDFCBK').key, parseSender('HDFCBK').key);
      expect(parseSender('VM-HDFCBK').suffix, isNull);
    });

    test('phone numbers keep the last 10 digits', () {
      expect(parseSender('+91 90000-12345').key, '9000012345');
      expect(parseSender('9000012345').kind, SenderKind.phone);
    });

    test('short numeric codes are not people', () {
      expect(parseSender('56767').kind, SenderKind.shortCode);
    });
  });

  group('otp', () {
    test('no keyword means no OTP, even with a 6-digit number', () {
      expect(extractOtp('Your order 482913 has shipped'), isNull);
    });

    test('reads validity in minutes and hours', () {
      expect(
        extractOtp('OTP is 1234. Valid for 10 mins')?.validFor,
        const Duration(minutes: 10),
      );
      expect(
        extractOtp('OTP is 1234, expires in 2 hours')?.validFor,
        const Duration(hours: 2),
      );
    });

    test('skips amounts, account tails, dates and years', () {
      expect(
        extractOtp(
          'OTP for Rs 4500 on card ending 4321 dated 20/11/2026, '
          'Nov 2026',
        ),
        isNull,
      );
    });

    test('picks the code nearest the keyword', () {
      expect(extractOtp('Call 1800 for help. Your OTP is 6612.')?.code, '6612');
    });
  });

  group('sender rule override', () {
    test('moving a -S sender out of Transactions drops the Service label', () {
      final r = classify(
        const SmsInput(sender: 'AD-HDFCBK-S', body: 'Your statement is ready'),
        override: SmsCategory.personal,
      );
      expect(r.sub, isNull);
    });

    test('moving an OTP sender to Personal keeps its code, to copy and to '
        'clear', () {
      final r = classify(
        const SmsInput(sender: 'AX-HDFCBK-T', body: 'Your OTP is 553201'),
        override: SmsCategory.personal,
      );
      expect(r.category, SmsCategory.personal);
      expect(r.rule, 'sender_rule');
      expect(r.otp?.code, '553201');
      expect(r.sub, isNull);
    });

    test('a code the rules would not have found stays unfound', () {
      final r = classify(
        const SmsInput(sender: 'AX-SHOPIN-P', body: 'Your OTP is 553201'),
        override: SmsCategory.personal,
      );
      expect(r.otp, isNull);
    });

    test('a person moved to Money: a number they wrote is no code', () {
      for (final contact in [true, false]) {
        final r = classify(
          SmsInput(
            sender: '+919811100022',
            body: 'The gate code is 4821',
            senderIsContact: contact,
          ),
          override: SmsCategory.transactions,
        );
        expect(r.category, SmsCategory.transactions);
        expect(r.otp, isNull);
        expect(r.sub, isNull);
      }
      // Nor one a contact passed on.
      final passed = classify(
        const SmsInput(
          sender: '+919811100022',
          body: 'Your OTP is 553201',
          senderIsContact: true,
        ),
        override: SmsCategory.transactions,
      );
      expect(passed.otp, isNull);
    });

    test(
      'moving a promo sender to Transactions keeps OTP and suffix label',
      () {
        final r = classify(
          const SmsInput(sender: 'AX-SHOPIN-S', body: 'Your OTP is 553201'),
          override: SmsCategory.transactions,
        );
        expect(r.sub, SmsSub.otp);
        expect(r.otp?.code, '553201');
      },
    );
  });

  test('every rule name produced is in Classification.rules', () {
    for (final c in cases) {
      final r = classify(
        SmsInput(
          sender: c['sender'] as String,
          body: c['body'] as String,
          senderIsContact: c['contact'] as bool,
        ),
      );
      expect(Classification.rules, contains(r.rule));
    }
  });

  test(
    'empty or junk senders get the unknown key, never a shared real key',
    () {
      for (final s in ['', '   ', '+', '()']) {
        expect(parseSender(s).key, unknownKey, reason: 'sender "$s"');
      }
    },
  );

  test('a 30 KB crafted body stays fast', () {
    final body = 'x' * 15000 + '1' * 15000;
    final sw = Stopwatch()..start();
    classify(SmsInput(sender: 'VM-TEST', body: body));
    expect(sw.elapsedMilliseconds, lessThan(200));
  });

  test('contacts never carry an OTP chip', () {
    final r = classify(
      const SmsInput(
        sender: '+919800000000',
        body: 'OTP is 1234 lol',
        senderIsContact: true,
      ),
    );
    expect(r.category, SmsCategory.personal);
    expect(r.otp, isNull);
  });
  // What Sift SMS may delete on its own must STATE its code. All bodies
  // are invented, shaped like real Indian bank alerts and OTP messages.
  group('isStatedOtp', () {
    test('stated codes pass', () {
      for (final (body, code) in [
        ('Your OTP is 553201. Valid for 10 mins', '553201'),
        ('OTP: 4821 for login. Do not share it with anyone.', '4821'),
        ('482913 is your OTP for txn of Rs 2500 at AMAZON', '482913'),
        ('123456 is your Amazon verification code', '123456'),
        ('<#> 654321 is your code for Sift', '654321'),
        ('Use 7788 as your one time password', '7788'),
        ('OTP for transaction of Rs 2,500.00 at Flipkart is 445566', '445566'),
      ]) {
        expect(isStatedOtp(body, code), isTrue, reason: body);
      }
    });

    test('bank alerts with a warning and a balance never pass, even when a '
        'code was guessed', () {
      const debit =
          'INR 2,000.00 debited from A/c XX1234 on 20-11-26. Avl Bal 45000. '
          'Never share OTP with anyone. -Bank';
      const credit =
          'Rs 500 credited to your a/c. Available balance 82345. Do not '
          'share your OTP or PIN with anyone.';
      const statement =
          'Card statement: total due Rs 10,000, min due 1234, due 05-01. '
          'OTP is never asked by the bank.';
      for (final body in [debit, credit, statement]) {
        final guessed = extractOtp(body)?.code;
        if (guessed != null) {
          expect(isStatedOtp(body, guessed), isFalse, reason: body);
        }
        for (final n in ['45000', '82345', '1234']) {
          expect(isStatedOtp(body, n), isFalse, reason: '$n in $body');
        }
      }
    });

    test('money words between the keyword and the number: never passes', () {
      for (final body in [
        'Rs 2000 spent on card XX1234 using OTP at AMAZON on 20 Nov, avl '
            'limit is 45000',
        'OTP verified for txn of Rs 2000, available balance is 45000',
        'Your OTP request for a/c XX1234 failed; balance is 45000',
        '45000 is your available balance after OTP-verified txn',
      ]) {
        expect(isStatedOtp(body, '45000'), isFalse, reason: body);
      }
    });

    test('a code that is not the stated one does not pass', () {
      expect(isStatedOtp('Your OTP is 553201', '1234'), isFalse);
      expect(isStatedOtp('Use promo code 4455 for 10% off', '4455'), isFalse);
    });
  });

  // The Kotlin pop-up (OtpCheck.kt) is checked against the same
  // file by OtpCheckTest.kt — this keeps the Dart side honest.
  test('stated_otp.tsv: extractOtp + isStatedOtp + validity, row by row', () {
    final rows = File.fromUri(lib.resolve('../test/fixtures/stated_otp.tsv'))
        .readAsLinesSync()
        .where((l) => l.trim().isNotEmpty && !l.startsWith('#'))
        .toList();
    expect(rows.length, greaterThanOrEqualTo(20));
    for (final row in rows) {
      // The body may hold a tab: only the first two split columns off.
      final tab1 = row.indexOf('\t');
      final tab2 = row.indexOf('\t', tab1 + 1);
      final code = row.substring(0, tab1);
      final validMs = row.substring(tab1 + 1, tab2);
      final raw = row.substring(tab2 + 1);
      final body = raw.replaceAllMapped(
        RegExp(r'\\(u[0-9A-Fa-f]{4}|n)'),
        (m) => m.group(1) == 'n'
            ? '\n'
            : String.fromCharCode(
                int.parse(m.group(1)!.substring(1), radix: 16),
              ),
      );
      // As classify() reads it: the first maxBodyChars characters.
      final otp = extractOtp(
        body.length > maxBodyChars ? body.substring(0, maxBodyChars) : body,
      );
      final stated = otp != null && isStatedOtp(body, otp.code);
      expect(stated ? otp.code : '-', code, reason: raw);
      final v = stated ? otp.validFor?.inMilliseconds.toString() : null;
      expect(v ?? '-', validMs, reason: raw);
    }
  });

  // The Kotlin pop-up reads only the first 2000 characters,
  // like classify(); a code past them is not seen, and a long body stays cheap.
  test('a stated code past the first 2000 characters is not read', () {
    final long = '${'x' * 2100} Your OTP is 553201';
    final read = long.substring(0, maxBodyChars);
    expect(extractOtp(read), isNull);
    final sw = Stopwatch()..start();
    extractOtp(('OTP 1234 ' * 4000).substring(0, maxBodyChars));
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
