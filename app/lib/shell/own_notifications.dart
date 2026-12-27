import 'package:permission_handler/permission_handler.dart';

/// Asked once already this run: a second tap goes to Android's settings.
bool _askedOwnNotifications = false;

/// Sift SMS asked for its notifications some other way (right after it
/// becomes the SMS app), so the next "Allow" opens the settings instead of
/// asking again straight after a "Don't allow".
void noteOwnNotificationsAsked() => _askedOwnNotifications = true;

/// "Allow" for Sift SMS's own notifications: every screen that
/// offers it counts the same asks.
/// [openSettings] is where a refusal goes (App info by default).
Future<void> allowOwnNotifications({
  Future<void> Function()? openSettings,
}) async {
  final settings = openSettings ?? () async => openAppSettings();
  // Already given but still off (a blocked channel): only Android's settings
  // can change it.
  if (await Permission.notification.isGranted) {
    await settings();
    return;
  }
  final asked = _askedOwnNotifications;
  _askedOwnNotifications = true;
  final r = await Permission.notification.request();
  // A first "Don't allow" is respected; refused for good, or a
  // second tap (Android before 13 shows no dialog), goes to the settings.
  if (!r.isGranted && (r.isPermanentlyDenied || asked)) {
    await settings();
  }
}
