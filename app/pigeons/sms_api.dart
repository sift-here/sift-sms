// Bridge between Dart and the Android SMS / contacts readers.
// Regenerate after editing:
//   dart run pigeon --input pigeons/sms_api.dart
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/sms/sms_api.g.dart',
    dartPackageName: 'sift',
    kotlinOut: 'android/app/src/main/kotlin/link/vjlabs/sift/sms/SmsApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'link.vjlabs.sift.sms'),
  ),
)
/// One row of the phone's SMS store (`content://sms`).
class SmsMessage {
  SmsMessage({
    required this.id,
    required this.threadId,
    required this.address,
    required this.body,
    required this.date,
    required this.type,
    required this.read,
    this.subId,
    this.dateSent,
  });

  /// Provider `_id`. A key, not a safe high-water mark: the provider has no
  /// AUTOINCREMENT, so deleting the newest row lets its id be reused, and
  /// in-place updates (read, sent/failed) keep the id. The sync sorts that out.
  int id;
  int threadId;

  /// Sender or recipient address; empty when the provider has none.
  String address;
  String body;

  /// Milliseconds since epoch.
  int date;

  /// 1 inbox, 2 sent, 3 draft, 4 outbox, 5 failed, 6 queued.
  int type;
  bool read;

  /// SIM subscription the message arrived on / was sent from (dual SIM);
  /// null when the provider has no `sub_id` column.
  int? subId;

  /// Sender's timestamp (ms), when the provider has `date_sent` and it is set
  /// (AOSP stores 0 for sent messages; that becomes null).
  int? dateSent;
}

class SmsPage {
  SmsPage({
    required this.messages,
    required this.lastId,
    required this.hasMore,
  });

  List<SmsMessage> messages;

  /// Highest `_id` in [messages], or the `afterId` asked for when empty.
  int lastId;
  bool hasMore;
}

/// What the sync compares — every row, no body.
class SmsIdState {
  SmsIdState({
    required this.id,
    required this.date,
    required this.read,
    required this.type,
  });

  int id;
  int date;
  bool read;
  int type;
}

class ContactNumber {
  ContactNumber({
    required this.number,
    required this.name,
    this.contactId,
    this.label,
    this.type,
  });

  String number;
  String name;

  /// The contact this number belongs to — numbers with the same id are one
  /// person.
  int? contactId;

  /// "Mobile", "Work", "Home" or the label you typed; null when unknown.
  String? label;

  /// Android's phone type (2 = mobile), whatever the phone's language.
  int? type;
}

@HostApi()
abstract class SmsHostApi {
  /// Messages with `_id > afterId`, ascending, at most [limit].
  @async
  SmsPage queryMessages(int afterId, int limit);

  @async
  int countMessages();

  /// Every phone number in the contacts, with its display name.
  @async
  List<ContactNumber> queryContactNumbers();

  /// `_id, date, read, type` of every row — cheap, no bodies.
  @async
  List<SmsIdState> queryIdStates();

  /// Full rows for these ids (call with at most 500 ids).
  @async
  List<SmsMessage> queryMessagesByIds(List<int> ids);
}

/// One active SIM.
class SimCard {
  SimCard({required this.subId, required this.slot, required this.label});

  /// Subscription id — what `sub_id` in the SMS store holds.
  int subId;

  /// 0-based slot index.
  int slot;

  /// Carrier or user-given name, e.g. "Jio".
  String label;
}

/// When a message Sift SMS sent went out and was delivered.
class DeliveryState {
  DeliveryState({
    required this.id,
    required this.date,
    this.sentAt,
    this.deliveredAt,
    required this.failed,
  });

  /// Store id and the message's date (ids are reused; match both).
  int id;
  int date;
  int? sentAt;
  int? deliveredAt;
  bool failed;
}

/// A message in the phone's store: its id **and** date, because the store
/// reuses ids.
class MessageRef {
  MessageRef({required this.id, required this.date});

  int id;
  int date;
}

/// Whether Sift SMS's message notifications can ring: the app-wide
/// switch and the two channels a new message can ring on.
class SmsNotifState {
  SmsNotifState({
    required this.appAllowed,
    required this.messagesOn,
    required this.codesOn,
    required this.canAsk,
  });

  /// Android's switch for all of Sift SMS's notifications.
  bool appAllowed;

  /// The Messages channel isn't turned off. A channel not created yet counts
  /// as on: nothing can have turned it off.
  bool messagesOn;

  /// The OTPs channel isn't turned off (same rule).
  bool codesOn;

  /// Android 13 or later: Sift SMS may ask for its notifications in a dialog.
  /// Before 13 there is no dialog; only Android's settings turn them on.
  bool canAsk;
}

/// Being the phone's SMS app, and the writes only that app may make.
@HostApi()
abstract class SmsAppApi {
  /// Whether Sift SMS holds the default-SMS role.
  bool isDefaultSmsApp();

  /// Shows Android's "make Sift SMS your SMS app" prompt; true when it now is.
  @async
  bool requestDefaultSmsApp();

  /// Android's Default apps screen — to switch back.
  void openDefaultAppsSettings();

  /// Whether Sift SMS's notifications and its Messages and OTPs
  /// channels are on.
  SmsNotifState notificationState();

  /// Android's settings page for the channel [channelId], or for Sift SMS's
  /// notifications when that channel doesn't exist yet.
  void openChannelSettings(String channelId);

  /// Android's page for all of Sift SMS's notifications (the switch and every
  /// channel); App info where a phone has no such page.
  void openNotificationSettings();

  /// This build's number, as Android has it: it goes up with every
  /// build.
  int buildNumber();

  /// Active SIMs; empty without READ_PHONE_STATE or with no SIM.
  List<SimCard> listSims();

  /// The phone's default SIM for SMS, or null when it asks each time.
  int? defaultSmsSubId();

  /// Writes the message to the store as "sending" and sends it on [subId]
  /// (null: the default SIM). Returns its store id; the row turns sent or
  /// failed later. Throws when Sift SMS isn't the SMS app.
  @async
  int sendSms(String address, String body, int? subId);

  /// Sends a failed message again (same row).
  @async
  void resendSms(int id);

  /// Marks these received messages read on the phone; returns how many
  /// changed (0 when Sift SMS isn't the SMS app).
  @async
  int markRead(List<int> ids);

  /// Deletes these messages from the phone's store — only rows whose id and
  /// date both match. Returns how many went (0 when Sift SMS isn't the SMS
  /// app).
  @async
  int deleteMessages(List<MessageRef> refs);

  /// Sent / delivered times of messages Sift SMS sent (for the ticks).
  @async
  List<DeliveryState> deliveryStates(List<int> ids);

  /// Every received message Sift SMS recorded as a flash SMS (class 0). Some
  /// may be gone from the store: match id and date.
  @async
  List<MessageRef> flashMessages();

  /// Sent / delivered times and flash marks from a backup. A message
  /// already known here keeps its own.
  @async
  void restoreLogs(List<DeliveryState> delivery, List<MessageRef> flash);

  /// The phone's dialer with [number] filled in — nothing is dialled.
  void openDialer(String number);

  /// Android's add-contact screen with [number] filled in.
  void addContact(String number);
}

/// Android → Dart: the SMS store changed (debounced ~500 ms). Only fires while
/// the app's process is alive; there is no background sync.
@FlutterApi()
abstract class SmsChangeApi {
  void onSmsChanged();
}
