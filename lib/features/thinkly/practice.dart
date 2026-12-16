import 'dart:math';

enum Topic { mixed, addition, subtraction, multiplication, division }

class Problem {
  final int a, b, answer;
  final String sign;
  const Problem(this.a, this.sign, this.b, this.answer);
  String get question => '$a $sign $b';
}

/// Arithmetic is computed locally, so answer keys never rely on generated text.
List<Problem> makePaper(int level, Topic topic, int count, Random random) {
  if (level < 1 || level > 3 || count < 1 || count > 30) {
    throw ArgumentError('Choose Primary 1–3 and up to 30 questions.');
  }
  final limit = [0, 20, 100, 1000][level];
  final questions = <String, Problem>{};
  for (int n = 0; n < 2000 && questions.length < count; n++) {
    final op = topic == Topic.mixed
        ? Topic.values[1 + random.nextInt(level == 1 ? 2 : 4)]
        : topic;
    final a = random.nextInt(limit - 1) + 1;
    final b = 1 + random.nextInt(limit - a);
    final tables = level == 1
        ? [2, 5, 10]
        : level == 2
            ? [2, 3, 4, 5, 10]
            : [2, 3, 4, 5, 6, 7, 8, 9, 10];
    final x = 1 + random.nextInt(10), y = tables[random.nextInt(tables.length)];
    final item = switch (op) {
      Topic.addition => Problem(a, '+', b, a + b),
      Topic.subtraction => Problem(a + b, '-', a, b),
      Topic.multiplication => Problem(x, 'x', y, x * y),
      Topic.division => Problem(x * y, '/', y, x),
      _ => throw StateError('Unknown operation')
    };
    questions[item.question] = item;
  }
  if (questions.length != count)
    throw StateError('Unable to create enough questions.');
  return questions.values.toList();
}

String extractActions(String source) {
  final matches = RegExp(
      r'\b(?:todo|to do|action|assigned|must|will|due|review|draft|test|design|prepare|submit|send|approve|approval|follow up|complete|finalise|schedule|deliver|update|fix|set up)\b|☐',
      caseSensitive: false);
  final items = source
      .split(RegExp(r'\n+|(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where(matches.hasMatch)
      .toSet();
  return items.map((s) => '• $s').join('\n');
}
