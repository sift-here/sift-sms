import 'package:flutter/material.dart';

import '../../data/sms_app.dart';
import '../app_name.dart';
import '../../../../shell/look/look.dart';
import '../../../../shell/look/parts.dart';

/// The text box at the bottom of a conversation and of a new message: the SIM
/// when the phone has two, the text, Send.
class ReplyBar extends StatefulWidget {
  const ReplyBar({
    super.key,
    required this.app,
    required this.address,
    this.subId,
    this.initialText = '',
    this.onSent,
    this.autofocus = false,
  });

  final SmsApp app;

  /// Who the message goes to; null or blank disables Send.
  final String? address;

  /// The SIM to start on (the one the conversation's last message used);
  /// null: the phone's default SMS SIM.
  final int? subId;
  final String initialText;
  final bool autofocus;

  /// After the message is handed to the phone (stored as sending).
  final ValueChanged<int>? onSent;

  @override
  State<ReplyBar> createState() => ReplyBarState();
}

class ReplyBarState extends State<ReplyBar> {
  late final _text = TextEditingController(text: widget.initialText);
  List<SimCard> _sims = const [];
  int? _subId;
  bool _sending = false;

  /// The user picked a SIM here; a new [ReplyBar.subId] no longer moves it.
  bool _picked = false;

  @override
  void initState() {
    super.initState();
    _subId = widget.subId;
    _loadSims();
  }

  @override
  void didUpdateWidget(ReplyBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_picked && widget.subId != oldWidget.subId && widget.subId != null) {
      setState(() => _subId = widget.subId);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadSims() async {
    List<SimCard> sims;
    int? fallback;
    try {
      sims = await widget.app.sims();
      fallback = await widget.app.defaultSubId();
    } on Object {
      return; // no SIM list: send on the default SIM
    }
    if (!mounted) return;
    setState(() {
      _sims = sims;
      final known = sims.any((s) => s.subId == _subId);
      if (!known) {
        _subId = sims.any((s) => s.subId == fallback)
            ? fallback
            : (sims.isEmpty ? null : sims.first.subId);
      }
    });
  }

  void _nextSim() {
    if (_sims.length < 2) return;
    final at = _sims.indexWhere((s) => s.subId == _subId);
    setState(() {
      _picked = true;
      _subId = _sims[(at + 1) % _sims.length].subId;
    });
  }

  Future<void> _send() async {
    final to = widget.address?.trim() ?? '';
    final body = _text.text.trim();
    if (to.isEmpty || body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final id = await widget.app.send(to, body, subId: _subId);
      _text.clear();
      widget.onSent?.call(id);
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Could not send. Is $siftSms your SMS app?'),
            ),
          );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final text = Theme.of(context).textTheme;
    final sim = _sims.where((s) => s.subId == _subId).firstOrNull;
    final box = OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: look.act, width: 1.5),
    );
    return Foot(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_sims.length > 1 && sim != null)
              Tooltip(
                message: 'Send from ${sim.label}. Tap to switch',
                child: TextButton(
                  key: const ValueKey('sim-chip'),
                  style: TextButton.styleFrom(
                    foregroundColor: look.ink2,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    textStyle: text.labelMedium,
                  ),
                  onPressed: _nextSim,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sim_card_outlined, size: 24),
                      Text('${sim.slot + 1}'),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: TextField(
                key: const ValueKey('reply-field'),
                controller: _text,
                autofocus: widget.autofocus,
                minLines: 1,
                // Large lines: fewer of them, or Send goes under the keyboard.
                maxLines: largeText(context) ? 3 : 5,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                style: text.bodyLarge,
                decoration: InputDecoration(
                  // Larger text has no room for the SIM's name; its number
                  // is beside the box.
                  hintText:
                      sim == null || _sims.length < 2 || largerText(context)
                      ? 'Text message'
                      : 'Text message · ${sim.label}',
                  hintStyle: text.bodyLarge?.copyWith(color: look.ink2),
                  hintMaxLines: 1,
                  filled: true,
                  fillColor: look.card,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: box,
                  enabledBorder: box,
                  focusedBorder: box,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: 'Send',
              child: FilledButton(
                key: const ValueKey('send'),
                onPressed:
                    _sending ||
                        _text.text.trim().isEmpty ||
                        (widget.address?.trim().isEmpty ?? true)
                    ? null
                    : _send,
                child: _sending
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send, semanticLabel: 'Send'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
