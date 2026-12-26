const savedActions = {
  'Deadlines':
      'Find deadlines, due dates and submission dates. List each date with its task and owner. Mark missing owners as unassigned. Include the source page for each item.',
  'Meeting notes':
      'Extract decisions, action items and unresolved questions. Group tasks by owner and include any explicit due dates. Cite the source pages.',
  'Study cards':
      'Write up to five revision cards. Give a short question, answer and source page for each card. Use only facts stated in the documents.',
  'Compare terms':
      'Compare fees, payment terms, expiry dates and exceptions across files. Group by file and page. Flag conflicting terms and missing information.',
};

/// Prefer complete matching words over substrings such as "tax" in "taxi".
List<String> rankContext(List<String> rows, String query) {
  final token = RegExp(r'[a-z0-9]{3,}');
  Set<String> words(String s) =>
      token.allMatches(s.toLowerCase()).map((m) => m[0]!).toSet();
  final terms = words(query)
    ..removeAll({
      'the',
      'and',
      'this',
      'that',
      'for',
      'you',
      'what',
      'are',
      'please',
      'how',
      'can',
      'show',
      'tasks',
      'with',
      'from'
    });
  final completed = terms
      .intersection({'completed', 'finished', 'done', 'closed'}).isNotEmpty;
  final scored = rows.indexed.map((entry) {
    final line = entry.$2;
    final body = line.replaceFirst(RegExp(r'^(?:Fact: |Done · |Open · )'), '');
    final hits = words(body).intersection(terms).length;
    final priority = line.startsWith('Done · ') == completed ? 1 : 0;
    return (entry.$1, line, hits * 4 + priority);
  }).toList()
    ..sort(
        (a, b) => b.$3 != a.$3 ? b.$3.compareTo(a.$3) : a.$1.compareTo(b.$1));
  return scored.take(12).map((r) => r.$2).toList();
}
