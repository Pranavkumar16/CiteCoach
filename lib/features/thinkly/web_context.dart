import 'package:intl/intl.dart';
import 'web_page.dart';

/// A single running question per Ask screen. Only questions already submitted
/// with Web enabled enter here. Never include model answers or private notes.
class WebContext {
  String? _topic;
  void clear() => _topic = null;

  static final _area = RegExp(
      r'\b(?:singapore|sgd|sg|india|inr|usa|united states|usd)\b',
      caseSensitive: false);
  static final _purity = RegExp(
      r'\b(?:[12]\d\s*(?:k|karats?|carats?)|916|999)\b',
      caseSensitive: false);
  static final _unit = RegExp(
      r'\b(?:(?:per|for)\s+)?(?:\d+(?:\.\d+)?\s*)?(?:grams?|gm|g|kg|kilograms?|oz|(?:troy )?ounces?)\b',
      caseSensitive: false);
  static final _prefix = RegExp(
      r'^(?:in|near|around|for|per|with|without|from|under|at|during|and|also|what about|how about|what if|only|convert to)\s+',
      caseSensitive: false);
  static final _short = RegExp(
      r'^(?:today|now|tomorrow|yesterday|this week|this month|more details|tell me more|explain further|why|how much|what else|latest|pricing|cost|price|examples|advantages|disadvantages)\s*[?!.]*$',
      caseSensitive: false);
  String resolve(String raw) {
    final input = raw.trim();
    final prev = _topic;
    final clean = input.replaceFirst(RegExp(r'[?.!]+$'), '');
    final fragment = clean
        .replaceAll(_area, '')
        .replaceAll(_purity, '')
        .replaceAll(_unit, '')
        .trim();
    final follow = prev != null &&
        input.length <= 95 &&
        (_prefix.hasMatch(input) ||
            _short.hasMatch(input) ||
            fragment.isEmpty ||
            RegExp(r'\b(it|its|that|these|them|those|there)\b',
                    caseSensitive: false)
                .hasMatch(input));
    var next = input;
    if (follow) {
      var base = prev.replaceFirst(RegExp(r'[?.!]+$'), '');
      final addition = clean.replaceFirst(
          RegExp(r'^(?:and |also |what about |how about )',
              caseSensitive: false),
          '');
      if (_area.hasMatch(addition)) {
        base = base.replaceAll(_area, ' ').replaceAll(
            RegExp(r'\b(?:in|for|near|to)\s*$', caseSensitive: false), '');
      }
      if (_purity.hasMatch(addition)) base = base.replaceAll(_purity, ' ');
      if (_unit.hasMatch(addition)) base = base.replaceAll(_unit, ' ');
      if (RegExp(r'^(?:today|tomorrow|yesterday)$', caseSensitive: false)
          .hasMatch(addition)) {
        base = base.replaceAll(
            RegExp(r'\b(today|tomorrow|yesterday)\b', caseSensitive: false),
            '');
      }
      next = '$base $addition'.replaceAll(RegExp(r'\s+'), ' ').trim();
    }
    _topic = next.length <= 500 ? next : input;
    return _topic!;
  }
}

/// Display a dated spot reference rather than letting a model invent a quote.
class GoldRequest {
  final String market, code, currency, path;
  final int offset;
  final String question;
  GoldRequest(this.question, this.market, this.code, this.currency, this.path,
      this.offset);
  Uri get uri => Uri.https('www.goldrate24.com', '/gold-prices/$path/');
  static GoldRequest? parse(String q) {
    final s = q.toLowerCase();
    if (!RegExp(r'\bgold\b').hasMatch(s) ||
        !RegExp(r'\b(prices?|rates?|worth|how much|cost|quotes?|today|spot|current|now)\b')
            .hasMatch(s)) return null;
    if (RegExp(
            r'\b(why|explain|history|historical|last|tomorrow|yesterday|forecast|predict|compare|stock|etf|silver|rose|fell|rising|falling|20\d\d)\b')
        .hasMatch(s)) return null;
    if (RegExp(r'\b(singapore|sgd|sg)\b').hasMatch(s))
      return GoldRequest(
          q, 'Singapore', 'SGD', 'Singapore Dollar', 'asia/singapore', 480);
    if (RegExp(r'\b(india|inr)\b').hasMatch(s))
      return GoldRequest(q, 'India', 'INR', 'Indian Rupee', 'asia/india', 330);
    if (RegExp(r'\b(usd|usa|united states)\b').hasMatch(s) ||
        !RegExp(r'\b(in|near|at|for)\s+[a-z]+').hasMatch(s) &&
            s
                .replaceAll(
                    RegExp(
                        r"\b(the|what|is|s|give|me|show|tell|please|latest|live|gold|prices?|rates?|worth|how|much|cost|quotes?|today|spot|current|now|of|right|per|grams?|g|gm|kg|oz|troy|ounces?|\d+k|\d+)\b|[^a-z0-9]"),
                    '')
                .isEmpty) {
      return GoldRequest(
          q, 'US', 'USD', 'U.S. Dollar', 'north-america/united_states', 0);
    }
    return null;
  }

