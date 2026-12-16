import 'task_time.dart';

/// Extract explicit English commitments from original notes only.
List<Map<String, Object>> commitments(String notes, DateTime now) {
  final seen = <String>{};
  final items = <Map<String, Object>>[];
  final action = RegExp(
    r'^(?:(?:action(?: item)?|todo|task|pending)\s*[:\-]\s*)?(?:([a-z]+(?: [a-z]+)?)\s+(?:will|must|should|needs? to|to|has to|shall)\s+|([a-z]+):\s*)?(submit|follow[ -]up|send|share|review|prepare|call|pay|complete|finish|deliver|check|schedule|book|renew|email|update|test|confirm|file|arrange|contact|organise|organize|draft|present|provide|finalise|finalize|sign|upload|fix|close|discuss|buy|collect|approve)\b',
    caseSensitive: false,
  );
  for (final raw in notes.split(
    RegExp(
      r'[\n;•]+|(?<=[.!?])\s+|\s+and\s+(?=[a-z]+ (?:will|must|needs? to) )',
      caseSensitive: false,
    ),
  )) {
    final s = raw
        .trim()
        .replaceFirst(RegExp(r'^(?:[-*]|\d+[.)])\s*'), '')
        .replaceFirst(RegExp(r'[.!]+$'), '')
        .trim();
    if (s.length < 5 ||
        s.length > 320 ||
        s.endsWith('?') ||
        RegExp(
          r"\b(not|never|completed|cancelled|canceled|done|already|won't|don't)\b",
          caseSensitive: false,
        ).hasMatch(s))
      continue;
    final m = action.firstMatch(s);
    if (m == null) continue;
    final who = m[1]?.toLowerCase() == 'we need'
        ? 'Unassigned'
        : m[1] ?? m[2] ?? 'Unassigned';
    final name = s.substring(m.end - m[3]!.length);
    if (name.length <= m[3]!.length) continue;
    final nextWeek = RegExp(r'\bnext week\b', caseSensitive: false).hasMatch(s);
    var due = nextWeek
        ? DateTime(now.year, now.month, now.day + 8 - now.weekday, 9)
        : TaskTime.parse(s, now).at;
    if (due != null &&
        due.difference(now).inDays == 6 &&
        due.weekday == now.weekday &&
        !nextWeek &&
        !s.toLowerCase().contains("next") &&
        RegExp(
          r"\b(monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b",
          caseSensitive: false,
        ).hasMatch(s)) {
      due = DateTime(now.year, now.month, now.day, due.hour, due.minute);
    }
    final title = who == 'Unassigned' ? name : '$who · $name';
    final key = title.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    if (seen.add(key))
      items.add({
        'key': key,
        'title': title,
        'owner': who,
        'due': due?.millisecondsSinceEpoch ?? 0,
      });
    if (items.length >= 100) break;
  }
  return items;
}
