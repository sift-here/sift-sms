/// A one-time code found in an SMS.
class OtpInfo {
  const OtpInfo({required this.code, this.validFor});

  final String code;

  /// From text such as "valid for 10 mins"; null when the SMS does not say.
  final Duration? validFor;

  @override
  String toString() => 'OtpInfo($code, $validFor)';
}

final RegExp _keyword = RegExp(
  r'\b(?:otp|one[\s-]?time[\s-]?pass(?:word|code)?'
  r'|(?:verification|security|login|auth(?:entication)?|confirmation|sms|text)'
  r'\s+code'
  r'|passcode|code\s+is|pin\s+is'
  r'|your\s+(?:[\w-]+\s+){0,2}code'
  r'|is\s+your\s+(?:[\w-]+\s+){0,3}(?:code|otp|pin))\b'
  // Outside the \b group: "code:" is followed by a space or a digit, and
  // Devanagari letters are not word characters for \b.
  r'|\bcode\s*:'
  r'|ओटीपी|सत्यापन\s*कोड|वन\s*टाइम\s*पासवर्ड'
  // Android SMS Retriever prefix, used only on verification SMS.
  r'|<#>',
  caseSensitive: false,
);

/// Wording that makes a keyword about something else: shopping and area codes.
final RegExp _notAnOtpCode = RegExp(
  r'(?:coupon|promo|discount|referral|voucher|gift|pin|postal|zip)\s+code',
  caseSensitive: false,
);

/// "Never share OTP", "OTP never asked" — a warning, not a code.
final RegExp _negatedBefore = RegExp(
  r"(?:never|not|n't|ask(?:s|ed)?\s+for)\W+(?:\w+\W+){0,2}$",
  caseSensitive: false,
);
final RegExp _negatedAfter = RegExp(
  r'^\W*(?:never|not\b|is\s+not|will\s+never|with\s+anyone)',
  caseSensitive: false,
);

/// 4–8 digits, or the `123-456` style some apps use.
final RegExp _candidate = RegExp(r'(?<!\d)(?:\d{3}-\d{3}|\d{4,8})(?!\d)');

/// Words that, right before a number, mean it is not a code: money, account
/// tails, references, order numbers, helplines, and month names (so
/// "20 Nov 2026" is not read as 2026).
final RegExp _notACodeBefore = RegExp(
  r'(?:\brs\.?|\binr|₹|\ba/?c(?:\s*no\.?)?|\bacct|(?:^|[^a-z])x+|\*+'
  r'|\bending(?:\s+with)?|\bcard|\bref(?:\s*no\.?)?|\btxn\s*id|\bno|\bid'
  r'|\bamount|\bamt|\b(?:payment|txn|transaction)\s+of'
  r'|\border\s*(?:id|no)?|\bshipment|\bawb|\bpolicy|\bpnr|\bmerchant'
  r'|\bconsumer\s*no|\bflat'
  r'|\bcall(?:\s+us)?(?:\s+(?:on|at))?|\bdial|\bsms\s+block(?:\s+\w+)?'
  r'|\bsms\s+\w+\s+to'
  r'|\bblock(?:\s+cc)?|\bhelpline|\btoll\s*free|\breport\w*(?:\s+\w+)?\s+(?:at|on)'
  r'|\b(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?'
  r'|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))$',
);

/// After a keyword: "OTP is 1234", "OTP: 1234", "OTP for … is 1234".
final RegExp _strongAfter = RegExp(
  r'^(?:[\s:=#-]*(?:is)?[\s:=#-]*|[^.\n]{0,60}?\bis\s*:?\s*)$',
  caseSensitive: false,
);

/// Before a keyword: "1234 is your OTP", "Use 1234 as your code".
final RegExp _strongBefore = RegExp(r'^\s*(?:is|as)?\b', caseSensitive: false);

final RegExp _sentenceBreak = RegExp(r'[.!?]\s|\n');

final RegExp _validity = RegExp(
  r'(?:valid|expires?|expiring)\D{0,20}?(\d{1,3})\s*'
  r'(min(?:ute)?s?|hrs?|hours?|sec(?:ond)?s?)\b',
  caseSensitive: false,
);

const int _maxDistance = 80;

/// Before a keyword, a stated code: "1234 is your OTP", "1234 is your
/// Amazon verification code", "Use 1234 as your code".
final RegExp _statedBefore = RegExp(
  r'^\s*(?:is|as)\s+(?:your|the|an?)?\s*(?:[\w-]+\s+){0,3}$',
  caseSensitive: false,
);

