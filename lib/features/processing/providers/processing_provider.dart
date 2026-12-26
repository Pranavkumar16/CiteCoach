import '../../chat/data/rag_service.dart';
import '../../../core/database/tables/question_cache_table.dart';
import '../../thinkly/today.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/database/tables/document_chunks_table.dart';
import '../../../core/database/tables/document_pages_table.dart';
import '../../../core/database/tables/documents_table.dart';
import '../../library/data/document_repository.dart';
import '../../library/domain/document.dart';
import '../data/document_text_extractor.dart';
import '../data/embedding_service.dart';
import '../data/pdf_processor.dart' hide ExtractionResult, ProgressCallback;
import '../domain/processing_state.dart';

/// Provider for the processing state notifier.
/// Use with a document ID to get the processing state for that document.
final processingProvider =
    StateNotifierProvider.family<ProcessingNotifier, ProcessingState, int>(
        (ref, documentId) {
  final db = ref.watch(databaseProvider).maybeWhen(
        data: (db) => db,
        orElse: () => null,
      );
  final pdfProcessor = ref.watch(pdfProcessorProvider);
  final embeddingService = ref.watch(embeddingServiceProvider);
  final documentRepository = ref.watch(documentRepositoryProvider);
  final textExtractor = ref.watch(documentTextExtractorProvider);

  return ProcessingNotifier(
    documentId: documentId,
    db: db,
    pdfProcessor: pdfProcessor,
    embeddingService: embeddingService,
    documentRepository: documentRepository,
    textExtractor: textExtractor,
    rag: ref.read(ragServiceProvider),
  );
});

/// State notifier for document processing.
class ProcessingNotifier extends StateNotifier<ProcessingState> {
  ProcessingNotifier({
    required this.documentId,
    this.rag,
    required Database? db,
    required PdfProcessor pdfProcessor,
    required EmbeddingService embeddingService,
    required DocumentRepository documentRepository,
    required DocumentTextExtractor textExtractor,
  })  : _db = db,
        _pdfProcessor = pdfProcessor,
        _embeddingService = embeddingService,
        _documentRepository = documentRepository,
        _textExtractor = textExtractor,
        super(ProcessingState.initial(documentId));

  final int documentId;
  final RagService? rag;
  final Database? _db;
  final PdfProcessor _pdfProcessor;
  final EmbeddingService _embeddingService;
  final DocumentRepository _documentRepository;
  final DocumentTextExtractor _textExtractor;

  bool _isCancelled = false;
  bool _isRunning = false;

  void _reportProgress(ProcessingState next) {
    if (mounted && !_isCancelled) state = next;
  }

  /// Start processing the document.
  Future<bool> startProcessing() async {
    if (_db == null) {
      state = ProcessingState.error(documentId, 'Database not available');
      return false;
    }

    if (_isRunning) return false;
    _isRunning = true;
    _isCancelled = false;

    try {
      debugPrint(
          'ProcessingNotifier: Starting processing for document $documentId');

      // Get the document
      final document = await _documentRepository.getDocument(documentId);
      if (document == null) {
        state = ProcessingState.error(documentId, 'Document not found');
        return false;
      }

      // Update status to processing
      await _documentRepository.updateStatus(
          documentId, DocumentStatus.processing);

      // Step 1: Load PDF
      _reportProgress(state.copyWith(
        currentPhase: ProcessingPhase.loading,
        overallProgress: 0.05,
        stepProgress: 0.0,
      ));

      if (_isCancelled) return false;

      // Step 2: Extract text (supports all formats: PDF, DOCX, TXT, EPUB, images, scanned PDFs)
      _reportProgress(state.copyWith(
        currentPhase: ProcessingPhase.extractingText,
        overallProgress: 0.1,
        stepProgress: 0.0,
      ));

      final extractionResult = await _textExtractor.extractText(
        document.filePath,
        onProgress: (current, total, status) {
          if (!_isCancelled && mounted && total > 0) {
            final stepProgress = current / total;
            final overallProgress = 0.1 + (stepProgress * 0.3); // 10-40%
            _reportProgress(state.copyWith(
              stepProgress: stepProgress,
              overallProgress: overallProgress,
              pageCount: total,
              pagesProcessed: current,
            ));
          }
        },
      );

      if (_isCancelled) return false;

      if (!extractionResult.isSuccess) {
        await _setError(extractionResult.error ?? 'Text extraction failed');
        return false;
      }

      debugPrint(
          'ProcessingNotifier: Extracted ${extractionResult.pages.length} pages');

      // Save extracted pages to database
      await _savePages(extractionResult.pages);

      // Step 3: Chunk text
      _reportProgress(state.copyWith(
        currentPhase: ProcessingPhase.chunking,
        overallProgress: 0.4,
        stepProgress: 0.0,
        pageCount: extractionResult.pageCount,
      ));

      if (_isCancelled) return false;

      final chunkingResult = await _pdfProcessor.chunkText(
        extractionResult.pages,
        onProgress: (current, total, status) {
          if (!_isCancelled && mounted && total > 0) {
            final stepProgress = current / total;
            final overallProgress = 0.4 + (stepProgress * 0.2); // 40-60%
            _reportProgress(state.copyWith(
              stepProgress: stepProgress,
              overallProgress: overallProgress,
            ));
          }
        },
      );

      if (_isCancelled) return false;

      if (!chunkingResult.isSuccess) {
        await _setError(chunkingResult.error ?? 'Text chunking failed');
        return false;
      }

      debugPrint(
          'ProcessingNotifier: Created ${chunkingResult.chunks.length} chunks');

      // Save chunks to database
      await _saveChunks(chunkingResult.chunks);

      _reportProgress(state.copyWith(
        chunksCreated: chunkingResult.chunks.length,
      ));

      // Step 4: Generate embeddings
      _reportProgress(state.copyWith(
        currentPhase: ProcessingPhase.embedding,
        overallProgress: 0.6,
        stepProgress: 0.0,
      ));

      if (_isCancelled) return false;

      final embeddingResult = await _embeddingService.generateEmbeddings(
        chunkingResult.chunks,
        onProgress: (current, total) {
          if (!_isCancelled && mounted && total > 0) {
            final stepProgress = current / total;
            final overallProgress = 0.6 + (stepProgress * 0.3); // 60-90%
            _reportProgress(state.copyWith(
              stepProgress: stepProgress,
              overallProgress: overallProgress,
            ));
          }
        },
      );

      if (_isCancelled) return false;

      if (!embeddingResult.isSuccess) {
        await _setError(embeddingResult.error ?? 'Embedding generation failed');
        return false;
      }

      debugPrint(
          'ProcessingNotifier: Generated ${embeddingResult.embeddings.length} embeddings');

      // Save embeddings to database
      await _saveEmbeddings(chunkingResult.chunks, embeddingResult.embeddings);

      // Step 5: Finalize
      _reportProgress(state.copyWith(
        currentPhase: ProcessingPhase.finalizing,
        overallProgress: 0.95,
        stepProgress: 0.0,
      ));

      if (_isCancelled) return false;

      // Mark document as ready
      await _documentRepository.markReady(
          documentId, extractionResult.pageCount);

      try {
        await captureTasks(extractionResult.pages.values.join('\n'),
            source: 'Documents');
      } catch (_) {
        debugPrint('Task capture unavailable');
      }
      // Complete
      if (mounted && !_isCancelled)
        state = ProcessingState.completed(
          documentId,
          extractionResult.pageCount,
          chunkingResult.chunks.length,
        );

      debugPrint('ProcessingNotifier: Processing complete!');
      return true;
    } catch (e) {
      debugPrint('ProcessingNotifier: Error during processing: $e');
      if (mounted && !_isCancelled) {
        await _setError('Processing failed: ${e.toString()}');
      }
      return false;
    } finally {
      _isRunning = false;
    }
  }

