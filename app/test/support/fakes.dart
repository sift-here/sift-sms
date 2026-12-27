import 'dart:async';

import 'package:sift_sms/core/sms/sms_api.g.dart';
import 'package:sift_sms/features/sms/data/sms_app.dart';
import 'package:sift_sms/features/sms/data/sms_permissions.dart';
import 'package:sift_sms/features/sms/data/sms_source.dart';

SmsMessage sms(
  int id,
  String address,
  String body, {
  int? date,
  int type = 1,
  bool read = true,
  int? subId,
  int? dateSent,
}) => SmsMessage(
  id: id,
  threadId: id,
  address: address,
  body: body,
  date: date ?? DateTime(2026, 11, 20, 10, id % 60).millisecondsSinceEpoch,
  type: type,
  read: read,
  subId: subId,
  dateSent: dateSent,
);

/// A phone whose SMS store the test can change between syncs. Paging and
/// by-id reads follow the Kotlin reader's rules.
class FakePhone implements SmsSource {
  FakePhone(
    Iterable<SmsMessage> rows, {
    this.contacts = const {},
    this.pageSize = 1000,
    this.pageDelay = Duration.zero,
    this.failReads = 0,
    this.contactsThrow = false,
    this.failAfterPages,
  }) {
    for (final r in rows) {
      store[r.id] = r;
    }
  }

  final store = <int, SmsMessage>{};
  Map<String, String> contacts;
  final int pageSize;
  final Duration pageDelay;
  int failReads;
  bool contactsThrow;

  /// readAll throws after serving this many pages (once), like a kill mid-read.
  int? failAfterPages;

  int readAllCalls = 0;
  int pagesServed = 0;
  int idStateCalls = 0;
  final byIdCalls = <List<int>>[];
  final _changes = StreamController<void>.broadcast();

  void change() => _changes.add(null);

  List<SmsMessage> get _sorted =>
      store.values.toList()..sort((a, b) => a.id.compareTo(b.id));

  @override
  Stream<List<SmsMessage>> readAll({int pageSize = 500}) async* {
    readAllCalls++;
    final rows = _sorted;
    for (var i = 0; i < rows.length; i += this.pageSize) {
      if (failAfterPages case final n? when pagesServed >= n) {
        failAfterPages = null;
        throw StateError('read interrupted');
      }
      pagesServed++;
      yield rows.sublist(i, (i + this.pageSize).clamp(0, rows.length));
      await Future<void>.delayed(pageDelay);
    }
  }

  @override
  Future<int> count() async => store.length;

  @override
  Future<Map<String, String>> contactsByKey() async {
    if (contactsThrow) throw StateError('contacts failed');
    return contacts;
  }

  /// Saved numbers for New message; null = each [contacts] key as saved.
  Map<String, ContactPick>? picks;

  /// The contact book; null = each [contacts] entry, no person or
  /// label.
  List<ContactNumber>? book;

  @override
  Future<ContactBook> contactBook() async {
    if (contactsThrow) throw StateError('contacts failed');
    return ContactBook(
      book ??
          [
            for (final e in contacts.entries)
              ContactNumber(number: e.key, name: e.value),
          ],
    );
  }

  @override
  Future<Map<String, ContactPick>> contactPicks() async {
    if (contactsThrow) throw StateError('contacts failed');
    return picks ??
        {
          for (final e in contacts.entries)
            e.key: (name: e.value, number: e.key),
        };
  }

  @override
  Future<List<SmsIdState>> idStates() async {
    idStateCalls++;
    if (failReads > 0) {
      failReads--;
      throw StateError('read failed');
    }
    return [
      for (final r in _sorted)
        SmsIdState(id: r.id, date: r.date, read: r.read, type: r.type),
    ];
  }

  @override
  Future<List<SmsMessage>> messagesByIds(List<int> ids) async {
    byIdCalls.add(List.of(ids));
    return [for (final id in ids) ?store[id]];
  }

  @override
  Stream<void> get changes => _changes.stream;
}

class FakePermissions implements SmsPermissions {
  FakePermissions(
    this.sms, {
    this.afterRequest,
    this.contacts = false,
    this.duringRequest,
  });

  Access sms;
  final Access? afterRequest;
  bool contacts;

  /// Runs while the (fake) system dialog is up — e.g. an app resume.
  final void Function()? duringRequest;
  int settingsOpened = 0;
  int requests = 0;

  @override
  Future<Access> smsStatus() async => sms;

  @override
  Future<Access> requestSms() async {
    requests++;
    duringRequest?.call();
    return sms = afterRequest ?? sms;
  }

  @override
  Future<bool> contactsGranted() async => contacts;

  @override
  Future<bool> requestContacts() async {
    contactRequests++;
    return contacts;
  }

  /// Phone permission and the asks for it and for Sift SMS's own
  /// notifications; [failActions] makes the asks throw.
  bool phone = false;
  bool failActions = false;
  int contactRequests = 0;
  int phoneRequests = 0;
  int notificationAsks = 0;

  @override
  Future<bool> phoneGranted() async => phone;

