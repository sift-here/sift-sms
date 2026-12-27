import 'package:flutter/material.dart';

import '../../data/db.dart';
import '../../../../shell/look/look.dart';
import '../sender_row.dart';

/// Finds the [words] in a text: any case, longest word first where two
/// overlap. Null when there are none.
RegExp? wordsPattern(List<String> words) {
  if (words.isEmpty) return null;
  final sorted = [...words]..sort((a, b) => b.length.compareTo(a.length));
  return RegExp(
    sorted.map(RegExp.escape).join('|'),
    caseSensitive: false,
    unicode: true,
  );
}

/// [text] split into runs, each marked whether it is a match of [pattern].
List<(String, bool)> highlightParts(String text, RegExp? pattern) {
  if (pattern == null) return [(text, false)];
  final parts = <(String, bool)>[];
  var at = 0;
  for (final m in pattern.allMatches(text)) {
    if (m.end == m.start) continue;
    if (m.start > at) parts.add((text.substring(at, m.start), false));
    parts.add((text.substring(m.start, m.end), true));
    at = m.end;
  }
  if (at < text.length) parts.add((text.substring(at), false));
  return parts;
}

/// [text] starting a little before its first match, so the match is in the
/// lines a result shows; "…" marks a cut start. Unchanged when the
/// match is near the start or there is none.
String aroundFirstMatch(String text, RegExp? pattern, {int lead = 30}) {
  final first = pattern?.firstMatch(text);
  if (first == null || first.start <= lead + 10) return text;
  var from = first.start - lead;
  // Start on a word: after the next space, unless that skips the match.
  final space = text.indexOf(' ', from);
  if (space != -1 && space < first.start) {
    from = space + 1;
  } else if (_isLowSurrogate(text.codeUnitAt(from))) {
    from--; // never split an emoji in two: Flutter can't draw half a pair
  }
  return '…${text.substring(from)}';
}

bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;

/// One search hit: avatar · sender · the text around the match,
/// matches bolded in both · time · a star when starred.
class SearchTile extends StatelessWidget {
  const SearchTile({
    super.key,
    required this.row,
    required this.pattern,
    required this.onTap,
  });

  final SearchRow row;

  /// The typed words ([wordsPattern]).
  final RegExp? pattern;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = row.message;
    final body = aroundFirstMatch(SenderRow.oneLine(m.snippet), pattern);
    // Bold and in full ink, on quieter text: seen without colour.
    final hit = TextStyle(
      fontWeight: FontWeight.w700,
      color: Look.of(context).ink,
    );
    List<TextSpan> spans(String text) => [
      for (final (part, isHit) in highlightParts(text, pattern))
        TextSpan(text: part, style: isHit ? hit : null),
    ];
    return SenderRow(
      contactName: m.contactName,
      senderKey: m.senderKey,
      title: TextSpan(children: spans(m.title)),
      text: TextSpan(
        children: [
          if (m.type != 1) TextSpan(text: outgoingPrefix(m.type)),
          ...spans(body),
        ],
      ),
      date: m.date,
      lines: 3,
      end: m.starred ? const StarMark() : null,
      onTap: onTap,
    );
  }
}
