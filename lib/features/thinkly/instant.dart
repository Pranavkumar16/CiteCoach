/// Only handle unambiguous arithmetic. Other input stays in normal chat.
String? instantAnswer(String input) {
  final m = RegExp(
          r'^(?:(?:what is|calculate)\s+)?(-?\d{1,7})\s*([+×x*/÷-])\s*(-?\d{1,7})\s*\??$',
          caseSensitive: false)
      .firstMatch(input.trim());
  if (m == null) return null;
  final a = int.parse(m[1]!), b = int.parse(m[3]!);
  switch (m[2]) {
    case '+':
      return '${a + b}';
    case '-':
      return '${a - b}';
    case '/':
    case '÷':
      if (b == 0) return 'Division by zero is undefined.';
      if (a % b == 0) return '${a ~/ b}';
      return '≈ ${(a / b).toStringAsPrecision(8)}';
    default:
      return '${a * b}';
  }
}