  @override
  Future<bool> requestPhone() async {
    phoneRequests++;
    if (failActions) throw StateError('no');
    return phone;
  }

  /// Whether the last ask was given a settings page for a refusal.
  bool? askHadSettingsPage;

  @override
  Future<void> allowNotifications({
    Future<void> Function()? openSettings,
  }) async {
    notificationAsks++;
    askHadSettingsPage = openSettings != null;
    if (failActions) throw StateError('no');
  }

  @override
  Future<void> openSettings() async => settingsOpened++;
}

/// The phone side of being the SMS app, recorded instead of done.
/// With [phone], a send also lands in that phone's store, like the real one.
class FakeSmsApp implements SmsApp {
  FakeSmsApp({
    this.isDefaultApp = true,
    this.grant = true,
    this.simCards = const [],
    this.defaultSim,
    this.phone,
  });

  bool isDefaultApp;
  bool noBuildNumber = false;
  bool grant;
  List<SimCard> simCards;
  int? defaultSim;
  FakePhone? phone;
  int requests = 0;
  int settingsOpened = 0;
  final sent = <({String address, String body, int? subId})>[];

  /// Every delete asked for; with [phone], matching rows also go.
  final deleted = <List<MessageKey>>[];
  final resent = <int>[];
  final readIds = <int>[];

  /// Rounds to the phone those took.
  int readCalls = 0;
  var delivery = <DeliveryState>[];
  int _nextId = 1000;

  @override
  Future<bool> isDefault() async => isDefaultApp;

  @override
  Future<bool> requestDefault() async {
    requests++;
    return isDefaultApp = grant;
  }

  @override
  Future<void> openDefaultAppsSettings() async {
    settingsOpened++;
    if (failActions) throw StateError('no');
  }

  /// What the phone reports about Sift SMS's notifications; every
  /// channel opened is recorded. [failActions] makes the opens throw;
  /// [failNotificationState] makes the read throw.
  SmsNotifState notifState = SmsNotifState(
    appAllowed: true,
    messagesOn: true,
    codesOn: true,
    canAsk: true,
  );
  bool failActions = false;
  bool failNotificationState = false;
  final channelsOpened = <String>[];

  /// Times Sift SMS's whole notification page was opened.
  int notificationPagesOpened = 0;

  @override
  Future<void> openNotificationSettings() async {
    notificationPagesOpened++;
    if (failActions) throw StateError('no');
  }

  @override
  Future<SmsNotifState> notificationState() async {
    if (failNotificationState) throw StateError('no');
    return notifState;
  }

  @override
  Future<void> openChannelSettings(String channelId) async {
    channelsOpened.add(channelId);
    if (failActions) throw StateError('no');
  }

  int permissionAsks = 0;

  @override
  Future<void> ensurePermissions() async => permissionAsks++;

  @override
  Future<List<SimCard>> sims() async => simCards;

  @override
  Future<int> buildNumber() async =>
      noBuildNumber ? throw StateError('no such app') : 2006;

  @override
  Future<int?> defaultSubId() async => defaultSim;

  @override
  Future<int> send(String address, String body, {int? subId}) async {
    sent.add((address: address, body: body, subId: subId));
    final id = _nextId++;
    if (phone case final p?) {
      p.store[id] = sms(id, address, body, type: 2, subId: subId);
      p.change();
    }
    return id;
  }

  @override
  Future<void> resend(int id) async {
    resent.add(id);
    if (failResend) throw StateError('no radio');
  }

  bool failResend = false;

  /// Numbers handed to the dialer / add-contact screen.
  final dialed = <String>[];
  final addedContacts = <String>[];

  @override
  Future<void> openDialer(String number) async => dialed.add(number);

  @override
  Future<void> addContact(String number) async => addedContacts.add(number);

  @override
  Future<int> deleteMessages(List<MessageKey> keys) async {
    if (!isDefaultApp) return 0;
    deleted.add(List.of(keys));
    final phone = this.phone;
    if (phone == null) return keys.length;
    var gone = 0;
    for (final k in keys) {
      if (phone.store[k.id]?.date == k.date) {
        phone.store.remove(k.id);
        gone++;
      }
    }
    return gone;
  }

  @override
  Future<int> markRead(List<int> ids) async {
    readCalls++;
    readIds.addAll(ids);
    return ids.length;
  }

  @override
  Future<List<DeliveryState>> deliveryStates(List<int> ids) async => [
    for (final d in delivery)
      if (ids.contains(d.id)) d,
  ];

  /// Messages recorded as flash SMS.
  final flash = <MessageKey>[];

  @override
  Future<List<MessageKey>> flashKeys() async => List.of(flash);

  /// As the phone does it, one already here stays as it is.
  @override
  Future<void> restoreLogs(
    List<DeliveryState> delivery,
    List<MessageKey> flash,
  ) async {
    for (final d in delivery) {
      if (this.delivery.every((h) => h.id != d.id || h.date != d.date)) {
        this.delivery.add(d);
      }
    }
    for (final k in flash) {
      if (!this.flash.contains(k)) this.flash.add(k);
    }
  }
}
