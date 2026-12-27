import 'package:flutter_test/flutter_test.dart';
import 'package:sift_sms/shell/linkify.dart';

/// Synthetic SMS shapes only.
void main() {
  List<(LinkKind, String)> links(String body) => [
    for (final p in linkify(body))
      if (p.kind != LinkKind.text) (p.kind, p.text),
  ];

  test('parts join back to the original body', () {
    const body =
        'Rs.4,565.00 debited from A/c XX1234. Not you? Call 1800 123 4567 '
        'or visit https://bank.example.in/help.';
    expect(linkify(body).map((p) => p.text).join(), body);
  });

  test('web links, without trailing punctuation', () {
    expect(links('Track: https://bit.ly/3abcD. Thanks'), [
      (LinkKind.url, 'https://bit.ly/3abcD'),
    ]);
    expect(links('(see www.example.com/offer)'), [
      (LinkKind.url, 'www.example.com/offer'),
    ]);
  });

  test('bare short domains get https', () {
    final p = linkify('Order shipped amzn.in/d/xyz12 today')[1];
    expect(p.kind, LinkKind.url);
    expect(p.text, 'amzn.in/d/xyz12');
    expect(p.uri.toString(), 'https://amzn.in/d/xyz12');
  });

  test('mobile and toll-free numbers become tel:', () {
    expect(links('Call +91 90000 12345 or 1800-123-4567'), [
      (LinkKind.phone, '+91 90000 12345'),
      (LinkKind.phone, '1800-123-4567'),
    ]);
    final p = linkify('Call 9000012345')[1];
    expect(p.uri.toString(), 'tel:9000012345');
  });

  test('e-mail addresses become mailto:', () {
    final p = linkify('Write to care@bank.example.in now')[1];
    expect(p.kind, LinkKind.email);
    expect(p.uri.toString(), 'mailto:care@bank.example.in');
  });

  test('amounts, OTPs, masked accounts and abbreviations stay text', () {
    for (final body in [
      'Your OTP is 553201. Valid for 10 mins',
      'Rs.500 credited. Avl Bal Rs.12,345.67',
      'A/c no. XX1234 debited',
      'INR 10000.00 due on 05-01-2026, e.g. via UPI',
      'Ref no 412345678901 for txn',
      'Amount 90000.12 paid',
    ]) {
      expect(links(body), isEmpty, reason: body);
    }
  });

  test('a longer digit run is not a phone number', () {
    expect(links('Acct 6123456789012 updated'), isEmpty);
  });

  test('empty body', () {
    expect(linkify(''), isEmpty);
  });

  // ---- harder shapes (invented) ----

  test('a malformed link stays text instead of throwing', () {
    const body = 'Broken https://[abc link';
    expect(links(body), isEmpty);
    expect(linkify(body).map((p) => p.text).join(), body);
  });

  test('a 50 KB body is linkified quickly (no quadratic scan)', () {
    final body = '${'a' * 50000}.b@c.in';
    final watch = Stopwatch()..start();
    linkify(body);
    expect(watch.elapsedMilliseconds, lessThan(500), reason: 'JIT test run');
  });

  test(
    'Hindi text, a danda or an ellipsis right after a link is not in it',
    () {
      expect(links('रिचार्ज करें www.jio.com। धन्यवाद'), [
        (LinkKind.url, 'www.jio.com'),
      ]);
      expect(links('Click https://bit.ly/3abcDअभी'), [
        (LinkKind.url, 'https://bit.ly/3abcD'),
      ]);
      expect(links('More at amzn.in/d/xyz…'), [
        (LinkKind.url, 'amzn.in/d/xyz'),
      ]);
    },
  );

  test('a UPI id is not a phone number', () {
    expect(links('Paid to 9000012345@ybl via UPI'), isEmpty);
    expect(
      links('Collect request from shop@paytm'),
      [(LinkKind.email, 'shop@paytm')]..clear(),
    ); // no dot after @: not an e-mail either
  });

  test('numbers after a word and . or - are tappable', () {
    expect(links('Mob.No.9000012345 updated'), [
      (LinkKind.phone, '9000012345'),
    ]);
    expect(links('Helpline-1800 123 4567'), [
      (LinkKind.phone, '1800 123 4567'),
    ]);
    expect(links('Call-9000012345 now'), [(LinkKind.phone, '9000012345')]);
  });

  test('landlines, +91 numbers and 1860 helplines are tappable', () {
    expect(links('Missed call from +91 1123456789 at 10:42'), [
      (LinkKind.phone, '+91 1123456789'),
    ]);
    expect(links('Customer care 1860 267 6161'), [
      (LinkKind.phone, '1860 267 6161'),
    ]);
    expect(links('Branch phone 011-26543210'), [
      (LinkKind.phone, '011-26543210'),
    ]);
  });

  test('sentence glue and amounts are not domains', () {
    expect(links('Visit your branch.In case of doubt call us'), isEmpty);
    expect(links('Cashback Rs.10.in your wallet'), isEmpty);
    expect(
      links('Self-KYC.Please update. Thanks for using our app.We care'),
      isEmpty,
    );
    expect(links('Pay at Jio.com today'), [(LinkKind.url, 'Jio.com')]);
  });

  test('reference numbers are not phone numbers', () {
    for (final body in [
      'PNR:8712345668 CNF/S4/32',
      'Txn ID 9000012345 successful',
      'Ref no. 9000012345',
      'Booking ID 0123-4567890 confirmed',
      'Acct 0071-12345678 credited',
      'Order #0123-456789 shipped',
      'Ref 060-1234567',
      'Pin 0120-345678',
      'UTR: 9000012345',
    ]) {
      expect(links(body), isEmpty, reason: body);
    }
    // …but the same shapes after a plain word still are.
    expect(links('Paid 9000012345 ok'), [(LinkKind.phone, '9000012345')]);
    expect(links('Noida office 0120-2345678'), [
      (LinkKind.phone, '0120-2345678'),
    ]);
  });

  test('dates and times after a dash stay text', () {
    expect(links('Pack valid till 22-Sep-26, 11.59pm'), isEmpty);
    expect(links('Due 19-11-2026 9000012345'), [
      (LinkKind.phone, '9000012345'),
    ]);
  });
}
