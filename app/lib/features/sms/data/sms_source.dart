import 'dart:async';

import 'package:sms_classifier/sms_classifier.dart';

import '../../../core/sms/sms_api.g.dart';

/// Where Sift SMS reads SMS and contacts from. The real one talks to Android;
/// tests use a fake. Bridge types stay inside `data/` — the UI sees `Message`
/// rows from the database.
abstract class SmsSource {
  /// Every message, oldest `_id` first, in pages of [pageSize].
  Stream<List<SmsMessage>> readAll({int pageSize = 500});

  Future<int> count();

  /// Contact names by sender key (last 10 digits — see [parseSender]).
  Future<Map<String, String>> contactsByKey();

  /// Each contact number as saved (with its country code when it has one),
  /// by sender key — what New message sends to.
  Future<Map<String, ContactPick>> contactPicks();

  /// Every saved number with its person and label.
  Future<ContactBook> contactBook();

  /// `_id, date, read, type` of every row — the cheap side of a sync.
  Future<List<SmsIdState>> idStates();

  /// Full rows for [ids], fetched in batches of at most 500.
  Future<List<SmsMessage>> messagesByIds(List<int> ids);

  /// Fires when the phone's SMS store changes (while the app is running).
  Stream<void> get changes;
}

class PigeonSmsSource implements SmsSource {
  PigeonSmsSource([SmsHostApi? api]) : _api = api ?? SmsHostApi();

  final SmsHostApi _api;

  static final _changes = StreamController<void>.broadcast();
  static bool _listening = false;

  @override
  Stream<List<SmsMessage>> readAll({int pageSize = 500}) async* {
    var afterId = 0;
    while (true) {
      final page = await _api.queryMessages(afterId, pageSize);
      if (page.messages.isNotEmpty) yield page.messages;
      if (!page.hasMore || page.lastId <= afterId) return;
      afterId = page.lastId;
    }
  }

  @override
  Future<int> count() => _api.countMessages();

  @override
  Future<Map<String, String>> contactsByKey() async => {
    for (final e in pickContacts(await _api.queryContactNumbers()).entries)
      e.key: e.value.name,
  };

  @override
  Future<Map<String, ContactPick>> contactPicks() async =>
      pickContacts(await _api.queryContactNumbers());

  @override
  Future<ContactBook> contactBook() async =>
      ContactBook(await _api.queryContactNumbers());

  @override
  Future<List<SmsIdState>> idStates() => _api.queryIdStates();

  @override
  Future<List<SmsMessage>> messagesByIds(List<int> ids) async {
    final out = <SmsMessage>[];
    for (var i = 0; i < ids.length; i += 500) {
      final end = i + 500 < ids.length ? i + 500 : ids.length;
      out.addAll(await _api.queryMessagesByIds(ids.sublist(i, end)));
    }
    return out;
  }

  @override
  Stream<void> get changes {
    if (!_listening) {
      _listening = true;
      SmsChangeApi.setUp(_ChangeHandler());
    }
    return _changes.stream;
  }
}

class _ChangeHandler implements SmsChangeApi {
  @override
  void onSmsChanged() => PigeonSmsSource._changes.add(null);
}

/// A contact number to send to, and the name it is saved under.
typedef ContactPick = ({String name, String number});

/// One [ContactPick] per sender key. The same number saved twice gets a
/// stable name (not whichever came last) and keeps the form with a country
/// code: the 10-digit key alone would send a foreign number to an Indian
/// one.
Map<String, ContactPick> pickContacts(List<ContactNumber> contacts) {
  final byKey = <String, ContactPick>{};
  for (final c in contacts) {
    final sender = parseSender(c.number);
    if (sender.kind != SenderKind.phone) continue;
    final number = dialable(c.number);
    final old = byKey[sender.key];
    byKey[sender.key] = old == null
        ? (name: c.name, number: number)
        : (
            name: old.name.compareTo(c.name) <= 0 ? old.name : c.name,
            number: !old.number.startsWith('+') && number.startsWith('+')
                ? number
                : old.number,
          );
  }
  return byKey;
}

/// A saved number without its spacing: "+44 7700 900-123" → "+447700900123".
String dialable(String number) =>
    number.trim().replaceAll(RegExp(r'[\s().-]'), '');

/// One saved number: its sender key, the person's name, the
/// number as saved (country code kept), its label ("Mobile", "Work", …)
/// and the person it belongs to.
typedef ContactEntry = ({
  String key,
  String name,
  String number,
  String? label,
  int? contactId,
  bool mobile,
});

/// Android's `Phone.TYPE_MOBILE`.
const _typeMobile = 2;

/// The contacts by sender key, and each person's other numbers:
/// "which number does this SMS go to" and "this contact has 2 numbers".
class ContactBook {
  ContactBook(Iterable<ContactNumber> raw) {
    for (final c in raw) {
      final sender = parseSender(c.number);
      if (sender.kind != SenderKind.phone) continue;
      final e = (
        key: sender.key,
        name: c.name,
        number: dialable(c.number),
        label: (c.label?.trim().isEmpty ?? true) ? null : c.label!.trim(),
        contactId: c.contactId,
        mobile: c.type == _typeMobile,
      );
      final old = _byKey[sender.key];
      if (old == null) {
        _byKey[sender.key] = e;
        continue;
      }
      // A number saved twice: one person wins as a whole — name, person and
      // label together (mixing them listed another person's
      // numbers) — the alphabetically first name, as pickContacts does; the
      // form with a country code is kept either way.
      final win = old.name.compareTo(e.name) <= 0 ? old : e;
      final lose = identical(win, old) ? e : old;
      _byKey[sender.key] = (
        key: win.key,
        name: win.name,
        number: !win.number.startsWith('+') && lose.number.startsWith('+')
            ? lose.number
            : win.number,
        label: win.label,
        contactId: win.contactId,
        mobile: win.mobile,
      );
    }
    for (final e in _byKey.values) {
      if (e.contactId case final id?) (_byPerson[id] ??= []).add(e);
    }
  }

  ContactBook.empty() : this(const []);

  final _byKey = <String, ContactEntry>{};
  final _byPerson = <int, List<ContactEntry>>{};

  /// Every saved number, one per sender key.
  Iterable<ContactEntry> get entries => _byKey.values;

  /// The saved number behind [key]; null when it isn't in the contacts.
  ContactEntry? forKey(String key) => _byKey[key];

  /// The same person's other numbers, Mobile first, then by label.
  List<ContactEntry> othersOf(String key) {
    final id = _byKey[key]?.contactId;
    if (id == null) return const [];
    final out = [
      for (final e in _byPerson[id] ?? const <ContactEntry>[])
        if (e.key != key) e,
    ];
    int rank(ContactEntry e) => e.mobile ? 0 : 1;
    out.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : (a.label ?? '~').compareTo(b.label ?? '~');
    });
    return out;
  }
}
