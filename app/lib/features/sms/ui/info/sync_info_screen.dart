import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/sms_backup.dart';
import '../../data/sms_repository.dart';
import '../app_name.dart';
import '../inbox/inbox_tabs.dart';
import '../../../../shell/backup.dart';
import '../../../../shell/format.dart';
import '../../../../shell/look/parts.dart';
import '../../../../shell/look/when.dart' as times;
import 'old_otps_screen.dart';
import 'sms_backup_work.dart';

/// Storage: the old OTPs and how long they stay, then how
/// many messages are here, when the phone was last read, the space used.
class SyncInfoScreen extends StatefulWidget {
  const SyncInfoScreen({
    super.key,
    required this.repository,
    this.files = const PhoneBackupFiles(),
  });

  final SmsRepository repository;

  /// Android's file screens (tests pass their own).
  final BackupFiles files;

  @override
  State<SyncInfoScreen> createState() => _SyncInfoScreenState();
}

class _SyncInfoScreenState extends State<SyncInfoScreen> {
  late Future<SyncInfo> _info = widget.repository.syncInfo();
  late final _backup = SmsBackupWork(
    SmsBackup(widget.repository),
    widget.files,
  );

  /// Reads the numbers again — no sync.
  void _reload() {
    if (!mounted) return;
    final next = widget.repository.syncInfo();
    setState(() {
      _info = next;
    });
    _loadDefault();
    _loadOtps();
  }

  /// Refresh: a real sync with the phone first. The numbers follow via
  /// [_onSynced].
  bool _syncing = false;

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      await widget.repository.sync();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read new messages from the phone'),
          ),
        );
      }
      _reload();
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  /// Any sync that finished — Refresh, Sift SMS back in front, a new SMS.
  void _onSynced() => _reload();

  /// Old OTPs: how many, whether the daily clear is on, whether
  /// you have looked at the list yet, and after how many days an OTP
  /// counts as old. Null until read.
  ({int count, bool daily, bool reviewed, int days})? _otps;

  Future<void> _loadOtps() async {
    try {
      final r = widget.repository;
      final otps = (
        count: (await r.oldOtps()).length,
        daily: await r.otpClearDaily(),
        reviewed: await r.otpsReviewed(),
        days: await r.otpMaxAgeDays(),
      );
      if (mounted) setState(() => _otps = otps);
    } on Object {
      // leave the rows out
    }
  }

  Future<void> _reviewOtps() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OldOtpsScreen(repository: widget.repository),
      ),
    );
    // A clear changed the counts at the top too (seen on a phone).
    _reload();
  }

  /// "Keep OTPs for": a number of days, 1–365.
  Future<void> _editDays(int current, {required bool daily}) async {
    final days = await showDialog<int>(
      context: context,
      builder: (_) => _DaysDialog(current: current, daily: daily),
    );
    if (days == null || days == current) return;
    try {
      await widget.repository.setOtpMaxAgeDays(days);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save the number of days')),
        );
      }
    }
    await _loadOtps();
  }

  Future<void> _setDaily(bool on) async {
    await widget.repository.setOtpClearDaily(on);
    await _loadOtps();
  }

  /// While the first read runs, the screen says so; when it ends, the
  /// numbers are read again.
  late final _progress = widget.repository.progress;
  late bool _reading = _progress.value != null;

  @override
  void initState() {
    super.initState();
    _progress.addListener(_onProgress);
    widget.repository.synced.addListener(_onSynced);
    _loadDefault();
    _loadBuild();
    _loadOtps();
  }

  @override
  void dispose() {
    _progress.removeListener(_onProgress);
    widget.repository.synced.removeListener(_onSynced);
    super.dispose();
  }

  void _onProgress() {
    final reading = _progress.value != null;
    if (reading == _reading) {
      if (reading) setState(() {}); // the count moved
      return;
    }
    _reading = reading;
    if (reading) {
      setState(() {});
    } else {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _syncing ? null : _syncNow,
          ),
        ],
      ),
      body: FutureBuilder<SyncInfo>(
        future: _info,
        builder: (context, snap) {
          if (snap.hasError) {
            return const EmptyPage(
              EmptyCard(
                icon: Icons.storage_outlined,
                title: 'Can’t read $siftSms’s storage',
              ),
            );
          }
          final info = snap.data;
          if (info == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 16),
            children: _rows(info),
          );
        },
      ),
    );
  }

  /// Which app handles SMS; null when unknown / no phone.
  bool? _isDefault;

  /// Which build this is, by its number.
  int? _build;

  Future<void> _loadBuild() async {
    try {
      final build = await widget.repository.app?.buildNumber();
      if (mounted) setState(() => _build = build);
    } on Object {
      // leave the row out
    }
  }

  Future<void> _loadDefault() async {
    final app = widget.repository.app;
    if (app == null) return;
    try {
      final yes = await app.isDefault();
      if (mounted) setState(() => _isDefault = yes);
    } on Object {
      // leave the row out
    }
  }

  List<Widget> _rows(SyncInfo info) {
    final otps = _otpRows();
    final reading = _progress.value;
    final lastAt = info.lastSyncAt;
    return [
      if (otps.isNotEmpty) ...[
        const GroupLabel('Old OTPs', top: true),
        WhiteCard(children: otps),
      ],
      GroupLabel('Messages', top: otps.isEmpty),
      WhiteCard(
        children: [
          SetRow(
            // Inbox and sent, as the tabs show them.
            title: '${formatCount(info.total)} messages here',
            line: [
              for (final tab in InboxTab.values)
                if (tab.category case final c?)
                  '${tab.label} ${formatCount(info.byCategory[c] ?? 0)}',
            ].join(' · '),
          ),
          SetRow(
            title: 'Last read from the phone',
            line: reading != null
                ? 'Reading ${formatCount(reading.$1)} of '
                      '${formatCount(reading.$2)}…'
                : lastAt == null
                ? 'Not yet'
                : '${times.day(lastAt)}, ${times.clock(lastAt)}',
          ),
          SetRow(title: 'Space used', line: formatBytes(info.sizeBytes)),
          if (_isDefault case final yes?)
            SetRow(
              title: 'SMS app',
              line: yes
                  ? '$siftSms. Tap to choose another app.'
                  : 'Another app. Tap to choose $siftSms.',
              onTap: () => widget.repository.app?.openDefaultAppsSettings(),
            ),
          if (_build case final build?)
            SetRow(title: 'Version', line: '$siftSms $build'),
        ],
      ),
      const GroupLabel('Backup'),
      BackupCard(work: _backup, files: widget.files, onRestored: _reload),
    ];
  }

  /// Old OTPs: only the phone's SMS app may delete.
  List<Widget> _otpRows() {
    final otps = _otps;
    if (otps == null || _isDefault == null) return const [];
    if (_isDefault == false) {
      return const [
        SetRow(
          title: 'Old OTPs',
          line: '$siftSms can clear them while it is your SMS app.',
        ),
      ];
    }
    final n = otps.count;
    final ready = otps.reviewed || otps.daily;
    return [
      SetRow(
        key: const ValueKey('otp-days'),
        title: 'Keep OTPs for',
        trailing: RowValue(daysLabel(otps.days)),
        onTap: () => _editDays(otps.days, daily: otps.daily),
      ),
      SetRow(
        key: const ValueKey('otp-daily'),
        title: 'Clear them every day',
        line: otps.daily
            ? 'On: cleared when $siftSms opens. Starred ones stay.'
            : ready
            ? 'Off: old OTPs stay till you clear them'
            : 'Look at the old OTPs below first',
        trailing: Switch(
          value: otps.daily,
          onChanged: ready ? _setDaily : null,
        ),
        // Grey: the list it waits for.
        onTap: ready ? () => _setDaily(!otps.daily) : _reviewOtps,
      ),
      SetRow(
        key: const ValueKey('old-otps'),
        title: 'Old OTPs',
        line: _capital(olderThanDays(otps.days)),
        trailing: RowValue(n == 0 ? 'None' : otpsLabel(n)),
        onTap: _reviewOtps,
      ),
    ];
  }
}