/// After a keyword, a stated code: "OTP is 1234", "OTP: 1234", "OTP for
/// Rs 2,500.00 at Flipkart is 1234" — a decimal point inside an amount is
/// allowed, a full stop is not.
final RegExp _statedAfter = RegExp(
  r'^(?:[\s:=#-]*(?:is)?[\s:=#-]*|(?:[^.\n]|\.(?=\d))*?\bis\s*:?\s*)$',
  caseSensitive: false,
);

/// Between a keyword and a number, words that make the number money or a
/// reference, not a code. A miss here only keeps an OTP.
final RegExp _moneyWords = RegExp(
  r'\b(?:avl|bal|balance|limit|due|amount|amt|total|ref|spent|debited|credited)\b',
  caseSensitive: false,
);

/// A keyword that itself starts the statement: "is your OTP", "as your code".
final RegExp _startsStated = RegExp(r'^(?:is|as)\b', caseSensitive: false);

/// Only this much of a body is checked (as the classifier reads).
const int _maxChecked = 2000;

/// Whether [code] is **stated** as the one-time code in [body] — "OTP is
/// 1234", "OTP: 1234", "1234 is your OTP" — next to a keyword that is not
/// part of a warning ("never share OTP"). Nearness alone is not enough.
///
/// [extractOtp] finds the best guess for the Copy chip; this is the strict
/// test for anything Sift SMS deletes on its own: a bank alert with
/// "Avl Bal 45000 … Never share OTP" has a guessed code but no stated one.
bool isStatedOtp(String body, String code) {
  if (body.length > _maxChecked) body = body.substring(0, _maxChecked);
  for (final k in _keyword.allMatches(body)) {
    final from = k.start > 16 ? k.start - 16 : 0;
    if (_notAnOtpCode.hasMatch(body.substring(from, k.end))) continue;
    if (_negatedBefore.hasMatch(body.substring(from, k.start)) ||
        _negatedAfter.hasMatch(body.substring(k.end))) {
      continue;
    }
    // "is your available balance after OTP": the keyword itself names money.
    if (_moneyWords.hasMatch(k.group(0)!)) continue;
    for (final m in _candidate.allMatches(body)) {
      if (m.group(0)!.replaceAll('-', '') != code) continue;
      if (m.start >= k.end) {
        final gap = body.substring(k.end, m.start);
        // "OTP verified …, available balance is 45000": the number is money.
        if (_moneyWords.hasMatch(gap)) continue;
        if (gap.length <= 70 &&
            _statedAfter.hasMatch(gap) &&
            !_sentenceBreak.hasMatch(gap)) {
          return true;
        }
      } else if (m.end <= k.start) {
        final gap = body.substring(m.end, k.start);
        if (_moneyWords.hasMatch(gap)) continue;
        // "1234 is your OTP": the keyword match itself may start at "is".
        final startsStated =
            gap.trim().isEmpty && _startsStated.hasMatch(k.group(0)!);
        if (gap.length <= 30 && (_statedBefore.hasMatch(gap) || startsStated)) {
          return true;
        }
      }
    }
  }
  return false;
}

/// Finds the one-time code in [body], or null when there is none.
///
/// A code is a 4–8 digit number near an OTP keyword that is not an amount,
/// date, time, account tail, order number, helpline or reference number.
/// When several numbers qualify, "OTP is 1234" / "1234 is your OTP" shapes win
/// over mere nearness, and a keyword inside a warning ("never share OTP")
/// counts for less.
OtpInfo? extractOtp(String body) {
  final keywords = <_Keyword>[];
  for (final k in _keyword.allMatches(body)) {
    final from = k.start > 16 ? k.start - 16 : 0;
    final around = body.substring(from, k.end);
    if (_notAnOtpCode.hasMatch(around)) continue;
    final negated =
        _negatedBefore.hasMatch(body.substring(from, k.start)) ||
        _negatedAfter.hasMatch(body.substring(k.end));
    keywords.add(
      _Keyword(
        k.start,
        k.end,
        negated: negated,
        strong: _strongWording.hasMatch(k.group(0)!),
      ),
    );
  }
  if (keywords.isEmpty) return null;

  String? best;
  var bestScore = double.infinity;
  for (final m in _candidate.allMatches(body)) {
    if (!_looksLikeCode(body, m.start, m.end)) continue;
    for (final k in keywords) {
      final after = m.start >= k.end;
      final before = m.end <= k.start;
      final gap = after
          ? body.substring(k.end, m.start)
          : (before ? body.substring(m.end, k.start) : '');
      if (gap.length > _maxDistance) continue;

      var score = gap.length.toDouble();
      final strong = after
          ? _strongAfter.hasMatch(gap)
          : (before ? gap.length <= 20 && _strongBefore.hasMatch(gap) : true);
      if (strong && !_sentenceBreak.hasMatch(gap)) score -= 1000;
      if (_sentenceBreak.hasMatch(gap)) score += 60;
      if (k.negated) score += 30;
      // On a tie, "OTP is 7788" beats "booking code is 4512".
      if (k.strong) score -= 5;

      if (score < bestScore) {
        bestScore = score;
        best = m.group(0)!.replaceAll('-', '');
      }
    }
  }
  if (best == null) return null;
  return OtpInfo(code: best, validFor: _parseValidity(body));
}

