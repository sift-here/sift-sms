const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Times, as people say them: "11:08 AM", "Yesterday",
/// "Sat 9 Jan", "Mon 17 Mar 2025".
String clock(int epochMs) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochMs);
  return clockOfMinutes(t.hour * 60 + t.minute);
}

/// A time of day in minutes: 1380 → "11:00 PM".
String clockOfMinutes(int minutes) {
  final (h, m) = (minutes ~/ 60, minutes % 60);
  return '${h % 12 == 0 ? 12 : h % 12}:${m.toString().padLeft(2, '0')} '
      '${h < 12 ? 'AM' : 'PM'}';
}

/// "Today", "Yesterday", "Sat 9 Jan" this year, "Mon 17 Mar 2025" before.
String day(int epochMs, {DateTime? now}) {
  final t = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final n = now ?? DateTime.now();
  // As UTC dates: a local-midnight difference is 23 h across a daylight-saving
  // change, which `inDays` would round down.
  final ago = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  if (ago == 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  final label = '${_days[t.weekday - 1]} ${t.day} ${_months[t.month - 1]}';
  return t.year == n.year ? label : '$label ${t.year}';
}

/// A row's time: the clock today, the [day] before.
String when(int epochMs, {DateTime? now}) {
  final label = day(epochMs, now: now);
  return label == 'Today' ? clock(epochMs) : label;
}

/// In a sentence: "today, 9:40 PM", "yesterday, 9:40 PM", "on
/// Sat 9 Jan, 9:40 PM".
String madeOn(int epochMs, DateTime now) {
  final label = day(epochMs, now: now);
  final name = label == 'Today' || label == 'Yesterday'
      ? label.toLowerCase()
      : 'on $label';
  return '$name, ${clock(epochMs)}';
}

/// Midnight this morning, on the phone's clock.
int startOfToday([DateTime? now]) {
  final n = now ?? DateTime.now();
  return DateTime(n.year, n.month, n.day).millisecondsSinceEpoch;
}
