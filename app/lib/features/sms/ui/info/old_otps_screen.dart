import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../../data/sms_repository.dart';
import '../app_name.dart';
import '../delete_undo.dart';
import '../inbox/message_tile.dart';
import '../../../../shell/format.dart';
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';
import 'sync_info_screen.dart' show olderThanDays, otpsLabel;

/// The OTPs "clear old OTPs" would delete now: received,
/// with a code Sift SMS found, older than the days you set, never
/// starred. "Clear 214 OTPs" deletes them with the usual Undo window.
class OldOtpsScreen extends StatefulWidget {
  const OldOtpsScreen({super.key, required this.repository});

  final SmsRepository repository;

  @override
  State<OldOtpsScreen> createState() => _OldOtpsScreenState();
}

class _OldOtpsScreenState extends State<OldOtpsScreen> {
  late final Future<List<MessageRow>> _rows = widget.repository.oldOtps();
  late final Future<int> _days = widget.repository.otpMaxAgeDays();
  int? _daysShown;
  bool _daily = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    // You have seen what would go: the daily switch may be turned on.
    widget.repository.markOtpsReviewed().catchError((Object _) {});
    _days
        .then((d) {
          if (mounted) setState(() => _daysShown = d);
        })
        .catchError((Object _) {});
    widget.repository
        .otpClearDaily()
        .then((on) {
          if (mounted) setState(() => _daily = on);
        })
        .catchError((Object _) {});
  }

  Future<void> _clear(List<MessageRow> rows) async {
    final n = rows.length;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Clear ${otpsLabel(n)}?'),
        content: const Text(
          'They are deleted from the phone. Starred messages are never '
          'cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('confirm-clear'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    deleteWithUndo(
      messenger: ScaffoldMessenger.of(context),
      repository: widget.repository,
      keys: [for (final m in rows) (id: m.id, date: m.date)],
      label: 'Cleared ${otpsLabel(n)}',
      hide: () => setState(() => _hidden = true),
      unhide: () {
        if (mounted) setState(() => _hidden = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Old OTPs')),
    body: FutureBuilder<List<MessageRow>>(
      future: _rows,
      builder: (context, snap) {
        if (snap.hasError) {
          return const EmptyPage(
            EmptyCard(icon: Icons.password, title: 'Can’t read the OTPs'),
          );
        }
        final rows = _hidden ? const <MessageRow>[] : snap.data;
        if (rows == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final older = olderThanDays(_daysShown ?? SmsRepository.otpDaysDefault);
        if (rows.isEmpty) {
          return EmptyPage(
            EmptyCard(icon: Icons.password, title: 'No OTPs $older'),
          );
        }
        final look = Look.of(context);
        final n = rows.length;
        return Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.only(top: 4, bottom: 16),
                itemCount: n + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return CardRow(
                      last: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SerifCount(
                              formatCount(n),
                              n == 1 ? 'old OTP' : 'old OTPs',
                            ),
                            Text(
                              '${older[0].toUpperCase()}${older.substring(1)}. '
                              '${_daily ? 'Cleared each day $siftSms opens.' : 'They stay until you clear them.'}',
                              style: TextStyle(color: look.ink2),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  final m = rows[i - 1];
                  return CardRow(
                    first: false,
                    last: i == n,
                    line: i > 1,
                    child: MessageTile(
                      key: ValueKey(('otp', m.id, m.date)),
                      row: m,
                    ),
                  );
                },
              ),
            ),
            Foot(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.star, size: 20, color: look.act),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Starred messages are never cleared.'),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('clear-otps'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 56),
                  ),
                  onPressed: () => _clear(rows),
                  child: Text('Clear ${otpsLabel(n)}'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}
