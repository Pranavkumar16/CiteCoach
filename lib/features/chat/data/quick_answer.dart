/// Direct document lookups. Only quote complete lines from stored pages.
class QuickAnswer {
  final String text;
  final Map<int, String> evidence;
  QuickAnswer(this.text, this.evidence);
  static String normalize(String q) => q
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
      .replaceAll(RegExp(r' +'), ' ')
      .trim();
  static bool topic(String q) => const {
        'what is this document about',
        'main topic',
        'what is the main topic',
        'what is the main topic of this document'
      }.contains(normalize(q));
  static bool vegetarian(String q) => RegExp(
          r'^(?:(?:list|show|show me|any|what are|what are the|are there any) )?(?:veg|vegetarian)(?: options?| dishes| items?| food| choices?)?(?: available)?$')
      .hasMatch(normalize(q));
  static final label = RegExp(r'\b(?:veg|vegetarian)\b', caseSensitive: false);
  static final unsafe = RegExp(
      r'\b(?:non|not|no|chicken|beef|pork|fish|prawn\w*|shrimp|seafood|mutton|lamb|duck|bacon|meat|egg\w*|oyster|crab|contains|except|without|unavailable|add|optional|only if)\b|\bnonveg\w*|[?]',
      caseSensitive: false);
  static final foods = RegExp(
      r'\b(?:soups?|noodles?|biryani|rice|pizza|pastas?|salads?|burgers?|desserts?|starters?|drinks?|curr(?:y|ies)|sandwiches|dosa|paneer|dumplings?|wraps?|appetizers?|sides|breads?|thali|kebabs?)\b',
      caseSensitive: false);
  static String? field(String q) {
    final clean = normalize(q);
    const aliases = {
      'when is payment due': 'due date',
      'when is the payment due': 'due date',
      'when is this invoice due': 'due date',
      'how much do i owe': 'amount due',
      'what is the balance due': 'amount due',
      'when does this expire': 'expiry date',
      'when does the contract expire': 'expiry date',
    };
    if (aliases.containsKey(clean)) return aliases[clean];
    final name = clean.replaceFirst(
        RegExp(r'^(?:what is |what s |show |find |when is )?(?:the )?'), '');
    return const {
      'due date',
      'invoice number',
      'invoice date',
      'total amount',
      'amount due',
      'deadline',
      'reference number',
      'expiry date',
      'order number',
      'start date',
      'end date',
      'payment terms',
      'payment date',
      'purchase order',
      'registration number',
      'effective date',
      'contract number',
      'valid until',
      'application deadline',
      'submission deadline',
      'invoice total',
      'tax amount',
      'delivery date',
      'subtotal',
      'payment method',
      'billing period',
      'policy number',
      'account number',
      'renewal date',
      'notice period',
      'interest rate',
      'invoice no',
      'order id',
      'booking reference'
    }.contains(name)
        ? name
        : null;
  }

  static Iterable<String> fieldLines(String field, String text) sync* {
    final pattern = field.split(' ').map(RegExp.escape).join(r'\s+');
    final match =
        RegExp('^' + pattern + r'\s*[:#–-]\s*\S', caseSensitive: false);
    for (final raw in text.split(RegExp(r'[\r\n]+'))) {
      final line = raw.trim();
      if (line.length <= 150 && match.hasMatch(line)) yield line;
    }
  }

  static QuickAnswer? find(String query, Map<int, String> pages) {
    final labelName = field(query);
    if (labelName != null) {
      final lines = <String>[];
      final evidence = <int, String>{};
      for (final page in pages.entries) {
        for (final line in fieldLines(labelName, page.value)) {
          evidence[page.key] = line;
          lines.add('$line [Page ${page.key}]');
          if (lines.length >= 6) break;
        }
        if (lines.length >= 6) break;
      }
      if (lines.isNotEmpty)
        return QuickAnswer(
            'Matching document lines\n\n${lines.join("\n")}', evidence);
      return null;
    }
    final veg = vegetarian(query);
    if (!veg && !topic(query)) return null;
    final groups = <String, int>{};
    final sources = <int, String>{};
    final entries = <String, String>{};
    int prices = 0;
    bool menu = false;
    for (final page in pages.entries) {
      final text = page.value;
      menu = menu || RegExp(r'\bmenu\b', caseSensitive: false).hasMatch(text);
      prices += RegExp(
              r'(?:[$₹£€]|\b(?:SGD|INR|Rs\.?))\s*\d+|\b\d{1,4}\.\d\d\b',
              caseSensitive: false)
          .allMatches(text)
          .take(4)
          .length;
      for (final hit in foods.allMatches(text)) {
        final word = hit[0]!.toLowerCase();
        if (groups.length < 4) groups.putIfAbsent(word, () => page.key);
      }
      if (!veg) continue;
      for (final source in text.split(RegExp(r'[\n\r•]+'))) {
        final line = source.trim().replaceAll(RegExp(r'\s+'), ' ');
        if (line.length > 100 ||
            line.length < 5 ||
            !label.hasMatch(line) ||
            unsafe.hasMatch(line)) continue;
        if (!RegExp(r'[a-z]{3}', caseSensitive: false)
            .hasMatch(line.replaceAll(label, ''))) continue;
        if (RegExp(r'^(?:veg|vegetarian)\s+(?:options?|items?|dishes|menu)\W*$',
                caseSensitive: false)
            .hasMatch(line)) continue;
        if (entries.length >= 8) break;
        final key = line.toLowerCase();
        if (entries.containsKey(key)) continue;
        entries[key] = '• $line [Page ${page.key}]';
        sources.putIfAbsent(page.key, () => line);
      }
    }
    if (!menu && (prices < 2 || groups.isEmpty)) return null;
    if (veg) {
      if (entries.isEmpty) return null;
      return QuickAnswer(
          'Menu lines marked veg or vegetarian\n\n${entries.values.join("\n")}\n\nCheck ingredients with the restaurant.',
          sources);
    }
    if (groups.length < 2 || (!menu && prices < 3)) return null;
    final details = <String>[];
    for (final e in groups.entries) {
      sources.putIfAbsent(e.value, () => e.key);
      details.add('${e.key} [Page ${e.value}]');
    }
    return QuickAnswer(
        'This looks like a food menu. It lists ${details.take(details.length - 1).join(", ")} and ${details.last}.',
        sources);
  }
}