/// True when the body uses OTP wording strong enough to pull a message from a
/// phone number out of Personal ("code is 4321" from a friend does not).
bool hasStrongOtpWording(String body) => _strongWording.hasMatch(body);

final RegExp _strongWording = RegExp(
  r'\b(?:otp|one[\s-]?time|verification|passcode)\b|<#>|ओटीपी'
  r'|वन\s*टाइम\s*पासवर्ड|सत्यापन\s*कोड',
  caseSensitive: false,
);

class _Keyword {
  _Keyword(this.start, this.end, {required this.negated, required this.strong});
  final int start;
  final int end;
  final bool negated;
  final bool strong;
}

bool _looksLikeCode(String body, int start, int end) {
  final before = start > 0 ? body[start - 1] : '';
  final before2 = start > 1 ? body[start - 2] : '';
  final after = end < body.length ? body[end] : '';
  final after2 = end + 1 < body.length ? body[end + 1] : '';

  // Dates and times: 20/11/2026, 10:45 — but not "OTP:607182".
  if ((before == '/' || before == ':') && _isDigit(before2)) return false;
  if ((after == '/' || after == ':') && _isDigit(after2)) return false;
  // Glued to letters: IDs such as AB123456 or 4abCd1, not numeric codes.
  if (_isLetter(before) || _isLetter(after)) return false;
  // 20-11-2026, but not G-582012.
  if (before == '-' && _isDigit(before2)) return false;
  if (after == '-' && _isDigit(after2)) return false;
  // Amounts: 12345.50, 1,23,456.
  if ((after == '.' || after == ',') && _isDigit(after2)) return false;
  if ((before == '.' || before == ',') && _isDigit(before2)) return false;
  // Spaced phone groups: 1860 266 2666, 98765 43210.
  if (_spacedGroupBefore.hasMatch(body.substring(0, start)) ||
      _spacedGroupAfter.hasMatch(body.substring(end))) {
    return false;
  }
  // Times: "at 1030 hrs".
  if (_timeAfter.hasMatch(body.substring(end))) return false;

  final from = start > 32 ? start - 32 : 0;
  final context = body
      .substring(from, start)
      .toLowerCase()
      .replaceFirst(_trailingPunct, '');
  // Years after "till 2026", "since 2019".
  if (_year.hasMatch(body.substring(start, end)) &&
      _yearLead.hasMatch(context)) {
    return false;
  }
  return !_notACodeBefore.hasMatch(context);
}

final RegExp _spacedGroupBefore = RegExp(r'\d{3,}[ ]$');
final RegExp _spacedGroupAfter = RegExp(r'^[ ]\d{3,}');
final RegExp _timeAfter = RegExp(
  r'^\s?(?:hrs?|hours|am|pm)\b',
  caseSensitive: false,
);
final RegExp _year = RegExp(r'^(?:19|20)\d\d$');
final RegExp _yearLead = RegExp(
  r'\b(?:till|until|upto|up\s+to|on|by|since|in|year|fy)$',
);

final RegExp _trailingPunct = RegExp(r'[\s:#.=-]+$');

bool _isDigit(String c) =>
    c.isNotEmpty && c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;

final RegExp _letter = RegExp('[A-Za-z]');

bool _isLetter(String c) => c.isNotEmpty && _letter.hasMatch(c);

Duration? _parseValidity(String body) {
  final m = _validity.firstMatch(body);
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  final unit = m.group(2)!.toLowerCase();
  if (unit.startsWith('h')) return Duration(hours: n);
  if (unit.startsWith('s')) return Duration(seconds: n);
  return Duration(minutes: n);
}
