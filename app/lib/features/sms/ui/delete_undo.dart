import 'package:flutter/material.dart';

import '../data/sms_app.dart' show MessageKey;
import '../data/sms_repository.dart';
import 'app_name.dart';

/// How long a delete can be undone.
const undoWindow = Duration(seconds: 5);

/// Deletes [keys] once the "Undo" bar goes — unless Undo is tapped. [hide] runs
/// at once so the rows vanish; [unhide] runs on Undo, when the phone refused,
/// or when the rows were already gone; [onDone] after a delete went through.
/// Sift SMS closed inside the window: nothing is deleted. The bar lives on the
/// app's messenger, so leaving the screen doesn't cancel the delete.
void deleteWithUndo({
  required ScaffoldMessengerState messenger,
  required SmsRepository repository,
  required List<MessageKey> keys,
  required String label,
  required VoidCallback hide,
  required VoidCallback unhide,
  VoidCallback? onDone,
}) {
  if (keys.isEmpty) return;
  hide();
  // An earlier bar closing here ends its window: that delete goes ahead.
  messenger.hideCurrentSnackBar();
  final bar = messenger.showSnackBar(
    SnackBar(
      content: Text(label),
      duration: undoWindow,
      // With an action a SnackBar stays up by default; this one must go.
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: () {}),
    ),
  );
  bar.closed.then((reason) async {
    if (reason == SnackBarClosedReason.action) {
      unhide();
      return;
    }
    var gone = 0;
    try {
      gone = await repository.deleteMessages(keys);
    } on Object {
      gone = 0;
    }
    if (gone > 0) {
      onDone?.call();
      return;
    }
    unhide();
    // Still the SMS app: the rows were already gone (e.g. the daily OTP clear
    // got there first) — what the list shows now is right.
    var stillDefault = false;
    try {
      stillDefault = await repository.app?.isDefault() ?? false;
    } on Object {
      stillDefault = false;
    }
    if (!stillDefault) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not delete. Is $siftSms your SMS app?'),
        ),
      );
    }
  });
}

/// The bar after deleting a chat: what went, counted. Not "Chat
/// deleted": a sender you never wrote to has no chat. [count] is the
/// keys deleted, so starred messages, which stay, aren't in it.
String deletedLabel(int count) =>
    count == 1 ? 'Deleted 1 message' : 'Deleted $count messages';

/// "Delete 37 messages with Aarti? From every tab. Starred messages are
/// kept." (The list groups a sender across tabs, so does this.)
/// From the list, [elsewhere] says how many aren't in the tab you look at
/// ([elsewhereLine]).
Future<bool> confirmDeleteChat(
  BuildContext context,
  int count,
  String title, {
  String? elsewhere,
}) => _confirmDelete(
  context,
  title: count == 1
      ? 'Delete 1 message with $title?'
      : 'Delete $count messages with $title?',
  text: '${elsewhere ?? 'From every tab. '}Starred messages are kept.',
);

/// "Delete 45 messages in 3 chats?" with whose they are.
Future<bool> confirmDeleteChats(
  BuildContext context, {
  required int count,
  required List<String> titles,
  required String elsewhere,
}) => _confirmDelete(
  context,
  title: 'Delete $count messages in ${titles.length} chats?',
  text: '${someNames(titles)}.\n\n${elsewhere}Starred messages are kept.',
);

/// "31 of these messages are in Transactional. ", so clearing a bank's offers
/// never quietly takes its SMS: both can share one sender. Empty when all of
/// them are in the tab you look at. [byTab] is messages per tab name.
String elsewhereLine(Map<String, int> byTab) {
  if (byTab.isEmpty) return '';
  final n = byTab.values.reduce((a, b) => a + b);
  final where = byTab.length == 1 ? byTab.keys.single : 'other tabs';
  return '$n of these messages ${n == 1 ? 'is' : 'are'} in $where. ';
}

/// Up to five names in full ("Aarti, VK-LOANS and AX-SHOPPY"); from six on,
/// the first four "and 2 more", so a single one is never left unnamed.
String someNames(List<String> names) {
  if (names.length < 2) return names.join();
  if (names.length > 5) {
    return '${names.take(4).join(', ')} and ${names.length - 4} more';
  }
  return '${names.take(names.length - 1).join(', ')} and ${names.last}';
}

Future<bool> _confirmDelete(
  BuildContext context, {
  required String title,
  required String text,
}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(text),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('confirm-delete'),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return yes ?? false;
}
