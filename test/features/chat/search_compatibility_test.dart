import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/processing/data/bm25_service.dart';
import '../../../tool/document_benchmark/old18.dart' as old;

void main() {
  test('Build 18 literal scores and page order survive indexed search', () {
    final before = old.BM25Service(), after = BM25Service();
    final corpus = List.generate(
        100,
        (i) => [
              'invoice due',
              'deadline cost',
              'refund invoice',
              'cost invoice',
              'price cancellation',
              'fee invoice'
            ][i % 6]);
    final x = before.buildIndex([
      for (var i = 0; i < corpus.length; i++)
        old.IndexableChunk(
            id: 120 - i, text: corpus[i], pageNumber: i + 1, chunkIndex: i)
    ]);
    final y = after.buildIndex([
      for (var i = 0; i < corpus.length; i++)
        IndexableChunk(
            id: 120 - i, text: corpus[i], pageNumber: i + 1, chunkIndex: i)
    ]);
    for (final q in [
      'refund',
      'cost',
      'invoice invoice cost',
      'cost due',
      'due cost',
      'fee cancellation price',
      'What is the deadline?',
      'notfound'
    ]) {
      final expected = before.search(x, q);
      final actual = after.search(y, q);
      expect(actual.map((e) => e.chunk.pageNumber),
          expected.map((e) => e.chunk.pageNumber),
          reason: q);
      for (var i = 0; i < expected.length; i++) {
        expect(actual[i].score, closeTo(expected[i].score, 1e-10));
      }
    }
  });
}
