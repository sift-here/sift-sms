/// 12345 → "12,345".
String formatCount(int n) {
  final s = n.abs().toString();
  final out = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write(',');
    out.write(s[i]);
  }
  return out.toString();
}

/// "1 offer", "1,204 offers".
String countOf(int n, String one, [String? many]) =>
    '${formatCount(n)} ${n == 1 ? one : many ?? '${one}s'}';
