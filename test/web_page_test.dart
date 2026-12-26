import 'dart:io';
import 'dart:isolate';
import 'package:citecoach/features/thinkly/web_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Public page filters, article extraction and local context', () async {
    for (final url in [
      'http://example.org',
      'https://localhost',
      'https://127.0.0.1',
      'https://username@example.org',
      'https://example.org:8080'
    ]) {
      try {
        publicPageUri(url);
        throw StateError(url);
      } on FormatException {}
    }
    for (final s in [
      '127.0.0.1',
      '192.168.0.1',
      '10.0.0.1',
      '169.254.1.2',
      '::1',
      'fc00::1',
      '::ffff:127.0.0.1'
    ]) {
      if (publicAddress(InternetAddress(s))) throw StateError(s);
    }
    final uri = publicPageUri('https://example.org/test#fragment');
    final p = await Isolate.run(() => parsePage(
        uri,
        '<title>Notes</title><nav>Menu</nav><article><p>Sample article body about blue birds and red flowers.</p><script>alert(1)</script><p>Visit at 9 am.</p></article>',
        false));
    if (p.text.contains('alert') ||
        p.text.contains('Menu') ||
        !p.prompt('Visit?').contains('9 am') ||
        p.uri.hasFragment) throw StateError(p.text);
  });
}
