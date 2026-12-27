import 'package:flutter/material.dart';

import '../../data/sms_app.dart';
import '../app_name.dart';
import '../../../../shell/format.dart';
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';
import 'inbox_tabs.dart';

/// First run: why Sift SMS asks to read messages, and the one button.
class AskAccess extends StatelessWidget {
  const AskAccess({super.key, required this.onAllow});

  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme;
    Widget tab(InboxTab tab, String what) => Padding(
      padding: const EdgeInsets.all(12).copyWith(left: 16, right: 16),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: look.tiles.last.$1,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(tab.icon, size: 20, color: look.tiles.last.$2),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tab.label, style: text.titleMedium),
                  const SizedBox(height: 2),
                  Text(what, style: TextStyle(color: look.ink2)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pageSide),
                child: Semantics(
                  header: true,
                  child: Text(
                    'Let $siftSms read your messages',
                    style: serif(28, 36).copyWith(color: look.ink),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pageSide, 16, pageSide, 0),
                child: Text(
                  'Your old messages stay on the phone.\n'
                  'Nothing leaves the phone.',
                  style: text.bodyLarge?.copyWith(color: look.ink2),
                ),
              ),
              const GroupLabel('Messages, sorted'),
              WhiteCard(
                indent: pastTile,
                children: [
                  tab(InboxTab.personal, 'People who write to you'),
                  tab(InboxTab.transactions, 'Banks, UPI, OTPs and services'),
                  tab(InboxTab.promotions, 'Shops and ads'),
                ],
              ),
            ],
          ),
        ),
        Foot(
          children: [
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 56)),
              onPressed: onAllow,
              child: const Text('Allow access'),
            ),
          ],
        ),
      ],
    );
  }
}

/// SMS access was refused for good: only App info can turn it on, so
/// the note shows where, and opens it. At large text or on a short screen the
/// button comes before the picture, so nobody has to scroll to find it.
class AccessOff extends StatelessWidget {
  const AccessOff({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    Widget option(String name, {required bool on, int? step}) => Row(
      children: [
        Icon(
          on ? Icons.radio_button_checked : Icons.radio_button_off,
          size: 20,
          color: on ? look.phoneAct : look.phoneInk2,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(name)),
        if (step != null) StepRing(step, stop: true),
      ],
    );
    final open = FilledButton.icon(
      onPressed: onOpen,
      icon: const Icon(Icons.open_in_new),
      label: const Text('Open App info'),
    );
    final first = largeText(context) || MediaQuery.sizeOf(context).height < 740;
    return ListView(
      padding: const EdgeInsets.only(top: 4, bottom: 16),
      children: [
        Note(
          from: 'Note from $siftSms',
          stop: true,
          children: [
            const StopTitle('SMS access is off'),
            const Text('$siftSms cannot read or send messages.'),
            if (first) open,
            ExamplePicture(
              label: 'Example: the phone’s SMS permission page for $siftSms',
              head: 'SMS permission',
              rows: [
                option('Allow', on: false, step: 2),
                option('Don’t allow', on: true),
              ],
            ),
            const Steps(stop: true, [
              'Tap Permissions, then SMS',
              'Choose Allow',
              // Two or three pages deep by now, not one.
              'Press Back until you see $siftSms',
            ]),
            if (!first) open,
          ],
        ),
      ],
    );
  }
}

/// How far the first read is: "4,210 of 9,412 messages here".
class ReadingCard extends StatelessWidget {
  const ReadingCard({super.key, required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => CardRow(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SerifCount(
            formatCount(done),
            'of ${formatCount(total)} messages here',
            under: true,
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: total == 0 ? null : done / total,
              minHeight: 4,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The messages are here; Sift SMS isn't the phone's SMS app yet: the switch.
/// "Not now" leaves a [SwitchLine] in its place.
class SwitchNote extends StatelessWidget {
  const SwitchNote({
    super.key,
    required this.total,
    this.again = false,
    required this.onSwitch,
    required this.onLater,
  });

  final int total;

  /// It was the SMS app and no longer is: that is the news, not the count.
  final bool again;
  final VoidCallback onSwitch;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final change = FilledButton(
      onPressed: onSwitch,
      child: const Text('Switch to $siftSms', textAlign: TextAlign.center),
    );
    // Large text: the button before the words, or it is off the screen.
    final first = largeText(context);
    return Note(
      from: 'Note from $siftSms',
      key: const ValueKey('switch-note'),
      children: [
        if (again)
          Semantics(
            header: true,
            child: Text(
              '$siftSms is no longer your SMS app',
              style: serif(22, 30).copyWith(color: look.ink),
            ),
          )
        else
          SerifCount(
            formatCount(total),
            total == 1 ? 'message is here' : 'messages are all here',
            under: true,
          ),
        if (first) change,
        Text(
          again
              ? 'New messages go to your other SMS app first, and you can’t '
                    'reply from here.'
              : 'Make $siftSms your SMS app to reply from here.\n'
                    'You can switch back.\n'
                    'Picture messages (MMS) cannot come here yet.',
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!first) ...[change, const SizedBox(height: 4)],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: look.noteInk),
                onPressed: onLater,
                child: const Text('Not now'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// After "Not now": one plain line, so the switch is never out of sight. In a
/// chat it stands where the reply box would be, and says so.
class SwitchLine extends StatelessWidget {
  const SwitchLine({
    super.key,
    this.text = '$siftSms is not your SMS app',
    required this.onSwitch,
  });

  final String text;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) =>
      _Line(text, action: 'Switch', onTap: onSwitch);
}

/// A quiet line over the list with one thing to do.
class _Line extends StatelessWidget {
  const _Line(this.text, {required this.action, required this.onTap});

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(pageSide + 4, 0, pageSide, 4),
    child: Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(text, style: TextStyle(color: Look.of(context).ink2)),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    ),
  );
}

/// Sift SMS is the SMS app but a new message or a code can't ring. No way to
/// put it aside: it goes when it's fixed.
class QuietNote extends StatelessWidget {
  const QuietNote({
    super.key,
    required this.state,
    required this.onTurnOn,
    required this.onFix,
  });

  final SmsNotifState state;

  /// Android asks in a box of its own: one tap here is enough.
  final VoidCallback onTurnOn;

  /// It is a switch on the phone's own page: Permissions shows which.
  final VoidCallback onFix;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final (title, why) = switch (state) {
      SmsNotifState(appAllowed: true, codesOn: true) => (
        'New messages will not ring',
        'Message notifications are off',
      ),
      SmsNotifState(appAllowed: true, messagesOn: true) => (
        'OTPs will not ring',
        'OTP notifications are off',
      ),
      _ => ('Nothing will ring', 'Notifications are off'),
    };
    final asks = !state.appAllowed && state.canAsk;
    final fix = FilledButton(
      onPressed: asks ? onTurnOn : onFix,
      child: Text(
        asks ? 'Turn on' : 'See how to fix',
        textAlign: TextAlign.center,
      ),
    );
    final first = largeText(context); // as on the switch note
    return Note(
      from: 'Note from $siftSms',
      key: const ValueKey('quiet-note'),
      stop: true,
      children: [
        StopTitle(title),
        if (first) fix,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 2, top: 2),
              child: Icon(
                Icons.notifications_off_outlined,
                size: 20,
                color: look.stopInk,
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Text(
                why,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (!first) fix,
      ],
    );
  }
}

/// The phone's messages could not be read this time.
class SyncFailedLine extends StatelessWidget {
  const SyncFailedLine({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _Line(
    'Could not read new messages from the phone',
    action: 'Try again',
    onTap: onRetry,
  );
}
