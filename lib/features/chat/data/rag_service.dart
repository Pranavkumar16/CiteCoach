import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/database/tables/document_chunks_table.dart';
import '../../processing/data/bm25_service.dart';
import '../domain/chat_message.dart';
import 'quick_answer.dart';

/// Provider for the RAG service.
final ragServiceProvider = Provider<RagService>((ref) {
  final db = ref
      .watch(databaseProvider)
      .maybeWhen(data: (db) => db, orElse: () => null);
  final bm25Service = ref.watch(bm25ServiceProvider);
  return RagService(db, bm25Service);
});

/// Result of RAG retrieval.
class RetrievalResult {
  const RetrievalResult({
    required this.context,
    required this.citations,
    this.error,
  });

  /// The combined context text for the LLM.
  final String context;

  /// Citations for the retrieved chunks.
  final List<Citation> citations;

  /// Error message if retrieval failed.
  final String? error;

  /// Check if retrieval was successful.
  bool get isSuccess => error == null && context.isNotEmpty;

  /// Create an error result.
  factory RetrievalResult.error(String message) {
    return RetrievalResult(context: '', citations: [], error: message);
  }

  /// Create an empty result.
  factory RetrievalResult.empty() {
    return const RetrievalResult(context: '', citations: []);
  }
}

/// Service for Retrieval-Augmented Generation (RAG).
///
/// Uses BM25 ranking for fast, model-free retrieval:
/// 1. Load all chunks for the document
/// 2. Build BM25 index from chunk text
/// 3. Score chunks against the query
/// 4. Return top-k chunks as context with citations
class RagService {
  RagService(this._db, this._bm25Service);

  final Database? _db;
  final BM25Service _bm25Service;

  /// Configuration
  static const int topKChunks = 5;
  static const int maxContextTokens =
      400; // ~1600 chars; reserve room for instructions and answer
  static const double minScoreThreshold = 0.1;

  /// Cache for BM25 indexes per document.
  final Map<int, BM25Index> _indexCache = {};

  Future<QuickAnswer?> lookup(int documentId, String question) async {
    final db = _db;
    if (db == null ||
        (!QuickAnswer.topic(question) && !QuickAnswer.vegetarian(question) && QuickAnswer.field(question)==null))
      return null;
    try {
      final rows = await db.rawQuery(
          'SELECT page_number, substr(page_text,1,5501) AS body FROM document_pages WHERE document_id=? ORDER BY page_number LIMIT 12',
          [documentId]);
      return QuickAnswer.find(question,
          {for (final r in rows) r['page_number'] as int: ((r['body'] as String).length <= 5500 ? r['body'] as String : (r['body'] as String).replaceFirst(RegExp(r'[^\n]*$'),'') )});
    } catch (_) {
      return null;
    }
  }

