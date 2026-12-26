class ReplyPolicy {
  static bool quick(String q, bool enabled) => enabled &&
      !RegExp(r'\b(detail(ed)?|thorough|code|essay|long|expand|compare|step.by.step|explain fully)\b',caseSensitive:false).hasMatch(q);

  static String prompt(String q, String history, String preference, bool fast) {
    final text = StringBuffer();
    // The shared system prompt already asks for brief answers.
    if (preference.isNotEmpty) text.writeln('Preferred style: $preference');
    if (history.isNotEmpty) text.writeln(history);
    text.write('Question: $q');
    return text.toString();
  }
}
