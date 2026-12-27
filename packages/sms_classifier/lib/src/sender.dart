/// What kind of address sent the SMS.
enum SenderKind {
  /// A phone number with 10 or more digits — a person, or a business number.
  phone,

  /// A DLT header such as `AX-HDFCBK-T`, or a bare name such as `HDFCBK`.
  header,

  /// A numeric short code under 10 digits, such as `56767`.
  shortCode,
}

/// The TRAI category suffix on a header (May 2025 onward).
enum TraiSuffix {
  /// `-P` promotional.
  p,

  /// `-S` service.
  s,

  /// `-T` transactional.
  t,

  /// `-G` government.
  g,
}

/// A parsed sender address.
class SenderInfo {
  const SenderInfo({required this.kind, required this.key, this.suffix});

  final SenderKind kind;

  /// Stable identity across routes: `AX-HDFCBK-T` and `VM-HDFCBK` both give
  /// `HDFCBK`; `+91 90000 12345` and `9000012345` both give `9000012345`.
  final String key;

  final TraiSuffix? suffix;

  @override
  String toString() => 'SenderInfo($kind, $key, $suffix)';
}

final RegExp _header = RegExp(r'^([A-Z]{2})-([A-Z0-9]{2,12})(?:-([PSTG]))?$');

/// `MyOp-S`: a suffix with no operator prefix.
final RegExp _bareWithSuffix = RegExp(r'^([A-Z0-9]{2,12})-([PSTG])$');
final RegExp _phoneChars = RegExp(r'[\s\-().]');
final RegExp _digits = RegExp(r'^\+?\d+$');
final RegExp _nonAlnum = RegExp('[^A-Z0-9]');
final RegExp _anyAlnum = RegExp('[A-Za-z0-9]');

/// The key for an empty or unreadable address, so such messages never share a
/// key with a real sender.
const String unknownKey = '?UNKNOWN';

/// Parses the address an SMS came from.
SenderInfo parseSender(String address) {
  final trimmed = address.trim();
  if (!_anyAlnum.hasMatch(trimmed)) {
    return const SenderInfo(kind: SenderKind.header, key: unknownKey);
  }

  final compact = trimmed.replaceAll(_phoneChars, '');
  if (_digits.hasMatch(compact)) {
    final digits = compact.replaceAll('+', '');
    if (digits.length >= 10) {
      return SenderInfo(
        kind: SenderKind.phone,
        key: digits.substring(digits.length - 10),
      );
    }
    return SenderInfo(kind: SenderKind.shortCode, key: digits);
  }

  final upper = trimmed.toUpperCase();
  final match = _header.firstMatch(upper);
  if (match != null) {
    return SenderInfo(
      kind: SenderKind.header,
      key: match.group(2)!,
      suffix: _suffix(match.group(3)),
    );
  }

  final bare = _bareWithSuffix.firstMatch(upper);
  if (bare != null) {
    return SenderInfo(
      kind: SenderKind.header,
      key: bare.group(1)!,
      suffix: _suffix(bare.group(2)),
    );
  }

  final key = upper.replaceAll(_nonAlnum, '');
  return SenderInfo(
    kind: SenderKind.header,
    key: key.isEmpty ? unknownKey : key,
  );
}

TraiSuffix? _suffix(String? letter) => switch (letter) {
  'P' => TraiSuffix.p,
  'S' => TraiSuffix.s,
  'T' => TraiSuffix.t,
  'G' => TraiSuffix.g,
  _ => null,
};
