import 'dart:io';

import '../../../../shell/backup.dart';
import '../../../../shell/format.dart';
import '../../../../shell/look/when.dart';
import '../../data/sms_backup.dart';
import '../app_name.dart';

/// Stars, moved senders and the like, in one file; the messages stay
/// the phone's.
class SmsBackupWork implements BackupWork {
  SmsBackupWork(this.backup, this.files);

  final SmsBackup backup;
  final BackupFiles files;

  @override
  String get appName => siftSms;

  @override
  String get backUpLine =>
      'Stars, moved senders and what you have read, in one file. Your '
      'messages stay on the phone, not in the file.';

  @override
  String get restoreLine => 'Adds a backup to what is here';

  static String _holds(SmsBackupCounts c) =>
      '${countOf(c.stars, 'starred message')} and '
      '${countOf(c.moved, 'moved sender')}';

  @override
  Future<BackupMade> make() async {
    final file = File('${await files.dir()}/backup.json');
    final counts = await backup.make(file);
    return (
      path: file.path,
      name: backupName('sift-sms', 'json', backup.repository.now()),
      type: 'application/json',
      said: (name) =>
          '${_holds(counts)} are in $name, with what you have read.\n\n'
          'Your messages are not in the file: they stay on the phone. '
          'Phone numbers are, so keep it safe.',
    );
  }

  @override
  Future<String> read(String path) async {
    final b = await backup.read(File(path));
    return 'Made ${madeOn(b.madeAt.millisecondsSinceEpoch, backup.repository.now())}, '
        'with ${_holds(b.counts)}.\n\n'
        'They are added to what is here. A sender moved in both goes to the '
        'tab in the backup.';
  }

  @override
  Future<String> restore() async {
    final r = await backup.restore();
    return [
      '${_holds(r.back)} are here now.',
      if (r.missing > 0)
        '${countOf(r.missing, 'starred message')} '
            '${r.missing == 1 ? 'is' : 'are'} not on this phone.',
      if (r.daily)
        'Old OTPs were cleared every day there. Here that stays off until you '
            'turn it on.',
    ].join('\n\n');
  }

  @override
  Future<void> drop() {
    backup.drop();
    return files.clean();
  }
}
