import 'package:permission_handler/permission_handler.dart';

import '../../../shell/own_notifications.dart' as own;

enum Access { granted, denied, permanentlyDenied }

/// SMS access is required; contacts are optional (without them every phone
/// number is treated as "not a contact"). Phone (the SIM list) and Sift SMS's
/// own notifications are what the Permissions screen can also ask for.
abstract class SmsPermissions {
  Future<Access> smsStatus();
  Future<Access> requestSms();
  Future<bool> contactsGranted();
  Future<bool> requestContacts();
  Future<bool> phoneGranted();
  Future<bool> requestPhone();

  /// Asks for Sift SMS's own notifications once, then opens Android's
  /// settings; [openSettings] is the page a
  /// refusal goes to (App info by default).
  Future<void> allowNotifications({Future<void> Function()? openSettings});
  Future<void> openSettings();
}

class DeviceSmsPermissions implements SmsPermissions {
  const DeviceSmsPermissions();

  @override
  Future<Access> smsStatus() async => _map(await Permission.sms.status);

  @override
  Future<Access> requestSms() async => _map(await Permission.sms.request());

  @override
  Future<bool> contactsGranted() => Permission.contacts.isGranted;

  @override
  Future<bool> requestContacts() async =>
      (await Permission.contacts.request()).isGranted;

  @override
  Future<bool> phoneGranted() => Permission.phone.isGranted;

  @override
  Future<bool> requestPhone() async =>
      (await Permission.phone.request()).isGranted;

  @override
  Future<void> allowNotifications({Future<void> Function()? openSettings}) =>
      own.allowOwnNotifications(openSettings: openSettings);

  @override
  Future<void> openSettings() => openAppSettings();

  static Access _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return Access.granted;
    if (s.isPermanentlyDenied || s.isRestricted) {
      return Access.permanentlyDenied;
    }
    return Access.denied;
  }
}
