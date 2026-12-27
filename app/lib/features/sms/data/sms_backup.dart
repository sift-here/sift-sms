import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sms_classifier/sms_classifier.dart'
    show SmsCategory, unknownKey;

import '../../../shell/backup.dart' show BackupProblem;
import 'db.dart';
import 'sms_app.dart';
import 'sms_repository.dart';

/// What a Sift SMS backup held, or brought back.
typedef SmsBackupCounts = ({int stars, int moved});

/// What the phone's SMS store doesn't keep: stars, the tabs you moved
/// senders to, what you have read here, sent and delivered times, flash marks,
/// and how many days OTPs stay. The messages are the phone's own: none of
/// their words are in the file.
///
/// A message is named by its time, its sender or receiver, its direction and
/// its length: its id is only this phone's.
class SmsBackup {
  SmsBackup(this.repository);

  final SmsRepository repository;

  static const _app = 'sift-sms';
  static const _format = 1;

  /// Far above any real one (it holds no messages).
  static const _maxBytes = 64 * 1024 * 1024;

  SiftDb get _db => repository.db;

  /// The file [read] checked, for [restore].
  Map<String, Object?>? _open;

  // ---- back up ------------------------------------------------------------

  /// Writes the backup to [file].
  Future<SmsBackupCounts> make(File file) async {
    final app = repository.app;
    final stars = await _refs(
      'JOIN stars s ON s.message_id = m.id AND s.date = m.date',
      extra: 's.starred_at AS more',
    );
    final moved = await _db.senderTabs();
    final seen = await _db.select(_db.seen).get();
    final sent = await _refs('WHERE m.type NOT IN (1, 3)');
    final times = app == null
        ? const <DeliveryState>[]
        : await app.deliveryStates(sent.keys.map((k) => k.id).toList());
    final flash = await app?.flashKeys() ?? const <MessageKey>[];
    final inbox = flash.isEmpty
        ? const <MessageKey, _Ref>{}
        : await _refs('WHERE m.type = 1');
    final data = {
      'app': _app,
      'format': _format,
      'madeAt': repository.now().millisecondsSinceEpoch,
      'stars': [
        for (final r in stars.values) {...r.toJson(), 'at': r.more},
      ],
      'moved': moved,
      // Senders without an address are told apart by the phone's own thread
      // numbers, which mean nothing elsewhere.
      'seen': {
        for (final s in seen)
          if (!s.convKey.startsWith('$unknownKey#')) s.convKey: s.untilMs,
      },
      'sent': [
        for (final t in times)
          if (sent[(id: t.id, date: t.date)] case final r?)
            {
              ...r.toJson(),
              'sentAt': t.sentAt,
              'deliveredAt': t.deliveredAt,
              'failed': t.failed,
            },
      ],
      'flash': [
        for (final k in flash)
          if (inbox[k] case final r?) r.toJson(),
      ],
      'otpDays': await repository.otpMaxAgeDays(),
      'otpDaily': await repository.otpClearDaily(),
    };
    await file.writeAsString(jsonEncode(data), flush: true);
    return (stars: stars.length, moved: moved.length);
  }

  /// The messages of `messages m` that [rest] picks.
  Future<Map<MessageKey, _Ref>> _refs(
    String rest, {
    String extra = 'NULL AS more',
  }) async {
    final rows = await _db
        .customSelect(
          'SELECT m.id, m.date, m.address, m.type, length(m.body) AS n, '
          '$extra FROM messages m $rest ORDER BY m.date, m.id',
        )
        .get();
    return {
      for (final r in rows)
        (id: r.read<int>('id'), date: r.read<int>('date')): _Ref(
          id: r.read<int>('id'),
          date: r.read<int>('date'),
          who: r.read<String>('address'),
          received: r.read<int>('type') == 1,
          length: r.read<int>('n'),
          more: r.readNullable<int>('more'),
        ),
    };
  }

  // ---- restore ------------------------------------------------------------

