/// Finds the tappable parts of a message: web links, bare short domains
/// (`amzn.in/d/x`), e-mail addresses and Indian phone numbers. Everything else
/// — amounts, OTPs, masked account numbers — stays text.
library;

enum LinkKind { text, url, email, phone }

class LinkPart {
  const LinkPart(this.kind, this.text, [this.uri]);

  final LinkKind kind;
  final String text;

  /// What opening the part launches; null for plain text.
  final Uri? uri;

  @override
  bool operator ==(Object other) =>
      other is LinkPart &&
      other.kind == kind &&
      other.text == text &&
      other.uri == uri;

  @override
  int get hashCode => Object.hash(kind, text, uri);

  @override
  String toString() => 'LinkPart($kind, "$text", $uri)';
}

// Order = priority when two matches overlap at the same start.
// Left-anchored so a long run of word characters is not re-scanned from every
// position (quadratic on a 50 KB body).
final _email = RegExp(
  r'(?<![\w.+-])[\w.+-]+@[\w-]+(?:\.[\w-]+)+',
  caseSensitive: false,
);

/// Links end at whitespace, quotes, angle brackets or the first non-ASCII
/// character — Hindi text or a danda (।) right after a link is not
/// part of it.
const _linkChars = r'[^\s<>"\u0080-￿]';
final _url = RegExp('(?:https?://|www\\.)$_linkChars+', caseSensitive: false);

/// A bare domain on a short list of TLDs seen in Indian SMS. A list, not any
/// "word.word": `Rs.500`, `A/c.no` and `e.g.` must stay text. The TLD must be
/// lowercase (`branch.In case` is a sentence) and the label before it must
/// hold a letter (`Rs.10.in` is an amount).
final _domain = RegExp(
  // The last label's letter is checked by a look-ahead, not `x*[A-Za-z]x*`:
  // that form tries every split of a long word (quadratic).
  r'(?<![\w@./-])(?:[A-Za-z0-9-]+\.)*(?=[0-9-]*[A-Za-z])[A-Za-z0-9-]+'
  r'\.(?:in|com|ly|co|me|io|org|net|app|gl)(?![A-Za-z0-9])'
  '(?:/$_linkChars*)?',
);

/// Phone numbers worth a tap: mobiles (10 digits from 6–9, optional +91 / 0),
/// anything after +91, 1800 / 1860 helplines, landlines written with an STD
/// code and a dash, 11 digits in all (011-2xxxxxxx, 0120-xxxxxxx). Never
/// inside a longer digit run, never a UPI id (`98…@ybl`), never right after a
/// reference word (`PNR:87…`, `Txn ID 98…`, `Booking ID 0123-…`). A number
/// right after a word and `.`/`-` (`Mob.No.98…`, `Call-98…`) counts; after a
/// digit and `.`/`-` (an amount, a date) it doesn't.
const _refWords =
    r'(?:pnr|ref|txn|id|order|booking|acct|a/c|utr|policy|ticket|invoice)';
const _before =
    '(?<![\\w/+,])(?<!\\d[.-])'
    '(?<!\\b$_refWords(?:\\s*(?:no|number))?[\\s.:#-]{0,3})';
const _after = r'(?![\w/@])';
final _phone = RegExp(
  '$_before(?:(?:\\+91|0)[\\s-]?)?[6-9]\\d{4}[\\s-]?\\d{5}$_after'
  '|$_before\\+91[\\s-]?\\d{10}$_after'
  '|${_before}18[06]0[\\s-]?\\d{3}[\\s-]?\\d{3,4}$_after'
  '|${_before}0[1-8](?:\\d-\\d{8}|\\d{2}-\\d{7}|\\d{3}-\\d{6})$_after',
  caseSensitive: false,
);

const _trailing = '.,;:!?)\'"]…';

List<LinkPart> linkify(String body) {
  final found = <(int, int, LinkKind)>[];
  void collect(RegExp re, LinkKind kind) {
    for (final m in re.allMatches(body)) {
      var end = m.end;
      if (kind == LinkKind.url) {
        while (end > m.start && _trailing.contains(body[end - 1])) {
          end--;
        }
      }
      if (end > m.start) found.add((m.start, end, kind));
    }
  }

  collect(_email, LinkKind.email);
  collect(_url, LinkKind.url);
  collect(_domain, LinkKind.url);
  collect(_phone, LinkKind.phone);

  // Earliest first; at the same start the longer (then higher-priority) wins.
  final order = {for (final (i, k) in LinkKind.values.indexed) k: i};
  found.sort((a, b) {
    final byStart = a.$1.compareTo(b.$1);
    if (byStart != 0) return byStart;
    final byLength = (b.$2 - b.$1).compareTo(a.$2 - a.$1);
    if (byLength != 0) return byLength;
    return order[a.$3]!.compareTo(order[b.$3]!);
  });

  final parts = <LinkPart>[];
  var at = 0;
  for (final (start, end, kind) in found) {
    if (start < at) continue; // overlaps a part already taken
    final text = body.substring(start, end);
    final uri = _uriFor(kind, text);
    if (uri == null) continue; // malformed (`https://[abc`): stays text
    if (start > at) {
      parts.add(LinkPart(LinkKind.text, body.substring(at, start)));
    }
    parts.add(LinkPart(kind, text, uri));
    at = end;
  }
  if (at < body.length) parts.add(LinkPart(LinkKind.text, body.substring(at)));
  return parts;
}

/// Only https/http, tel (digits) and mailto ever come out; null if the text
/// does not parse as a URI.
Uri? _uriFor(LinkKind kind, String text) => switch (kind) {
  LinkKind.email => Uri.tryParse('mailto:$text'),
  LinkKind.phone => Uri(
    scheme: 'tel',
    path: text.replaceAll(RegExp(r'[\s-]'), ''),
  ),
  LinkKind.url => Uri.tryParse(
    RegExp(r'^https?://', caseSensitive: false).hasMatch(text)
        ? text
        : 'https://$text',
  ),
  LinkKind.text => null,
};
