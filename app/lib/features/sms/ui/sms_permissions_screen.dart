import 'package:flutter/material.dart';

import '../data/sms_app.dart';
import '../data/sms_permissions.dart';
import 'app_name.dart';
import '../../../shell/look/look.dart';
import '../../../shell/look/parts.dart';

/// What Android must allow for Sift SMS to work: SMS access,
/// the default SMS app, notifications, contacts, phone. Each line says whether
/// it took; the button at the bottom fixes the first one that is needed, with
/// a picture of the phone's page where one opens. Re-read on coming back.
class SmsPermissionsScreen extends StatefulWidget {
  const SmsPermissionsScreen({
    super.key,
    required this.permissions,
    required this.app,
    this.becomeSmsApp,
  });

  final SmsPermissions permissions;

  /// The phone's SMS app role and notification state; null where there is
  /// none (then only the permissions below show).
  final SmsApp? app;

  /// [SmsRepository.becomeSmsApp], so that the inbox under this screen doesn't
  /// ask for phone and notifications again; [app]'s own without it.
  final Future<bool> Function()? becomeSmsApp;

  @override
  State<SmsPermissionsScreen> createState() => _SmsPermissionsScreenState();
}

class _SmsPermissionsScreenState extends State<SmsPermissionsScreen> {
  Access? _sms;
  bool _isDefault = false;
  SmsNotifState? _notif;
  bool _contacts = false;
  bool _phone = false;
  bool _loaded = false;
  bool _failed = false;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onResume: _load,
  );

  SmsPermissions get _permissions => widget.permissions;

  @override
  void initState() {
    super.initState();
    _lifecycle; // starts listening
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Each read's number: a slower, older read never overwrites a newer one
  /// (dialogs closing fire several resumes at once).
  int _reads = 0;

  /// A button's action is running: a second tap waits (one dialog at a time).
  bool _busy = false;

  Future<void> _load() async {
    final read = ++_reads;
    try {
      final app = widget.app;
      final sms = await _permissions.smsStatus();
      // The SMS app role and notifications fail on their own: their steps
      // go, the rest stays.
      final isDefault = app == null
          ? false
          : await app.isDefault().catchError((Object _) => false);
      final notif = app == null
          ? null
          : await app.notificationState().then<SmsNotifState?>(
              (n) => n,
              onError: (Object _) => null,
            );
      final contacts = await _permissions.contactsGranted();
      final phone = await _permissions.phoneGranted();
      if (!mounted || read != _reads) return;
      setState(() {
        _sms = sms;
        _isDefault = isDefault;
        _notif = notif;
        _contacts = contacts;
        _phone = phone;
        _loaded = true;
        _failed = false;
      });
    } on Object {
      if (!mounted || read != _reads) return;
      setState(() => _failed = true);
    }
  }

  /// Runs a button's action, says so when Android couldn't, then re-reads.
  Future<void> _act(Future<Object?> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Couldn’t open that setting'),
          ),
        );
      }
    } finally {
      _busy = false;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final sms = _sms;
    if (!_loaded || sms == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Permissions')),
        body: Center(
          child: _failed
              ? const Text('Can’t read the permissions')
              : const CircularProgressIndicator(),
        ),
      );
    }
    final fix = _fix(sms);
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 16),
              children: _rows(context, sms),
            ),
          ),
          if (fix != null)
            Foot(
              children: [
                FilledButton.icon(
                  key: const ValueKey('perm-fix'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 56),
                  ),
                  onPressed: () => _act(fix.act),
                  icon: Icon(fix.icon),
                  label: Text(fix.label),
                ),
              ],
            ),
        ],
      ),
    );
  }

  /// The first thing that is missing, and what opens it. Being the SMS app is
  /// offered too, though Sift SMS reads without it; contacts and phone are
  /// not, they have their own buttons.
  ({String label, IconData icon, Future<Object?> Function() act})? _fix(
    Access sms,
  ) {
    final app = widget.app;
    final notif = _notif;
    if (sms == Access.permanentlyDenied) {
      return (
        label: 'Open App info',
        icon: Icons.open_in_new,
        act: _permissions.openSettings,
      );
    }
    if (sms != Access.granted) {
      return (
        label: 'Allow SMS access',
        icon: Icons.sms_outlined,
        act: _permissions.requestSms,
      );
    }
    if (app == null) return null;
    if (!_isDefault) {
      return (
        label: 'Switch to $siftSms',
        icon: Icons.sms_outlined,
        act: (widget.becomeSmsApp ?? app.requestDefault),
      );
    }
    if (notif == null || _rings(notif)) return null;
    // Named: at large text the row it is about can be off the screen.
    final what = notif.appAllowed && notif.messagesOn
        ? 'OTPs'
        : notif.appAllowed && notif.codesOn
        ? 'messages'
        : 'notifications';
    return (
      label: 'Turn on $what',
      icon: !notif.appAllowed && notif.canAsk
          ? Icons.notifications_outlined
          : Icons.open_in_new,
      act: () => turnOnRinging(notif, app, _permissions),
    );
  }

  static bool _rings(SmsNotifState n) =>
      n.appAllowed && n.messagesOn && n.codesOn;

  List<Widget> _rows(BuildContext context, Access sms) {
    final look = Look.of(context);
    final app = widget.app;
    final notif = _notif;
    final smsOn = sms == Access.granted;
    return [
      if (smsOn && _isDefault && notif != null && _rings(notif))
        Padding(
          key: const ValueKey('perm-all-set'),
          padding: const EdgeInsets.fromLTRB(pageSide + 4, 0, pageSide + 4, 16),
          child: Text(
            'All set: new messages reach you in $siftSms.',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: look.act),
          ),
        ),
      WhiteCard(
        children: [
          SetRow(
            key: const ValueKey('perm-sms'),
            title: 'SMS access',
            line: smsOn
                ? null
                : 'So $siftSms can read your messages and sort them. Nothing '
                      'leaves the phone.',
            trailing: StateMark(on: smsOn),
          ),
          if (app != null)
            SetRow(
              key: const ValueKey('perm-default'),
              title: 'Default SMS app',
              line: _isDefault
                  ? 'Tap to choose another app'
                  : 'To reply from here. Until then your other SMS app keeps '
                        'receiving.',
              // Never "Needed": Sift SMS reads without it.
              trailing: _isDefault
                  ? const StateMark(on: true)
                  : const RowValue('Not yet'),
              onTap: () => _act(
                _isDefault
                    ? app.openDefaultAppsSettings
                    : (widget.becomeSmsApp ?? app.requestDefault),
              ),
            ),
        ],
      ),
      if (app != null && notif != null) ...[
        const GroupLabel('Notifications'),
        WhiteCard(
          children: [
            // The names Android shows for them.
            _ringRow(app, notif, 'Messages', on: notif.messagesOn),
            _ringRow(app, notif, 'OTPs', on: notif.codesOn),
            if (_isDefault && smsOn && !_rings(notif)) ?_howTo(notif),
          ],
        ),
      ],
      const GroupLabel('Good to have'),
      WhiteCard(
        children: [
          _optional(
            const ValueKey('perm-contacts'),
            'Contacts',
            'So you see names instead of numbers.',
            on: _contacts,
            ask: _permissions.requestContacts,
          ),
          _optional(
            const ValueKey('perm-phone'),
            'Phone',
            'Shows which SIM a message came on, and lets you pick one to send '
                'from. Only for two SIMs.',
            on: _phone,
            ask: _permissions.requestPhone,
          ),
        ],
      ),
    ];
  }

  /// One kind of notification. "Needed" only while Sift SMS is the SMS app:
  /// until then nothing rings here.
  Widget _ringRow(
    SmsApp app,
    SmsNotifState notif,
    String title, {
    required bool on,
  }) {
    final rings = notif.appAllowed && on;
    return SetRow(
      title: title,
      line: !_isDefault
          ? 'Matters once $siftSms is your SMS app'
          : rings
          ? null
          : notif.appAllowed || !notif.canAsk
          ? 'Off in phone settings'
          : 'Not allowed yet',
      trailing: rings
          ? const StateMark(on: true)
          : _isDefault
          ? const StateMark(on: false)
          : const RowValue('Off'),
      onTap: rings
          ? null
          : () => _act(() => turnOnRinging(notif, app, _permissions)),
    );
  }

  /// The phone's page "Turn on" opens, pictured, and what to do there. None
  /// when Android asks in a box of its own.
  Widget? _howTo(SmsNotifState notif) {
    final List<String> off;
    if (!notif.appAllowed) {
      if (notif.canAsk) return null;
      off = const ['All notifications'];
    } else {
      off = [if (!notif.messagesOn) 'Messages', if (!notif.codesOn) 'OTPs'];
    }
    final look = Look.of(context);
    final names = off.join(' and ');
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExamplePicture(
            label: 'Example: the phone’s notification page for $siftSms',
            head: siftSms,
            rows: [
              for (final (i, name) in off.indexed)
                Row(
                  children: [
                    Expanded(child: Text(name)),
                    if (i == 0) const StepRing(1),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.toggle_off_outlined,
                      size: 32,
                      color: look.phoneInk2,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          Steps([
            'Switch $names on',
            'Press the Back arrow to return to $siftSms',
          ]),
        ],
      ),
    );
  }

  Widget _optional(
    Key key,
    String title,
    String why, {
    required bool on,
    required Future<Object?> Function() ask,
  }) => SetRow(
    key: key,
    title: title,
    line: why,
    trailing: on
        ? const StateMark(on: true)
        : TextButton(onPressed: () => _act(ask), child: const Text('Allow')),
  );
}