  /// Checks [file]; nothing changes yet.
  Future<({DateTime madeAt, SmsBackupCounts counts})> read(File file) async {
    _open = null;
    final String text;
    try {
      if (await file.length() > _maxBytes) {
        throw const BackupProblem('not_backup');
      }
      text = await file.readAsString();
    } on FileSystemException {
      // Not text at all.
      throw const BackupProblem('not_backup');
    }
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      // It starts as ours: cut short on its way here.
      throw BackupProblem(
        text.startsWith('{"app":"$_app"') ? 'damaged' : 'not_backup',
      );
    }
    if (data is! Map<String, Object?> || data['app'] != _app) {
      throw const BackupProblem('not_backup');
    }
    final format = data['format'];
    if (format is! int) throw const BackupProblem('damaged');
    if (format > _format) throw const BackupProblem('newer');
    final madeAt = data['madeAt'];
    if (madeAt is! int || data['stars'] is! List || data['moved'] is! Map) {
      throw const BackupProblem('damaged');
    }
    _open = data;
    return (
      madeAt: DateTime.fromMillisecondsSinceEpoch(madeAt),
      counts: (
        stars: _refsIn(data['stars']).length,
        moved: _moved(data['moved']).length,
      ),
    );
  }

  /// Adds what [read] opened to what is here; of a sender moved in both, the
  /// backup's tab. [missing]: stars whose message isn't on this phone.
  /// [daily]: old OTPs were cleared every day there. That is not switched on
  /// here: it deletes from the phone, and wants the list looked at first.
  Future<({SmsBackupCounts back, int missing, bool daily})> restore() async {
    final data = _open;
    if (data == null) throw const BackupProblem('damaged');
    // The messages first: a new app may still be reading them.
    await repository.sync();
    final now = repository.now().millisecondsSinceEpoch;
    // No later than now: a time ahead of it would hide new messages as read.
    int capped(int t) => t < now ? t : now;

    final stars = _refsIn(data['stars']);
    final sent = _refsIn(data['sent']);
    final flash = _refsIn(data['flash']);
    final here = await _find([...stars, ...sent, ...flash]);

    final app = repository.app;
    if (app != null && (sent.isNotEmpty || flash.isNotEmpty)) {
      await app.restoreLogs(
        [
          for (final r in sent)
            if (here[r] case final id?)
              DeliveryState(
                id: id,
                date: r.date,
                sentAt: _int(r.raw['sentAt']),
                deliveredAt: _int(r.raw['deliveredAt']),
                failed: r.raw['failed'] == true,
              ),
        ],
        [
          for (final r in flash)
            if (here[r] case final id?) (id: id, date: r.date),
        ],
      );
    }

    final starred = [
      for (final r in stars)
        if (here[r] case final id?)
          StarsCompanion.insert(
            messageId: id,
            date: r.date,
            starredAt: capped(_int(r.raw['at']) ?? now),
          ),
    ];
    final seen = data['seen'];
    await _db.addBackup(
      starRows: starred,
      seenRows: [
        if (seen is Map)
          for (final MapEntry(:key, :value) in seen.entries)
            if (key is String && value is int)
              SeenCompanion.insert(convKey: key, untilMs: capped(value)),
      ],
    );
    final moved = _moved(data['moved']);
    if (moved.isNotEmpty) await repository.moveSenders(moved);
    // With clearing on here the days are part of what you looked at and agreed
    // to: fewer would switch it off, more would keep what you let go.
    final days = data['otpDays'];
    final dailyHere = await repository.otpClearDaily();
    if (!dailyHere &&
        days is int &&
        days >= SmsRepository.otpDaysMin &&
        days <= SmsRepository.otpDaysMax) {
      await repository.setOtpMaxAgeDays(days);
    }
    _open = null;
    return (
      back: (stars: starred.length, moved: moved.length),
      missing: stars.length - starred.length,
      daily: data['otpDaily'] == true && !dailyHere,
    );
  }

  void drop() => _open = null;

  /// The id here of each message that is on this phone. Two alike in every way
  /// (the same words sent twice at once) are told apart by the id they had.
  Future<Map<_Ref, int>> _find(List<_Ref> refs) async {
    final dates = {for (final r in refs) r.date}.toList();
    final found = <(int, String, bool, int), List<int>>{};
    for (var i = 0; i < dates.length; i += repository.sqlChunk) {
      final chunk = dates.skip(i).take(repository.sqlChunk).toList();
      final rows = await _db
          .customSelect(
            'SELECT id, date, address, type, length(body) AS n FROM messages '
            'WHERE date IN (${List.filled(chunk.length, '?').join(',')}) '
            'AND type != 3 ORDER BY id',
            variables: [for (final d in chunk) Variable.withInt(d)],
          )
          .get();
      for (final r in rows) {
        (found[(
                  r.read<int>('date'),
                  r.read<String>('address'),
                  r.read<int>('type') == 1,
                  r.read<int>('n'),
                )] ??=
                [])
            .add(r.read<int>('id'));
      }
    }
    return {
      for (final r in refs)
        if (found[(r.date, r.who, r.received, r.length)] case final ids?)
          r: ids.contains(r.id) ? r.id : ids.first,
    };
  }

  static int? _int(Object? v) => v is int ? v : null;

  static List<_Ref> _refsIn(Object? rows) => [
    if (rows is List)
      for (final r in rows)
        if (r case {
          'id': final int id,
          'date': final int date,
          'who': final String who,
          'received': final bool received,
          'length': final int length,
        })
          _Ref(
            id: id,
            date: date,
            who: who,
            received: received,
            length: length,
            raw: r,
          ),
  ];

  static Map<String, int> _moved(Object? rows) => {
    if (rows is Map)
      for (final MapEntry(:key, :value) in rows.entries)
        if (key is String &&
            value is int &&
            value >= 0 &&
            value < SmsCategory.values.length)
          key: value,
  };
}

/// One message, as the file names it.
class _Ref {
  const _Ref({
    required this.id,
    required this.date,
    required this.who,
    required this.received,
    required this.length,
    this.more,
    this.raw = const {},
  });

  final int id;
  final int date;
  final String who;
  final bool received;
  final int length;
  final int? more;

  /// The row it came from, for what else it says.
  final Map<Object?, Object?> raw;

  Map<String, Object?> toJson() => {
    'id': id,
    'date': date,
    'who': who,
    'received': received,
    'length': length,
  };
}
