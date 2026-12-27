import 'package:flutter/material.dart';

import 'launch_targets.dart';
import 'look/look.dart';

/// The app's frame: its bottom screen, which Back leaves the way any
/// app's first screen does, and the targets a notification
/// or another app sends, handed to [onTarget].
class ModuleApp extends StatefulWidget {
  const ModuleApp({
    super.key,
    required this.title,
    required this.home,
    required this.onTarget,
    this.launch,
  });

  /// The app's name in the recent-apps list.
  final String title;

  /// The bottom screen.
  final WidgetBuilder home;

  /// Shows [target]; unknown targets are ignored there.
  final void Function(NavigatorState nav, String target) onTarget;

  /// Targets from Android; null means the Android channel.
  final LaunchTargets? launch;

  @override
  State<ModuleApp> createState() => _ModuleAppState();
}

class _ModuleAppState extends State<ModuleApp> {
  final _nav = GlobalKey<NavigatorState>();
  late final LaunchTargets _launch = widget.launch ?? LaunchTargets();

  /// A target that arrived before the navigator existed (an `open` buffered
  /// during start-up is delivered before the first frame).
  String? _early;

  @override
  void initState() {
    super.initState();
    _launch.listen(_open);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final target = await _launch.take() ?? _early;
      _early = null;
      if (target != null) _open(target);
    });
  }

  @override
  void dispose() {
    _launch.stop(_open);
    super.dispose();
  }

  void _open(String target) {
    if (!mounted) return;
    final nav = _nav.currentState;
    if (nav == null) {
      _early = target;
      return;
    }
    widget.onTarget(nav, target);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: widget.title,
      navigatorKey: _nav,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: LookTheme.light(),
      darkTheme: LookTheme.dark(),
      home: Builder(
        builder: (context) => PopScope<void>(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            // Something open inside the first screen (picked chats)
            // closes first. Flutter asks this PopScope before the route's own
            // history, so the route is asked here.
            if (ModalRoute.of(context)?.willHandlePopInternally ?? false) {
              Navigator.of(context).pop();
              return;
            }
            // Out of sight, not finished: the next open is warm.
            _launch.leave();
          },
          child: Builder(builder: widget.home),
        ),
      ),
    );
  }
}
