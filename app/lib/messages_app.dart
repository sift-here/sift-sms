import 'package:flutter/material.dart';

import 'features/sms/data/db.dart';
import 'features/sms/data/sms_app.dart';
import 'features/sms/data/sms_permissions.dart';
import 'features/sms/data/sms_repository.dart';
import 'features/sms/data/sms_source.dart';
import 'features/sms/ui/compose/compose_screen.dart';
import 'features/sms/ui/inbox/inbox_screen.dart';
import 'shell/backup.dart';
import 'shell/launch_targets.dart';
import 'shell/module_app.dart';

/// The SMS dependencies; tests pass fakes.
typedef SmsDeps = ({SmsRepository repository, SmsPermissions permissions});

/// One database and one repository for the whole app, made on first use.
final SmsRepository _deviceRepository = SmsRepository(
  SiftDb.onDevice(),
  PigeonSmsSource(),
  contactsAllowed: const DeviceSmsPermissions().contactsGranted,
  app: PigeonSmsApp(),
);

SmsDeps deviceSmsDeps() =>
    (repository: _deviceRepository, permissions: const DeviceSmsPermissions());

/// Sift SMS: opens on the inbox. A message notification brings the
/// inbox back to the front; an `sms:` link from another app opens the
/// new-message screen on top of it.
class MessagesApp extends StatelessWidget {
  const MessagesApp({super.key, this.smsDeps = deviceSmsDeps, this.launch});

  final SmsDeps Function() smsDeps;

  /// Targets from Android; null means the Android channel.
  final LaunchTargets? launch;

  @override
  Widget build(BuildContext context) {
    return ModuleApp(
      title: 'Sift SMS',
      launch: launch,
      home: (_) {
        final deps = smsDeps();
        return InboxScreen(
          repository: deps.repository,
          permissions: deps.permissions,
        );
      },
      onTarget: _open,
    );
  }

  void _open(NavigatorState nav, String target) {
    final compose = LaunchTargets.parseCompose(target);
    if (target != LaunchTargets.sms && compose == null) return;
    // Down to the plain inbox: picked chats are let go too, so the
    // next tap opens the new message's chat instead of ticking it.
    nav.popUntil(
      (r) => (r.isFirst && !r.willHandlePopInternally) || BackupCard.isBusy(r),
    );
    if (compose != null) {
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) => ComposeScreen(
            repository: smsDeps().repository,
            to: compose.to,
            body: compose.body,
          ),
        ),
      );
    }
  }
}
