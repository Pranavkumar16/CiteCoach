import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_provider.dart';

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

  // One shared in-flight build per open document. Bound memory across files.
  final _indexes = <int, Future<BM25Index?>>{};
  final _fields = <(int, String), QuickAnswer>{};
  final _passages = <(int, String), RetrievalResult>{};

  static bool isFollowUp(String query) =>
      (reuseEvidence(query) ||
          RegExp(r'\b(it|its|that|they|them|their|those|these|he|she|his|her|also|more|another|else|above|previous|same|this|him)\b|^(and |why\b|how about|what about|give (me )?an example|explain further|simplify|elaborate|continue\b)',
                  caseSensitive: false)
              .hasMatch(query.trim())) &&
      !isOverviewQuery(query);

  static bool reuseEvidence(String query) => RegExp(
          r'^(why|why is that|how so|explain( (it|that|this|further))?( more| simply)?|tell me more|more( details)?|elaborate|simplify( it)?|continue|give (me )?an example|what does (it|that|this) mean)[?.!]*$',
          caseSensitive: false)
      .hasMatch(query.trim());

  Future<void> prepare(int id) async {
    if (_db == null) return;
    try {
      await _getOrBuildIndex(id);
    } catch (_) {
      // An explicit query retries and reports errors.
    }
  }

  Future<QuickAnswer?> lookup(int documentId, String question) async {
    final db = _db;
    if (db == null ||
        (!QuickAnswer.topic(question) &&
            !QuickAnswer.vegetarian(question) &&
            QuickAnswer.field(question) == null)) return null;
    try {
      final field = QuickAnswer.field(question);
      if (field != null) {
        // Scan complete lines, including late pages. Bound the rows crossing
        // the platform channel and stop as soon as we have six matches.
        final key = (documentId, field);
        final hit = _fields.remove(key);
        if (hit != null) return _fields[key] = hit;
        final current = _indexes[documentId];
        final matches = <int, String>{};
        var cursor = -1;
        var count = 0;
        final first = field.split(' ').first;
        while (count < 6) {
          final rows = await db.rawQuery(
              'SELECT page_number, page_text FROM document_pages WHERE document_id=? AND page_number>? AND instr(lower(page_text),?)>0 ORDER BY page_number LIMIT 8',
              [documentId, cursor, first]);
          if (rows.isEmpty) break;
          for (final row in rows) {
            cursor = row['page_number'] as int;
            final lines =
                QuickAnswer.fieldLines(field, row['page_text'] as String)
                    .take(6 - count)
                    .toList();
            if (lines.isNotEmpty) matches[cursor] = lines.join('\n');
            count += lines.length;
          }
          if (rows.length < 8) break;
        }
        final answer = QuickAnswer.find(question, matches);
        if (answer != null &&
            current != null &&
            identical(current, _indexes[documentId])) {
          if (_fields.length >= 24) _fields.remove(_fields.keys.first);
          _fields[key] = answer;
        }
        return answer;
      }
      final rows = await db.rawQuery(
          'SELECT page_number, substr(page_text,1,5501) AS body FROM document_pages WHERE document_id=? ORDER BY page_number LIMIT 12',
          [documentId]);
      return QuickAnswer.find(question, {
        for (final r in rows)
          r['page_number'] as int: ((r['body'] as String).length <= 5500
              ? r['body'] as String
              : (r['body'] as String).replaceFirst(RegExp(r'[^\n]*$'), ''))
      });
    } catch (_) {
      return null;
    }
  }

  /// Keep Compare, Verify and Learn on the literal retrieval path.
  Future<RetrievalResult> retrieveForChat(int id, String question) async {
    final exact = await retrieve(id, question);
    if (exact.isSuccess ||
        exact.error != null ||
        isOverviewQuery(question) ||
        QuickAnswer.vegetarian(question)) return exact;
    final related = _bm25Service.alternatives(question);
    if (related.isEmpty) return exact;
    return retrieve(id, related);
  }

  /// Retrieve relevant context for a query.
  Future<RetrievalResult> retrieve(int documentId, String query) async {
    if (_db == null) {
      return RetrievalResult.error('Database not available');
    }

    final key = (documentId, query.trim());
    final cached = _passages.remove(key);
    if (cached != null) return _passages[key] = cached;
    return _retrieve(documentId, query);
  }

  Future<RetrievalResult> _retrieve(int documentId, String query) async {
    try {
      // Get or build BM25 index for this document
      final pending = _getOrBuildIndex(documentId);
      final index = await pending;
      RetrievalResult keep(RetrievalResult result) {
        if (result.isSuccess && identical(pending, _indexes[documentId])) {
          if (_passages.length >= 24) _passages.remove(_passages.keys.first);
          _passages[(documentId, query.trim())] = result;
        }
        return result;
      }

      if (index == null || index.chunkCount == 0) {
        return RetrievalResult.error(
          'No indexed content found for this document',
        );
      }

      // Generic overview prompts have no subject keywords to match. Supply
      // bounded excerpts across the document instead of an empty keyword hit.
      if (isOverviewQuery(query))
        return keep(
            buildOverview(index, budget: QuickAnswer.topic(query) ? 480 : 960));
      if (QuickAnswer.vegetarian(query)) {
        final hits = _bm25Service.search(index, 'vegetarian veg vegan',
            topK: topKChunks);
        return keep(hits.isEmpty
            ? buildOverview(index, budget: 880)
            : _buildResult(hits));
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
        if (words.isNotEmpty) return keep(focused(filtered, words));
      }
      return keep(_buildResult(filtered));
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
  Future<BM25Index?> _getOrBuildIndex(int id) {
    final hit = _indexes.remove(id);
    if (hit != null) return _indexes[id] = hit;
    if (_indexes.length >= 3) invalidateIndex(_indexes.keys.first);
    final pending = _loadIndex(id);
    _indexes[id] = pending;
    void discard() {
      if (identical(_indexes[id], pending)) invalidateIndex(id);
    }

    pending.then<void>((index) {
      if (index == null) discard();
    }, onError: (Object error) {
      discard();
    });
    return pending;
  }

  Future<BM25Index?> _loadIndex(int id) async {
    // Avoid copying unused embedding blobs to Dart.
    final rows = await _db!.query('document_chunks',
        columns: ['id', 'chunk_text', 'page_number', 'chunk_index'],
        where: 'document_id = ?',
        whereArgs: [id],
        orderBy: 'page_number ASC, chunk_index ASC');
    if (rows.isEmpty) return null;
    final chunks = [
      for (final row in rows)
        IndexableChunk(
            id: row['id'] as int,
            text: row['chunk_text'] as String,
            pageNumber: row['page_number'] as int,
            chunkIndex: row['chunk_index'] as int)
    ];
    return chunks.length > 32
        ? await compute(_buildIndexInBackground, chunks)
        : _bm25Service.buildIndex(chunks);
  }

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
    _indexes.remove(documentId);
    _fields.removeWhere((key, _) => key.$1 == documentId);
    _passages.removeWhere((key, _) => key.$1 == documentId);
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
