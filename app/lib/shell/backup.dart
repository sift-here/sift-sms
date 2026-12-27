import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look/parts.dart';

/// Android's own file screens, so no storage permission. The app's
/// side of a backup lies in [dir], which only the app sees.
abstract class BackupFiles {
  Future<String> dir();

  /// Asks where to put the file at [path] and copies it there; the name it
  /// got, or null when you went back.
  Future<String?> save(
    String path, {
    required String name,
    required String type,
  });

  /// Asks for a file and copies it into [dir]: the copy's path, or null when
  /// you went back.
  Future<String?> pick();

  /// Empties [dir].
  Future<void> clean();
}

class PhoneBackupFiles implements BackupFiles {
  const PhoneBackupFiles();

  static const _channel = MethodChannel('sift/backup');

  @override
  Future<String> dir() async => (await _channel.invokeMethod<String>('dir'))!;

  @override
  Future<String?> save(
    String path, {
    required String name,
    required String type,
  }) => _channel.invokeMethod<String>('save', {
    'path': path,
    'name': name,
    'type': type,
  });

  @override
  Future<String?> pick() => _channel.invokeMethod<String>('pick');

  @override
  Future<void> clean() => _channel.invokeMethod<void>('clean');
}

/// Why a file can't be used: `not_backup` · `newer` · `damaged` · `no_room`.
/// The phone's side says the same as a [PlatformException]'s code.
class BackupProblem implements Exception {
  const BackupProblem(this.code);

  final String code;
}

/// A backup made and waiting in the app's own storage.
typedef BackupMade = ({
  String path,
  String name,
  String type,

  /// What to say once it is saved under the given name.
  String Function(String name) said,
});

/// What each app puts in its backup and how it takes one in; the asking and
/// the saying are [BackupCard]'s.
abstract class BackupWork {
  String get appName;

  /// Under "Back up" and under "Restore".
  String get backUpLine;
  String get restoreLine;

  Future<BackupMade> make();

  /// Checks the file and changes nothing; what to say in "Restore this
  /// backup?".
  Future<String> read(String path);

  /// Takes in the file [read] checked; what to say in "Restored".
  Future<String> restore();

  /// Lets go of whatever [make] or [read] left.
  Future<void> drop();
}

/// "sift-notif-backup-2026-12-27.zip": which app's, and the day.
String backupName(String app, String end, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '$app-backup-${now.year}-${two(now.month)}-${two(now.day)}.$end';
}

/// Back up and Restore, the same in both apps.
class BackupCard extends StatefulWidget {
  const BackupCard({
    super.key,
    required this.work,
    this.files = const PhoneBackupFiles(),
    this.onRestored,
  });

  final BackupWork work;
  final BackupFiles files;

  /// Settings may read differently now.
  final VoidCallback? onRestored;

  /// Whether [route] waits for a job here. An open from a notification stops at
  /// it on its way back to the first screen: what it ends with is still said.
  static bool isBusy(Route<void> route) => route.settings.name == _busyName;

  static const _busyName = 'backup-busy';

  @override
  State<BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends State<BackupCard> {
  bool _busy = false;

  BackupWork get _work => widget.work;

  /// [text] and a ring over the page until [job] is done: nothing may change
  /// under it, and Back doesn't leave it half-way.
  Future<T> _during<T>(String text, Future<T> Function() job) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      settings: const RouteSettings(name: BackupCard._busyName),
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: 20),
              Expanded(child: Text(text)),
            ],
          ),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      return await job();
    } finally {
      if (route.isActive) navigator.removeRoute(route);
    }
  }

  /// One job at a time, then what it says; [failed] when nothing better is
  /// known. The app's own copy goes before the words come: it is not locked.
  Future<void> _run(
    String failed,
    Future<({String title, String text})?> Function() job,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    ({String title, String text})? done;
    String? problem;
    try {
      done = await job();
    } catch (e) {
      final code = switch (e) {
        BackupProblem(:final code) || PlatformException(:final code) => code,
        _ => '',
      };
      problem = _problem(code) ?? failed;
    }
    try {
      await _work.drop();
    } catch (_) {
      // The next one empties it first.
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) _say(problem);
    if (done case final done?) await _tell(done.title, done.text);
  }

  String? _problem(String code) => switch (code) {
    'not_backup' => 'This file is not a ${_work.appName} backup',
    'newer' =>
      'This backup is from a newer ${_work.appName}. Update this one first',
    'damaged' => 'This backup is damaged or not complete. Nothing changed',
    'no_room' => 'Not enough space on the phone',
    'no_screen' => 'This phone has no screen to choose files',
    'permission_denied' =>
      '${_work.appName} may not read your messages yet. Allow that first',
    _ => null,
  };

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(behavior: SnackBarBehavior.floating, content: Text(text)),
    );

  Future<void> _tell(String title, String text) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(text),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Future<void> _backUp() => _run('Could not back up. Try again', () async {
    final made = await _during('Making the backup…', _work.make);
    if (!mounted) return null;
    final name = await _during(
      'Saving the file…',
      () => widget.files.save(made.path, name: made.name, type: made.type),
    );
    return name == null ? null : (title: 'Backed up', text: made.said(name));
  });

  Future<void> _restore() => _run('Could not restore. Try again', () async {
    final ask = await _during('Opening the file…', () async {
      final path = await widget.files.pick();
      return path == null ? null : _work.read(path);
    });
    if (ask == null || !mounted) return null;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Restore this backup?'),
        content: Text(ask),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return null;
    final done = await _during('Restoring…', _work.restore);
    if (mounted) widget.onRestored?.call();
    return (title: 'Restored', text: done);
  });

  @override
  Widget build(BuildContext context) => WhiteCard(
    children: [
      SetRow(
        key: const ValueKey('back-up-row'),
        title: 'Back up',
        line: _work.backUpLine,
        onTap: _busy ? null : _backUp,
      ),
      SetRow(
        key: const ValueKey('restore-row'),
        title: 'Restore',
        line: _work.restoreLine,
        onTap: _busy ? null : _restore,
      ),
    ],
  );
}