  String get unavailable =>
      'I couldn’t verify a recent $code gold price for $market. Please retry later.\n\nSource checked\n$uri';
  String? format(WebPage page, DateTime now) {
    if (page.uri != uri) return null;
    final text = page.text.replaceAll(RegExp(r'\s+'), ' ');
    final stamp = RegExp(
            r'Last\s*Update\s*:\s*(?:[a-z]+\s+)?(\d{1,2} [a-z]+ \d{4}),?\s*(\d{1,2}:\d\d)\s*(am|pm),?\s*GMT',
            caseSensitive: false)
        .firstMatch(text);
    if (stamp == null) return null;
    final DateTime utc;
    try {
      utc = DateFormat('d MMMM yyyy h:mm a', 'en_US').parseStrict(
          '${stamp[1]} ${stamp[2]} ${stamp[3]!.toUpperCase()}', true);
    } on FormatException {
      return null;
    }
    final age = now.toUtc().difference(utc);
    if (age.isNegative || age > const Duration(hours: 24)) return null;
    final tail = text.substring(stamp.end).trimLeft();
    final m = RegExp(
            r'^([0-9,]+\.\d{1,4})\s*' +
                RegExp.escape(currency) +
                r'\s*/\s*Ounce\b',
            caseSensitive: false)
        .firstMatch(tail);
    if (m == null) return null;
    final oz = double.tryParse(m[1]!.replaceAll(',', ''));
    if (oz == null || !oz.isFinite || oz <= 0) return null;
    final q = question.toLowerCase();
    final purity =
        RegExp(r'\b(\d{1,2})\s*(?:k|karats?|carats?)\b').firstMatch(q);
    final karat = purity != null
        ? int.parse(purity[1]!)
        : q.contains('916')
            ? 22
            : 24;
    if (karat < 1 || karat > 24) return null;
    final unit = RegExp(
            r'\b(?:(\d+(?:\.\d+)?)\s*)?(grams?|gm|g|kg|kilograms?|oz|(?:troy )?ounces?)\b')
        .firstMatch(q);
    final amount = double.tryParse(unit?[1] ?? '1') ?? 1;
    if (amount <= 0 || amount > 1000000) return null;
    final label = unit?[2] ?? (code == 'USD' ? 'oz' : 'g');
    final ounce = label.contains('ounce') || label == 'oz';
    final kilo = label.startsWith('k');
    final weight = ounce ? 1.0 : (kilo ? 1000 : 1) / 31.1034768;
    final value = oz * weight * amount * karat / 24;
    final name = ounce
        ? 'troy oz'
        : kilo
            ? 'kg'
            : 'g';
    final quantity = NumberFormat('#,##0.####', 'en_US').format(amount);
    final price = NumberFormat('#,##0.00', 'en_US').format(value);
    final time = DateFormat('d MMM yyyy, HH:mm', 'en_US')
        .format(utc.add(Duration(minutes: offset)));
    final zone = code == 'SGD'
        ? 'SGT'
        : code == 'INR'
            ? 'IST'
            : 'UTC';
    return '$market gold · ${karat}K\n$code $price for $quantity $name\n\nSpot estimate from the $code ounce rate. Retail prices can differ.\nSource updated $time $zone\n\nGoldRate24\n$uri';
  }
}