  /// Retrieve relevant context for a query.
  Future<RetrievalResult> retrieve(int documentId, String query) async {
    if (_db == null) {
      return RetrievalResult.error('Database not available');
    }

    try {
      debugPrint(
        'RagService: Retrieving context for: "${query.substring(0, query.length.clamp(0, 50))}..."',
      );

      // Get or build BM25 index for this document
      final index = await _getOrBuildIndex(documentId);
      if (index == null || index.chunkCount == 0) {
        return RetrievalResult.error(
          'No indexed content found for this document',
        );
      }

      // Generic overview prompts have no subject keywords to match. Supply
      // bounded excerpts across the document instead of an empty keyword hit.
      if (isOverviewQuery(query))
        return buildOverview(index,
            budget: QuickAnswer.topic(query) ? 480 : 960);
      if (QuickAnswer.vegetarian(query)) {
        final hits = _bm25Service.search(index, 'vegetarian veg vegan',
            topK: topKChunks);
        return hits.isEmpty
            ? buildOverview(index, budget: 880)
            : _buildResult(hits);
      }

      // Search using BM25
      final results = _bm25Service.search(index, query, topK: topKChunks);

      if (results.isEmpty) {
        debugPrint('RagService: No relevant chunks found');
        return RetrievalResult.empty();
      }

      // Filter by minimum score
      final filtered =
          results.where((r) => r.score >= minScoreThreshold).toList();

      if (filtered.isEmpty) {
        debugPrint('RagService: All results below score threshold');
        return RetrievalResult.empty();
      }

      debugPrint('RagService: Found ${filtered.length} relevant chunks');

      // Build context and citations within token limit
      if (query.trim().split(RegExp(r'\s+')).length <= 6 &&
          !RegExp(r'\b(all|compare|every|list|summari[sz]e|explain|detail|details)\b',
                  caseSensitive: false)
              .hasMatch(query)) {
        final words = query
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9]+'))
            .where((w) =>
                w.length > 2 &&
                !{
                  'the',
                  'what',
                  'how',
                  'does',
                  'are',
                  'for',
                  'this',
                  'that',
                  'which',
                  'where',
                  'when'
                }.contains(w))
            .toList();
        if (words.isNotEmpty) return focused(filtered, words);
      }
      return _buildResult(filtered);
    } catch (e) {
      debugPrint('RagService: Retrieval error: $e');
      return RetrievalResult.error('Retrieval failed: ${e.toString()}');
    }
  }

  RetrievalResult focused(List<BM25Result> results, List<String> words) {
    final parts = <String>[];
    final citations = <Citation>[];
    for (final hit in results.take(2)) {
      final c = hit.chunk;
      final raw = c.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (raw.isEmpty) continue;
      final lower = raw.toLowerCase();
      final positions =
          words.map((w) => lower.indexOf(w)).where((v) => v >= 0).toList();
      if (positions.isEmpty) continue;
      final size = results.length == 1 ? 380 : 240;
      final offset = (positions.first - 100)
          .clamp(0, raw.length > size ? raw.length - size : 0);
      final excerpt =
          String.fromCharCodes(raw.substring(offset).runes.take(size));
      parts.add('[Page ${c.pageNumber}] $excerpt');
      citations.add(Citation(
          pageNumber: c.pageNumber,
          chunkIndex: c.chunkIndex,
          text: excerpt,
          relevanceScore: hit.score));
    }
    return parts.isEmpty
        ? _buildResult(results)
        : RetrievalResult(context: parts.join('\n'), citations: citations);
  }

  /// Get cached index or build a new one.
  Future<BM25Index?> _getOrBuildIndex(int documentId) async {
    if (_indexCache.containsKey(documentId)) {
      return _indexCache[documentId];
    }

    final chunksTable = DocumentChunksTable(_db!);
    final chunks = await chunksTable.getByDocumentId(documentId);

    if (chunks.isEmpty) return null;

    final indexableChunks = chunks
        .map(
          (c) => IndexableChunk(
            id: c.id ?? 0,
            text: c.chunkText,
            pageNumber: c.pageNumber,
            chunkIndex: c.chunkIndex,
            startOffset: c.startOffset,
            endOffset: c.endOffset,
          ),
        )
        .toList();

    final index = indexableChunks.length > 128
        ? await compute(_buildIndexInBackground, indexableChunks)
        : _bm25Service.buildIndex(indexableChunks);
    _indexCache[documentId] = index;
    return index;
  }

  @visibleForTesting
  static bool isOverviewQuery(String query) {
    final normalized = query
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return const {
      'what is the main topic',
      'what is the main topic of this document',
      'what is this document about',
      'summarize this document',
      'summarise this document',
      'summarize the key points',
      'what are the key points',
      'list the main arguments',
      'what are the main arguments',
      'explain the conclusions',
    }.contains(normalized);
  }

  @visibleForTesting
  RetrievalResult buildOverview(BM25Index index,
      {int budget = maxContextTokens * 4}) {
    final chunks =
        index.chunks.values.where((c) => c.text.trim().isNotEmpty).toList()
          ..sort((a, b) {
            final page = a.pageNumber.compareTo(b.pageNumber);
            return page != 0 ? page : a.chunkIndex.compareTo(b.chunkIndex);
          });
    if (chunks.isEmpty) return RetrievalResult.empty();
    final count = chunks.length < topKChunks ? chunks.length : topKChunks;
    final perExcerpt = budget ~/ count - 24;
    final excerpts = <String>[];
    final citations = <Citation>[];
    for (var i = 0; i < count; i++) {
      final position =
          count == 1 ? 0 : (i * (chunks.length - 1) / (count - 1)).round();
      final chunk = chunks[position];
      final text = chunk.text.length > perExcerpt
          ? chunk.text.substring(0, perExcerpt)
          : chunk.text;
      excerpts.add('[Page ${chunk.pageNumber}] $text');
      citations.add(
        Citation(
          pageNumber: chunk.pageNumber,
          chunkIndex: chunk.chunkIndex,
          text: _createSnippet(text),
        ),
      );
    }
    return RetrievalResult(
      context: excerpts.join('\n\n'),
      citations: citations,
    );
  }

  /// Invalidate cached index for a document (call after reprocessing).
  void invalidateIndex(int documentId) {
    _indexCache.remove(documentId);
  }

  /// Build the final result with context and citations, respecting token limit.
  RetrievalResult _buildResult(List<BM25Result> results) {
    final contextParts = <String>[];
    final citations = <Citation>[];
    int totalChars = 0;
    const maxChars = maxContextTokens * 4; // ~4 chars per token

    for (final result in results) {
      final chunk = result.chunk;
      final chunkText = chunk.text;

      if (totalChars + chunkText.length > maxChars) {
        // Truncate if needed to fit within limit
        final remaining = maxChars - totalChars;
        if (remaining > 100) {
          final truncated = chunkText.substring(0, remaining);
          contextParts.add('[Page ${chunk.pageNumber}] $truncated...');
          citations.add(
            Citation(
              pageNumber: chunk.pageNumber,
              chunkIndex: chunk.chunkIndex,
              text: _createSnippet(chunkText),
              relevanceScore: result.score,
            ),
          );
        }
        break;
      }

      contextParts.add('[Page ${chunk.pageNumber}] $chunkText');
      citations.add(
        Citation(
          pageNumber: chunk.pageNumber,
          chunkIndex: chunk.chunkIndex,
          text: _createSnippet(chunkText),
          relevanceScore: result.score,
        ),
      );
      totalChars += chunkText.length;
    }

    final context = contextParts.join('\n\n');

    debugPrint(
      'RagService: Built context with ${contextParts.length} chunks, ${context.length} chars',
    );

    return RetrievalResult(context: context, citations: citations);
  }

  /// Create a short snippet from chunk text.
  String _createSnippet(String text, {int maxLength = 150}) {
    if (text.length <= maxLength) return text;

    // Try to cut at a sentence boundary
    final cutoff = text.lastIndexOf('. ', maxLength - 3);
    if (cutoff > maxLength / 2) {
      return text.substring(0, cutoff + 1);
    }

    // Fall back to word boundary
    final spaceIndex = text.lastIndexOf(' ', maxLength - 3);
    if (spaceIndex > maxLength / 2) {
      return '${text.substring(0, spaceIndex)}...';
    }

    return '${text.substring(0, maxLength - 3)}...';
  }
}

BM25Index _buildIndexInBackground(List<IndexableChunk> chunks) =>
    BM25Service().buildIndex(chunks);
