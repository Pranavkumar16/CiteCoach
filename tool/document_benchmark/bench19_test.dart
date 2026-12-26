import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/processing/data/bm25_service.dart'
    as current;
import 'old18.dart' as old;

void main() {
  test('compare retrieval after indexing, 100 pages, ten chunks per page', () {
    final a = old.BM25Service(), b = current.BM25Service();
    String passage(int i) =>
        'Sample report paragraph section$i for category${i % 25} with details of application deadlines and contacts.';
    final x = a.buildIndex([
      for (int i = 0; i < 1000; i++)
        old.IndexableChunk(
            id: i, text: passage(i), pageNumber: i ~/ 10 + 1, chunkIndex: i)
    ]);
    final y = b.buildIndex([
      for (int i = 0; i < 1000; i++)
        current.IndexableChunk(
            id: i, text: passage(i), pageNumber: i ~/ 10 + 1, chunkIndex: i)
    ]);
    final qs = [for (int i = 0; i < 100; i++) 'section${i * 10 + 7}'];
    int run(bool fresh) {
      var sum = 0;
      final w = Stopwatch()..start();
      for (final q in qs) {
        sum += fresh
            ? b.search(y, q).single.chunk.id
            : a.search(x, q).single.chunk.id;
      }
      w.stop();
      expect(sum, 50200);
      return w.elapsedMicroseconds;
    }

    run(false);
    run(true);
    final before = <int>[], after = <int>[];
    for (int j = 0; j < 7; j++) {
      if (j.isEven) {
        before.add(run(false));
        after.add(run(true));
      } else {
        after.add(run(true));
        before.add(run(false));
      }
    }
    before.sort();
    after.sort();
    print('100 lookup batches, microseconds: build18=$before build19=$after');
  });
}
