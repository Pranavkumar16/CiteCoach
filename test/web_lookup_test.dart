import 'package:citecoach/features/thinkly/web_lookup.dart';
import 'package:citecoach/features/thinkly/web_page.dart';
import 'package:flutter_test/flutter_test.dart';

class TestLookup extends WebLookup {
  bool blocked = false;
  @override
  Future<List<SearchHit>> find(String q) async => [
        SearchHit(Uri.parse('https://example.org/test'), 'News',
            'Sample search snippet for an unavailable page.')
      ];
  @override
  Future<WebPage> read(Uri uri) async {
    if (blocked) throw const FormatException('Denied');
    return WebPage(
        uri, 'Schedule', 'Our hours are from nine to five on weekdays.');
  }
}

void main() {
  test('Explicit links are separated from local questions', () {
    final link = LinkQuestion.parse('What does https://muse.ai do?')!;
    expect(link.uri.host, 'muse.ai');
    expect(link.question, contains('What does'));
    expect(link.question, isNot(contains('muse.ai')));
    expect(LinkQuestion.parse('muse.ai')!.uri.scheme, 'https');
    expect(LinkQuestion.parse('Tell me about AI'), isNull);
    expect(
        () => LinkQuestion.parse('https://localhost/'), throwsFormatException);
  });
  test('Read organic public results, excluding ads and Wikipedia', () {
    final hits = searchHits('''
   <div class="result result--ad"><a class="result__a" href="https://ads.example.org">Ad</a></div>
   <div class="result"><a class="result__a" href="https://en.wikipedia.org/wiki/A">A</a></div>
   <div class="result"><a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fexample.org%2Fnews">News</a></div>
   ''');
    expect(hits.single.uri.toString(), 'https://example.org/news');
    expect(
        searchHits(
                '<rss><channel><item><title>Title</title><link>https://example.org/item</link></item></channel></rss>',
                rss: true)
            .single
            .uri
            .path,
        '/item');
    expect(searchHits('<html>Access denied</html>'), isEmpty);
  });
  test('Use fetched text first and label snippet-only evidence', () async {
    final lookup = TestLookup();
    final answer = await lookup.search('hours', (_) {});
    expect(answer.sources, contains('https://example.org/test'));
    expect(answer.prompt('hours'), contains('nine to five'));
    lookup.blocked = true;
    final fallback = await lookup.search('hours', (_) {});
    expect(fallback.sources, contains('Search snippets'));
    expect(fallback.prompt('hours'), isNot(contains('nine to five')));
  });
}
