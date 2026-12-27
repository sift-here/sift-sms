import 'category.dart';
import 'otp.dart';
import 'sender.dart';

/// One SMS to classify.
class SmsInput {
  const SmsInput({
    required this.sender,
    required this.body,
    this.senderIsContact = false,
  });

  /// The address as the SMS store gives it: `AX-HDFCBK-T`, `+919000012345`…
  final String sender;
  final String body;

  /// True when the sender is a saved contact. Contacts are always Personal.
  final bool senderIsContact;
}

/// Where an SMS goes, and why.
class Classification {
  const Classification({
    required this.category,
    required this.rule,
    required this.confidence,
    required this.sender,
    this.sub,
    this.otp,
  });

  final SmsCategory category;
  final SmsSub? sub;

  /// Which rule decided — one of [rules]. Stored as a string in the app DB.
  final String rule;

  /// Every value [rule] can take.
  static const List<String> rules = [
    'sender_rule',
    'contact',
    'phone',
    'phone_otp',
    'suffix_t',
    'suffix_s',
    'suffix_g',
    'suffix_p',
    'otp',
    'money',
    'offer',
    'fallback',
  ];

  /// 0–1; how much the rule that fired is trusted.
  final double confidence;

  final SenderInfo sender;

  /// The one-time code. Set only for Transactions, and for a sender you moved
  /// out of it, so the UI can show the copy chip whenever this is non-null.
  final OtpInfo? otp;

  @override
  String toString() =>
      'Classification($category, $sub, $rule, $confidence, $otp, $sender)';
}

/// Only this much of a body is read. Real SMS are under ~1 600 characters;
/// the cap keeps a crafted 30 KB message cheap inside the SMS receiver.
const int maxBodyChars = 2000;

/// Sorts [sms] into a tab. Rules run in order; the first match wins.
///
/// [override] is your correction for this sender (a sender rule):
/// it decides the tab, and the sub-label follows it. A code the rules found
/// stays with the message, whichever tab it is in. Transactional takes one more: a
/// code a business states as such, in an SMS marked as an offer. Never a
/// number a person wrote ("the gate code is 4821"): the app clears old codes.
Classification classify(SmsInput sms, {SmsCategory? override}) {
  final sender = parseSender(sms.sender);
  final body = sms.body.length > maxBodyChars
      ? sms.body.substring(0, maxBodyChars)
      : sms.body;
  final otp = extractOtp(body);
  final suffixSub = switch (sender.suffix) {
    TraiSuffix.s => SmsSub.service,
    TraiSuffix.g => SmsSub.government,
    _ => null,
  };

  Classification result(
    SmsCategory category,
    String rule,
    double confidence, [
    SmsSub? sub,
  ]) {
    final transactions = category == SmsCategory.transactions;
    return Classification(
      category: category,
      sub: transactions && otp != null ? SmsSub.otp : sub,
      rule: rule,
      confidence: confidence,
      sender: sender,
      otp: transactions ? otp : null,
    );
  }

  if (override != null) {
    final money = override == SmsCategory.transactions;
    final stated = money && !sms.senderIsContact && hasStrongOtpWording(body)
        ? otp
        : null;
    final code = classify(sms).otp ?? stated;
    return Classification(
      category: override,
      sub: !money
          ? null
          : code != null
          ? SmsSub.otp
          : suffixSub,
      rule: 'sender_rule',
      confidence: 1.0,
      sender: sender,
      otp: code,
    );
  }

  if (sms.senderIsContact) {
    return result(SmsCategory.personal, 'contact', 0.99);
  }

  if (sender.kind == SenderKind.phone) {
    return otp != null && hasStrongOtpWording(body)
        ? result(SmsCategory.transactions, 'phone_otp', 0.85)
        : result(SmsCategory.personal, 'phone', 0.9);
  }

  switch (sender.suffix) {
    case TraiSuffix.t:
      return result(SmsCategory.transactions, 'suffix_t', 0.95);
    case TraiSuffix.s:
      return result(SmsCategory.transactions, 'suffix_s', 0.95, suffixSub);
    case TraiSuffix.g:
      return result(SmsCategory.transactions, 'suffix_g', 0.95, suffixSub);
    case TraiSuffix.p:
      return result(SmsCategory.promotions, 'suffix_p', 0.95);
    case null:
      break;
  }

  if (otp != null) return result(SmsCategory.transactions, 'otp', 0.9);

  final offer = _offer.hasMatch(body);
  if (_isMoney(body, offer: offer)) {
    return result(SmsCategory.transactions, 'money', 0.8);
  }
  if (offer) return result(SmsCategory.promotions, 'offer', 0.7);

  return result(SmsCategory.transactions, 'fallback', 0.4);
}

// Lookbehinds keep these linear on long runs of x, * or digits.
final RegExp _strongMoney = RegExp(
  r'\b(?:debited|credited|withdrawn|avl\.?\s*bal|available\s+bal(?:ance)?'
  r'|avl\.?\s*lmt|upi\s*(?:ref|txn)|txn\s*(?:id|ref)|neft|imps|rtgs)\b'
  r'|(?<![x*])(?:xx+|\*{2,})\d{2,6}',
  caseSensitive: false,
);

final RegExp _weakMoney = RegExp(
  r'\b(?:spent|paid|payment|received|transferred|refund(?:ed)?|purchase'
  r'|transaction|txn|emi|bill|due|premium|recharge)\b',
  caseSensitive: false,
);

/// A bill or payment that happened — beats offer wording such as "get 5%
/// cashback" in the same SMS.
final RegExp _billDone = RegExp(
  r'\b(?:bill|premium|emi|payment)\b[^.]{0,60}?\b(?:generated|has\s+been\s+paid'
  r'|is\s+paid|paid|received|successful|due\s+(?:on|by|date))\b',
  caseSensitive: false,
);

/// Offer wording a real bill or payment confirmation does not use.
final RegExp _strongOffer = RegExp(
  r'\b(?:(?:apply|shop|buy|book|order)\s+now|no\s+cost\s+emi|use\s+code'
  r'|cashback\s+on\s+your\s+first)\b',
  caseSensitive: false,
);

final RegExp _amount = RegExp(
  r'(?:\brs\.?|\binr|₹)\s?\d[\d,]*(?:\.\d+)?'
  r'|(?<![\d,.])\d[\d,]*(?:\.\d+)?\s?(?:rs|inr)\b',
  caseSensitive: false,
);

final RegExp _offer = RegExp(
  r'\b(?:offers?|sale|discounts?|cashback|coupons?|vouchers?|deals?|hurry'
  r'|limited\s+(?:time|period)|(?:shop|buy|order|book|apply|explore)\s+now'
  r'|click|win|winner|free|exclusive|save|flat|tnc|subscribe'
  r'|unsubscribe|pre-?approved|congratulations|rewards?|bonus|lowest'
  r'|best\s+price|eligible)\b'
  r'|(?<!\d)\d+\s?%\s?off|\bt\s?&\s?c\b',
  caseSensitive: false,
);

/// Transactions need a transaction word, not just an amount — "Get Rs 500
/// cashback" is a promotion. A bill that was generated or paid counts even
/// when the SMS also pitches an offer.
bool _isMoney(String body, {required bool offer}) {
  if (_strongMoney.hasMatch(body)) return true;
  final amount = _amount.hasMatch(body);
  if (amount && _billDone.hasMatch(body) && !_strongOffer.hasMatch(body)) {
    return true;
  }
  return !offer && amount && _weakMoney.hasMatch(body);
}