  /// Save extracted pages to the database.
  Future<void> _savePages(Map<int, String> pages) async {
    if (_db == null) return;

    final pagesTable = DocumentPagesTable(_db);
    final pageRecords = <PageRecord>[];

    for (final entry in pages.entries) {
      pageRecords.add(PageRecord(
        documentId: documentId,
        pageNumber: entry.key,
        pageText: entry.value,
      ));
    }

    await pagesTable.insertBatch(pageRecords);
    debugPrint('ProcessingNotifier: Saved ${pageRecords.length} pages');
  }

  /// Save chunks to the database.
  Future<void> _saveChunks(List<TextChunk> chunks) async {
    if (_db == null) return;

    final chunksTable = DocumentChunksTable(_db);
    final chunkRecords = <ChunkRecord>[];

    for (int i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      chunkRecords.add(ChunkRecord(
        documentId: documentId,
        pageNumber: chunk.pageNumber,
        chunkIndex: i,
        chunkText: chunk.text,
        startOffset: chunk.startOffset,
        endOffset: chunk.endOffset,
        tokenCount: chunk.estimatedTokens,
      ));
    }

    await chunksTable.insertBatch(chunkRecords);
    rag?.invalidateIndex(documentId);
    await QuestionCacheTable(_db).deleteByDocumentId(documentId);
    debugPrint('ProcessingNotifier: Saved ${chunkRecords.length} chunks');
  }

  /// Save embeddings to the database.
  Future<void> _saveEmbeddings(
    List<TextChunk> chunks,
    Map<int, dynamic> embeddings,
  ) async {
    if (_db == null) return;

    final chunksTable = DocumentChunksTable(_db);

    // Get chunk IDs from database (they were just inserted)
    final savedChunks = await chunksTable.getByDocumentId(documentId);

    for (int i = 0; i < savedChunks.length && i < embeddings.length; i++) {
      final chunk = savedChunks[i];
      final embedding = embeddings[i];
      if (chunk.id != null && embedding != null) {
        await chunksTable.updateEmbedding(chunk.id!, embedding);
      }
    }

    debugPrint('ProcessingNotifier: Saved embeddings');
  }

  /// Set error state.
  Future<void> _setError(String message) async {
    await _documentRepository.setError(documentId, message);
    if (mounted && !_isCancelled)
      state = ProcessingState.error(documentId, message);
  }

  /// Cancel processing.
  void cancel() {
    _isCancelled = true;
    debugPrint('ProcessingNotifier: Processing cancelled');
  }

  /// Retry processing after an error.
  Future<bool> retry() async {
    if (_isRunning || !mounted) return false;
    state = ProcessingState.initial(documentId);
    return startProcessing();
  }

  @override
  void dispose() {
    _isCancelled = true;
    super.dispose();
  }
}

/// Provider to check if a document is fully processed.
final isDocumentProcessedProvider =
    FutureProvider.family<bool, int>((ref, documentId) async {
  final repository = ref.watch(documentRepositoryProvider);
  final document = await repository.getDocument(documentId);
  return document?.isReady ?? false;
});

/// Provider to get document by ID with auto-refresh.
final documentProvider =
    FutureProvider.family<Document?, int>((ref, documentId) async {
  final repository = ref.watch(documentRepositoryProvider);
  return repository.getDocument(documentId);
});
