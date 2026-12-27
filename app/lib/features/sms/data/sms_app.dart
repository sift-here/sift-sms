import 'package:permission_handler/permission_handler.dart';

import '../../../core/sms/sms_api.g.dart';
import '../../../shell/own_notifications.dart' as own;
import 'sms_permissions.dart';

export '../../../core/sms/sms_api.g.dart'
    show DeliveryState, SimCard, SmsNotifState;

/// Ids of the two notification channels a new message rings on; the same
/// strings as `SmsChannels` in Kotlin.
const messagesChannelId = 'messages';
const codesChannelId = 'otp';

/// Whether a new message can ring: Sift SMS's notifications and the Messages
/// and OTPs channels are all on.
bool ringsOn(SmsNotifState n) => n.appAllowed && n.messagesOn && n.codesOn;

/// The one fix for quiet messages, shared by the Permissions screen and the
/// inbox card: ask for Sift SMS's notifications where Android has a
/// dialog (13+), else open Sift SMS's notification page; one channel off opens
/// that channel's page, both off opens the page that lists them all.
Future<void> turnOnRinging(
  SmsNotifState n,
  SmsApp app,
  SmsPermissions permissions,
) async {
  if (!n.appAllowed) {
    if (n.canAsk) {
      await permissions.allowNotifications(
        openSettings: app.openNotificationSettings,
      );
    } else {
      await app.openNotificationSettings();
    }
  } else if (!n.messagesOn && !n.codesOn) {
    await app.openNotificationSettings();
  } else if (!n.messagesOn) {
    await app.openChannelSettings(messagesChannelId);
  } else if (!n.codesOn) {
    await app.openChannelSettings(codesChannelId);
  }
}

/// A message in the phone's store: id and date, because ids are reused.
typedef MessageKey = ({int id, int date});

/// Sift SMS as the phone's SMS app: the role, SIMs, sending,
/// read state, delivery times. An interface so tests can fake the phone.
abstract class SmsApp {
  Future<bool> isDefault();

  /// Android's prompt; true when Sift SMS is now the SMS app.
  Future<bool> requestDefault();

  Future<void> openDefaultAppsSettings();

  /// Whether Sift SMS's notifications, its Messages channel and its OTPs
  /// channel are on.
  Future<SmsNotifState> notificationState();

  /// Android's settings page for one channel ([messagesChannelId] or
  /// [codesChannelId]); Sift SMS's notification page when it doesn't exist yet.
  Future<void> openChannelSettings(String channelId);

  /// Android's page for all of Sift SMS's notifications.
  Future<void> openNotificationSettings();

  /// Asks for what being the SMS app needs beyond the role (SIM list,
  /// notifications) — also when Sift SMS was made default from Settings.
  Future<void> ensurePermissions();

  /// Active SIMs; empty without phone permission or SIM.
  Future<List<SimCard>> sims();

  /// This build's number, to tell one build from another.
  Future<int> buildNumber();

  /// The phone's default SMS SIM, or null.
  Future<int?> defaultSubId();

  /// Stores the message as sending and sends it; returns its store id.
  Future<int> send(String address, String body, {int? subId});

  Future<void> resend(int id);

  /// Marks received messages read on the phone (0 when not default).
  Future<int> markRead(List<int> ids);

  Future<List<DeliveryState>> deliveryStates(List<int> ids);

  /// Received messages that arrived as flash SMS; some may be
  /// gone from the store, so callers match id and date.
  Future<List<MessageKey>> flashKeys();

  /// Sent and delivered times, and flash marks, from a backup; one
  /// already here stays as it is.
  Future<void> restoreLogs(
    List<DeliveryState> delivery,
    List<MessageKey> flash,
  );

  /// Deletes from the phone's store; how many went (0 when not default).
  Future<int> deleteMessages(List<MessageKey> keys);

  /// The dialer with [number] filled in; nothing is dialled.
  Future<void> openDialer(String number);

  /// Android's add-contact screen with [number].
  Future<void> addContact(String number);
}

/// The real phone, through the Pigeon bridge.
class PigeonSmsApp implements SmsApp {
  PigeonSmsApp([SmsAppApi? api]) : _api = api ?? SmsAppApi();

  final SmsAppApi _api;

  @override
  Future<bool> isDefault() => _api.isDefaultSmsApp();

  @override
  Future<bool> requestDefault() async {
    final ok = await _api.requestDefaultSmsApp();
    if (ok) await ensurePermissions();
    return ok;
  }

  @override
  Future<void> ensurePermissions() async {
    // The role brings the SMS permissions; SIM choice and
    // notifications need their own. Already granted: no dialog.
    final asked = await [Permission.phone, Permission.notification].request();
    // A "Don't allow" here counts as the first ask, so the next
    // refusal (Android's own second chance) goes on to the settings.
    if (asked[Permission.notification]?.isGranted == false) {
      own.noteOwnNotificationsAsked();
    }
  }

  @override
  Future<void> openDefaultAppsSettings() => _api.openDefaultAppsSettings();

  @override
  Future<SmsNotifState> notificationState() => _api.notificationState();

  @override
  Future<void> openChannelSettings(String channelId) =>
      _api.openChannelSettings(channelId);

  @override
  Future<void> openNotificationSettings() => _api.openNotificationSettings();

  @override
  Future<List<SimCard>> sims() => _api.listSims();

  @override
  Future<int> buildNumber() => _api.buildNumber();

  @override
  Future<int?> defaultSubId() => _api.defaultSmsSubId();

  @override
  Future<int> send(String address, String body, {int? subId}) =>
      _api.sendSms(address, body, subId);

  @override
  Future<void> resend(int id) => _api.resendSms(id);

  @override
  Future<int> markRead(List<int> ids) => _api.markRead(ids);

  @override
  Future<List<DeliveryState>> deliveryStates(List<int> ids) =>
      _api.deliveryStates(ids);

  @override
  Future<List<MessageKey>> flashKeys() async => [
    for (final r in await _api.flashMessages()) (id: r.id, date: r.date),
  ];

  @override
  Future<void> restoreLogs(
    List<DeliveryState> delivery,
    List<MessageKey> flash,
  ) => _api.restoreLogs(delivery, [
    for (final k in flash) MessageRef(id: k.id, date: k.date),
  ]);

  @override
  Future<void> openDialer(String number) => _api.openDialer(number);

  @override
  Future<void> addContact(String number) => _api.addContact(number);

  @override
  Future<int> deleteMessages(List<MessageKey> keys) => _api.deleteMessages([
    for (final k in keys) MessageRef(id: k.id, date: k.date),
  ]);
}

/// A number that can be texted back: digits, maybe a leading +, spaces,
/// dashes or brackets. A business header (AX-HDFCBK-T) can't be.
bool canReply(String address) =>
    RegExp(r'^\+?[0-9][0-9 ()-]{4,}$').hasMatch(address.trim());
