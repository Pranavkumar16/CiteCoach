import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provider for the BM25 service.
final bm25ServiceProvider = Provider<BM25Service>((ref) {
  return BM25Service();
});

/// BM25 (Okapi BM25) retrieval service for document search.
///
/// Replaces neural embeddings with a proven information retrieval algorithm
/// that requires no model download. BM25 is used by Elasticsearch, Lucene,
/// and most production search engines.
///
/// Advantages:
/// - No model required (works instantly offline)
/// - Extremely fast (microseconds per query)
/// - Production-proven for decades
/// - Excellent for keyword-heavy academic text
class BM25Service {
  BM25Service();

  /// BM25 tuning parameters.
  /// k1 controls term frequency saturation (1.2-2.0 typical).
  static const double k1 = 1.5;

  /// b controls document length normalization (0.75 typical).
  static const double b = 0.75;

  /// Build a BM25 index from a list of text chunks.
  ///
  /// Returns a [BM25Index] that can be used for fast retrieval.
  BM25Index buildIndex(List<IndexableChunk> chunks) {
    debugPrint('BM25Service: Building index for ${chunks.length} chunks');

    final tokenizedDocs = <int, List<String>>{};
    final docLengths = <int, int>{};
    int totalLength = 0;

    // Tokenize all documents
    for (final chunk in chunks) {
      final tokens = _tokenize(chunk.text);
      tokenizedDocs[chunk.id] = tokens;
      docLengths[chunk.id] = tokens.length;
      totalLength += tokens.length;
    }

    final avgDocLength = chunks.isEmpty ? 1.0 : totalLength / chunks.length;

    // Compute document frequency for each term
    final docFrequency = <String, int>{};
    for (final tokens in tokenizedDocs.values) {
      final uniqueTerms = tokens.toSet();
      for (final term in uniqueTerms) {
        docFrequency[term] = (docFrequency[term] ?? 0) + 1;
      }
    }

    // Compute term frequencies per document
    final termFrequencies = <int, Map<String, int>>{};
    final postings = <String, List<int>>{};
    for (final entry in tokenizedDocs.entries) {
      final tf = <String, int>{};
      for (final token in entry.value) {
        tf[token] = (tf[token] ?? 0) + 1;
      }
      for (final term in tf.keys) {
        (postings[term] ??= []).add(entry.key);
      }
      termFrequencies[entry.key] = tf;
    }

    debugPrint(
        'BM25Service: Index built - ${chunks.length} docs, ${docFrequency.length} unique terms');

    return BM25Index(
      postings: postings,
      order: {for (var i = 0; i < chunks.length; i++) chunks[i].id: i},
      chunkCount: chunks.length,
      avgDocLength: avgDocLength,
      docFrequency: docFrequency,
      termFrequencies: termFrequencies,
      docLengths: docLengths,
      chunks: {for (final c in chunks) c.id: c},
    );
  }

  /// Score all documents against a query using BM25.
  ///
  /// Returns chunks sorted by relevance score (highest first).
  List<BM25Result> search(BM25Index index, String query, {int topK = 5}) {
    final queryTokens = _tokenize(query);
    if (queryTokens.isEmpty) return [];

    final scores = <int, double>{};
    final n = index.chunkCount;

    // Preserve repeated query terms and the original BM25 weights.
    for (final term in queryTokens) {
      final df = index.docFrequency[term] ?? 0;
      if (df == 0) continue;
      final idf = log((n - df + .5) / (df + .5) + 1);
      for (final id in index.postings?[term] ?? index.termFrequencies.keys) {
        final count = index.termFrequencies[id]?[term] ?? 0;
        if (count == 0) continue;
        final length = index.docLengths[id] ?? 1;
        final norm = count *
            (k1 + 1) /
            (count + k1 * (1 - b + b * length / index.avgDocLength));
        scores[id] = (scores[id] ?? 0) + idf * norm;
      }
    }

    // Restore the original chunk order before sorting so tied scores use
    // the same input order as the full scan, regardless of query word order.
    final sortedEntries = scores.entries.toList();
    if (queryTokens.length > 1 && sortedEntries.length > 1) {
      final order = index.order;
      if (order != null) {
        sortedEntries.sort((a, b) => order[a.key]!.compareTo(order[b.key]!));
      }
    }
    sortedEntries.sort((a, b) => b.value.compareTo(a.value));

    return sortedEntries.take(topK).map((entry) {
      final chunk = index.chunks[entry.key]!;
      return BM25Result(
        chunk: chunk,
        score: entry.value,
      );
    }).toList();
  }

