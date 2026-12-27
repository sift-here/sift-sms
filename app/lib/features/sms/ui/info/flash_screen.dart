import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../../data/sms_repository.dart';
import '../app_name.dart';
import '../inbox/message_tile.dart';
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';

/// Every flash SMS Sift SMS has kept, newest first. Tapping one
/// opens its conversation at that message, where it is marked "Flash".
class FlashScreen extends StatefulWidget {
  const FlashScreen({
    super.key,
    required this.repository,
    required this.openMessage,
  });

  final SmsRepository repository;
  final void Function(MessageRow row) openMessage;

  @override
  State<FlashScreen> createState() => _FlashScreenState();
}

class _FlashScreenState extends State<FlashScreen> {
  late final Future<List<MessageRow>> _rows = widget.repository.flashMessages();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Flash messages')),
      body: FutureBuilder<List<MessageRow>>(
        future: _rows,
        builder: (context, snap) {
          final rows = snap.data;
          if (snap.hasError) {
            return const EmptyPage(
              EmptyCard(
                icon: Icons.flash_on,
                title: 'Can’t read the flash messages',
              ),
            );
          }
          if (rows == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (rows.isEmpty) {
            return const EmptyPage(
              EmptyCard(icon: Icons.flash_on, title: 'No flash messages'),
            );
          }
          return ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 16),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  'Flash messages show once. $siftSms keeps them here.',
                  style: TextStyle(color: Look.of(context).ink2),
                ),
              ),
              WhiteCard(
                indent: pastTile,
                children: [
                  for (final m in rows)
                    MessageTile(
                      key: ValueKey(('flash', m.id, m.date)),
                      row: m,
                      onTap: () => widget.openMessage(m),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