String _capital(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// 214 → "214 OTPs", 1 → "1 OTP".
String otpsLabel(int n) => n == 1 ? '1 OTP' : '${formatCount(n)} OTPs';

/// 15 → "15 days", 1 → "1 day".
String daysLabel(int days) => days == 1 ? '1 day' : '$days days';

/// "older than a day" / "older than 15 days".
String olderThanDays(int days) =>
    days == 1 ? 'older than a day' : 'older than $days days';

/// The number of days for "Keep OTPs for": digits only, 1–365.
class _DaysDialog extends StatefulWidget {
  const _DaysDialog({required this.current, required this.daily});

  final int current;

  /// They are cleared every day; fewer days turn that off
  /// ([SmsRepository.setOtpMaxAgeDays]).
  final bool daily;

  @override
  State<_DaysDialog> createState() => _DaysDialogState();
}

class _DaysDialogState extends State<_DaysDialog> {
  late final _text = TextEditingController(text: '${widget.current}');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final days = int.tryParse(_text.text.trim());
    if (days == null ||
        days < SmsRepository.otpDaysMin ||
        days > SmsRepository.otpDaysMax) {
      setState(() => _error = 'A number from 1 to 365');
      return;
    }
    Navigator.of(context).pop(days);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Keep OTPs for'),
    content: TextField(
      key: const ValueKey('otp-days-field'),
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 3,
      decoration: InputDecoration(
        suffixText: 'days',
        errorText: _error,
        helperText: widget.daily
            ? 'Fewer days turn off the daily clearing. Look at the old OTPs, '
                  'then turn it on again.'
            : 'Older OTPs are listed under Old OTPs',
        helperMaxLines: 5,
      ),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      TextButton(
        key: const ValueKey('otp-days-save'),
        onPressed: _save,
        child: const Text('Save'),
      ),
    ],
  );
}

/// 5 242 880 → "5.0 MB"; under a megabyte in kB.
String formatBytes(int bytes) {
  const mb = 1024 * 1024;
  if (bytes < mb) return '${(bytes / 1024).ceil()} kB';
  return '${(bytes / mb).toStringAsFixed(1)} MB';
}
