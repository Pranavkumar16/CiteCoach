class TaskTime {
  final DateTime? at;
  final bool daily;
  const TaskTime(this.at, this.daily);
  static final _day = RegExp(
      r'\b(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b');
  static final _number = RegExp(
      r'\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)\b');
  static final _clock = RegExp(
      r'\b(\d{1,2})(?::([0-5]\d))?\s*(am|pm)\b|\b([01]?\d|2[0-3]):([0-5]\d)\b');
  static final _interval = RegExp(r'\bin (\d+) (minute|hour|day)s?\b');
  static final _repeat = RegExp(r'\b(daily|every day|each day)\b');
  static final _action = RegExp(
      r'\b(remind|due|will|must|deadline|submit|review|follow up|schedule|prepare|send|finish|pay|expires?|complete|call|practice|practise|todo|task|deliver|check|meet|book|meeting|renew|action)\b',
      caseSensitive: false);
  static bool request(String input) => RegExp(
          r'^(?:please )?(?:remind me|set (?:a )?reminder|create (?:a )?reminder|schedule (?:a )?reminder)\b',
          caseSensitive: false)
      .hasMatch(input.trim());
  static List<String> suggestions(String input) {
    final out = <String>{};
    for (final line in input.split(RegExp(
        r'[\n;•]+|(?<=[.!?])\s+|\s+and\s+(?=remind me|schedule a)',
        caseSensitive: false))) {
      final s =
          line.replaceFirst(RegExp(r'^\s*(?:[-*]|\d+[.)])\s*'), '').trim();
      if (s.length < 4 || s.length > 320 || s.endsWith(':')) continue;
      if (_action.hasMatch(s) ||
          _day.hasMatch(s.toLowerCase()) ||
          _repeat.hasMatch(s.toLowerCase())) out.add(s);
      if (out.length == 15) break;
    }
    return out.toList();
  }

  static TaskTime parse(String input, DateTime now) {
    final s = input
        .toLowerCase()
        .replaceAllMapped(RegExp(r'\b([ap])\.?\s*m\b\.?'), (m) => '${m[1]}m')
        .replaceAllMapped(
            _number,
            (m) => (1 +
                    [
                      'one',
                      'two',
                      'three',
                      'four',
                      'five',
                      'six',
                      'seven',
                      'eight',
                      'nine',
                      'ten',
                      'eleven',
                      'twelve'
                    ].indexOf(m[0]!))
                .toString());
    final daily = _repeat.hasMatch(s);
    final interval = _interval.firstMatch(s);
    if (interval != null) {
      final n = int.tryParse(interval[1]!) ?? 0;
      if (n > 0 && n <= 3650)
        return TaskTime(
            now.add(Duration(
                minutes: n *
                    (interval[2] == 'day'
                        ? 1440
                        : interval[2] == 'hour'
                            ? 60
                            : 1))),
            daily);
    }
    final match = _clock.firstMatch(s);
    final day = _day.firstMatch(s)?[0];
    final date = RegExp(r'\b(20\d\d)-(\d\d)-(\d\d)\b').firstMatch(s);
    if (match == null && day == null && date == null && !daily)
      return const TaskTime(null, false);
    int hour = 9, minute = 0;
    if (match != null) {
      if (match[1] != null) {
        final h = int.parse(match[1]!);
        if (h < 1 || h > 12) return TaskTime(null, daily);
        hour = h % 12 + (match[3] == 'pm' ? 12 : 0);
        minute = int.parse(match[2] ?? '0');
      } else {
        hour = int.parse(match[4]!);
        minute = int.parse(match[5]!);
      }
    }
    int offset = 0;
    if (day == 'tomorrow') offset = 1;
    const days = [
      'monday',
      'tuesday',
      'wednesday',
      'thursday',
      'friday',
      'saturday',
      'sunday'
    ];
    if (day != null && days.contains(day))
      offset = (days.indexOf(day) + 1 - now.weekday) % 7;
    var at = DateTime(now.year, now.month, now.day + offset, hour, minute);
    if (date != null) {
      final dt = DateTime.tryParse(date[0]!);
      if (dt == null || !dt.toIso8601String().startsWith(date[0]!))
        return TaskTime(null, daily);
      at = DateTime(dt.year, dt.month, dt.day, hour, minute);
    } else if (!at.isAfter(now) && day != 'today') {
      at = DateTime(
          now.year, now.month, now.day + (day == null ? 1 : 7), hour, minute);
    }
    return TaskTime(at, daily);
  }
}