  /// Explicit opt-in for chat after an unsuccessful literal search.
  String alternatives(String query) {
    final terms = _tokenize(query).toSet();
    return {
      for (final term in terms)
        for (final other in _related[term] ?? const <String>[])
          if (!terms.contains(other)) other
    }.join(' ');
  }

  static final _related = <String, List<String>>{
    for (final group in const [
      ['deadline', 'due'],
      ['expiry', 'expires', 'expiration'],
      ['cost', 'price', 'fee', 'fees'],
      ['refund', 'reimbursement'],
      ['cancellation', 'cancel', 'termination', 'terminate'],
      ['requirements', 'prerequisites'],
      ['risks', 'hazards'],
      ['benefits', 'advantages'],
      ['drawbacks', 'disadvantages'],
      ['causes', 'reasons'],
      ['effects', 'consequences'],
      ['definition', 'meaning'],
      ['example', 'examples'],
      ['author', 'writer'],
      ['aim', 'objective', 'purpose'],
    ])
      for (final word in group) word: group,
  };

  /// Tokenize text into normalized terms.
  ///
  /// Performs:
  /// - Lowercasing
  /// - Punctuation removal
  /// - Whitespace splitting
  /// - Stop word removal
  /// - Minimum length filtering (>= 2 chars)
  List<String> _tokenize(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}_\s]', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 2 && !_stopWords.contains(t))
        .toList();
  }

  /// Common English stop words to exclude from indexing.
  static const _stopWords = <String>{
    'the',
    'be',
    'to',
    'of',
    'and',
    'in',
    'that',
    'have',
    'it',
    'for',
    'not',
    'on',
    'with',
    'he',
    'as',
    'you',
    'do',
    'at',
    'this',
    'but',
    'his',
    'by',
    'from',
    'they',
    'we',
    'say',
    'her',
    'she',
    'or',
    'an',
    'will',
    'my',
    'one',
    'all',
    'would',
    'there',
    'their',
    'what',
    'so',
    'up',
    'out',
    'if',
    'about',
    'who',
    'get',
    'which',
    'go',
    'me',
    'when',
    'make',
    'can',
    'like',
    'time',
    'no',
    'just',
    'him',
    'know',
    'take',
    'people',
    'into',
    'year',
    'your',
    'good',
    'some',
    'could',
    'them',
    'see',
    'other',
    'than',
    'then',
    'now',
    'look',
    'only',
    'come',
    'its',
    'over',
    'think',
    'also',
    'back',
    'after',
    'use',
    'two',
    'how',
    'our',
    'work',
    'first',
    'well',
    'way',
    'even',
    'new',
    'want',
    'because',
    'any',
    'these',
    'give',
    'day',
    'most',
    'us',
    'is',
    'are',
    'was',
    'were',
    'been',
    'has',
    'had',
    'did',
    'does',
    'am',
  };
}

/// A chunk of text that can be indexed by BM25.
class IndexableChunk {
  const IndexableChunk({
    required this.id,
    required this.text,
    required this.pageNumber,
    required this.chunkIndex,
    this.startOffset = 0,
    this.endOffset = 0,
  });

  final int id;
  final String text;
  final int pageNumber;
  final int chunkIndex;
  final int startOffset;
  final int endOffset;
}

/// Pre-computed BM25 index for fast retrieval.
class BM25Index {
  const BM25Index({
    this.postings,
    this.order,
    required this.chunkCount,
    required this.avgDocLength,
    required this.docFrequency,
    required this.termFrequencies,
    required this.docLengths,
    required this.chunks,
  });

  final Map<String, List<int>>? postings;
  final Map<int, int>? order;
  final int chunkCount;
  final double avgDocLength;
  final Map<String, int> docFrequency;
  final Map<int, Map<String, int>> termFrequencies;
  final Map<int, int> docLengths;
  final Map<int, IndexableChunk> chunks;
}

/// Result of a BM25 search.
class BM25Result {
  const BM25Result({
    required this.chunk,
    required this.score,
  });

  final IndexableChunk chunk;
  final double score;
}
