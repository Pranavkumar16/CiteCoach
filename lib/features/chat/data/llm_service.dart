import '../../../core/performance.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart'
    show getApplicationDocumentsDirectory;

import '../../setup/data/model_downloader.dart';
import '../domain/chat_message.dart';
import 'rag_service.dart';
import 'chat_window.dart';

final llmServiceProvider = Provider<LlmService>((ref) {
  final service = LlmService();
  ref.onDispose(service.dispose);
  return service;
});

class GenerationResult {
  const GenerationResult({
    required this.response,
    required this.citations,
    this.error,
    this.fromCache = false,
  });
  final String response;
  final List<Citation> citations;
  final String? error;
  final bool fromCache;
  bool get isSuccess => error == null && response.isNotEmpty;

  factory GenerationResult.error(String message) {
    return GenerationResult(response: '', citations: [], error: message);
  }
}

typedef StreamCallback = void Function(String token);

/// On-device LLM inference via platform channels (llama.cpp).
///
/// Architecture:
/// - Android: llama.cpp via NDK/JNI (arm64-v8a)
/// - iOS: llama.cpp via C API (arm64, Metal accelerated)
/// - Prompt engineering: citation-grounded Q&A with context injection
///
/// The service constructs prompts that force the model to ground answers
/// in provided context with page-level citations.
class LlmService {
  LlmService({Duration generationTimeout = const Duration(seconds: 120)})
      : _generationTimeout = generationTimeout;

  final Duration _generationTimeout;

  static const _channel = MethodChannel('com.citecoach/llm');
  static const _streamChannel = EventChannel('com.citecoach/llm_stream');

  /// Must match the package selected by the downloader.
  static const String modelName = ModelDownloader.modelFileName;
  static const int maxOutputTokens = 192;
  static const double temperature = 0.3;
  static const double topP = 0.9;

  String? _initializationError;
  bool _isModelLoaded = false;
  String get startupMessage =>
      _initializationError ??
      "Offline AI could not start. Check setup and available memory.";
  bool get isModelLoaded => _isModelLoaded;

  StreamSubscription<dynamic>? _streamSubscription;
  Completer<String>? _pendingResponse;
  int _requestId = 0;

  /// Initialize the LLM model via platform channel.
  Future<bool>? _loading;
  Timer? _idle;
  void _releaseLater() {
    _idle?.cancel();
    if (!_isModelLoaded || _pendingResponse != null) return;
    _idle = Timer(const Duration(minutes: 3), () {
      if (_pendingResponse != null || _loading != null || !_isModelLoaded)
        return;
      _isModelLoaded = false;
      unawaited(_channel
          .invokeMethod<bool>('unloadModel')
          .then<void>((_) {})
          .catchError((_) {}));
    });
  }

  Future<bool> initialize() {
    if (_isModelLoaded) {
      _releaseLater();
      return Future.value(true);
    }
    return _loading ??= _loadOnce().whenComplete(() {
      _loading = null;
      _releaseLater();
    });
  }

  Future<bool> _loadOnce() async {
    if (_isModelLoaded) return true;
    debugPrint('LlmService: Initializing...');

    try {
      final modelPath = await _getModelPath();
      final modelFile = File(modelPath);

      if (!await modelFile.exists()) {
        debugPrint('LlmService: Model file not found at $modelPath');
        return false;
      }

      final loadTimer = Stopwatch()..start();
      final result = await _channel.invokeMethod<bool>('loadModel', {
        'modelPath': modelPath,
      });

      _isModelLoaded = result == true;
      if (_isModelLoaded) Performance.loadMs=loadTimer.elapsedMilliseconds;
      debugPrint('LlmService: Model loaded: $_isModelLoaded');
      return _isModelLoaded;
    } on PlatformException catch (e) {
      debugPrint('LlmService: Platform error: $e');
      _initializationError = e.code == 'LOW_MEMORY'
          ? 'Not enough available memory for offline AI. Close other apps and try again.'
          : 'Thinkly AI could not start. Try again from Settings.';
      return false;
    } catch (e) {
      debugPrint('LlmService: Init error: $e');
      return false;
    }
  }

  Future<String> _getModelPath() async {
    // Use the variant selected by ModelDownloader (RAM-aware).
    final appDir = await getApplicationDocumentsDirectory();
    final variant = await ModelDownloader().selectedVariant();
    return '${appDir.path}/models/${variant.fileName}';
  }

  /// Check if the model file exists on disk.
  Future<bool> isModelAvailable() async {
    final modelPath = await _getModelPath();
    return File(modelPath).exists();
  }

  /// Generate a response grounded in retrieved context.
  Future<GenerationResult> generate({
    required String query,
    required RetrievalResult retrievalResult,
    List<ChatMessage> conversationHistory = const [],
    StreamCallback? onToken,
  }) async {
    if (!retrievalResult.isSuccess || retrievalResult.context.isEmpty) {
      return GenerationResult.error(
        'No relevant information found in the document.',
      );
    }

    // Build the grounded prompt
    final prompt = buildGroundedPrompt(
      query: query,
      context: retrievalResult.context,
      citations: retrievalResult.citations,
      history: conversationHistory,
    );

    return _run(prompt, retrievalResult.citations, onToken);
  }

  Future<String> askOffline(String question, {StreamCallback? onToken}) async {
    final result = await askResult(question, onToken: onToken);
    return result.error ?? result.response;
  }

  Future<GenerationResult> askResult(String question,
          {StreamCallback? onToken, bool quick = false}) =>
      askChat(ChatWindow(), question, onToken: onToken, quick: quick);

  Future<GenerationResult> askChat(ChatWindow window, String question,
      {StreamCallback? onToken, bool quick = false}) async {
    final result =
        await _run(window.prompt(question), const [], onToken, quick: quick);
    if (result.isSuccess) window.remember(question, result.response);
    return result;
  }

  Future<GenerationResult> _run(
      String prompt, List<Citation> sources, StreamCallback? onToken,
      {bool quick = false}) async {
    if (_pendingResponse != null) {
      return GenerationResult.error(
        'Another answer is still running. Please wait.',
      );
    }
    final timer = Stopwatch()..start();
    final warm = _isModelLoaded;
    int? first;
    final requestId = ++_requestId;
    if (!_isModelLoaded) {
      final initialized = await initialize().timeout(
        const Duration(seconds: 60),
        onTimeout: () => false,
      );
      if (!initialized) {
        return GenerationResult.error(
          _initializationError ??
              'Offline AI is not available. Download Thinkly AI in Settings.',
        );
      }
    }

    if (requestId != _requestId) {
      return GenerationResult.error('Answer cancelled.');
    }
    try {
      debugPrint('LlmService: Generating response...');

      final completer = Completer<String>();
      _idle?.cancel();
      _pendingResponse = completer;
      final responseBuffer = StringBuffer();

      // Listen to the EventChannel for streamed tokens
      _streamSubscription = _streamChannel.receiveBroadcastStream().listen(
        (event) {
          if (completer.isCompleted || requestId != _requestId) return;
          final token = event as String;
          if (token == '[DONE]') {
            if (!completer.isCompleted) {
              completer.complete(responseBuffer.toString());
            }
          } else if (token.startsWith('[ERROR]')) {
            if (!completer.isCompleted) {
              completer.completeError(token.substring(7));
            }
          } else {
            if (first == null && token.trim().isNotEmpty) first=timer.elapsedMilliseconds;
            responseBuffer.write(token);
            onToken?.call(token);
          }
        },
        onError: (error) {
          if (!completer.isCompleted) {
            completer.completeError(error.toString());
          }
        },
        onDone: () {
          if (!completer.isCompleted) {
            completer.complete(responseBuffer.toString());
          }
        },
      );

      // Start generation via MethodChannel
      final start = _channel.invokeMethod('startGeneration', {
        'prompt': prompt,
        'maxTokens': quick ? 80 : maxOutputTokens,
        'temperature': quick ? 0.0 : temperature,
        'topP': topP,
        'repeatPenalty': 1.1,
      });
      // Attach the completion listener immediately, including start failures.
      unawaited(
        start.catchError((Object error) {
          if (!completer.isCompleted) completer.completeError(error);
        }),
      );

      // Wait for generation to complete
      final responseText = await completer.future.timeout(_generationTimeout);

      if (requestId != _requestId)
        return GenerationResult.error("Answer stopped.");
      // Clean up stream
      await _streamSubscription?.cancel();
      _streamSubscription = null;

      if (responseText.isEmpty) {
        return GenerationResult.error(
          'Thinkly AI returned no answer. Please try again.',
        );
      }

      // Parse citations from response and clean up
      final parsed = _parseResponse(responseText, sources);
      if (first!=null && parsed.cleanedText.isNotEmpty) {
        Performance.record(sources.isEmpty ? 'AI' : 'Document AI', first!,timer.elapsedMilliseconds,warm);
      }

      return GenerationResult(
        response: parsed.cleanedText,
        citations: parsed.matchedCitations,
      );
    } on TimeoutException {
      unawaited(
        _channel.invokeMethod<void>('stopGeneration').catchError((_) {}),
      );
      return GenerationResult.error(
        'The on-device model took too long. Try a shorter question.',
      );
    } on PlatformException catch (e) {
      debugPrint('LlmService: Generation error: $e');
      await _streamSubscription?.cancel();
      _streamSubscription = null;
      return GenerationResult.error(
        e.code == 'CONTEXT'
            ? 'The question and evidence are too long. Try a shorter question.'
            : 'Thinkly AI could not finish this answer. Please try again.',
      );
    } catch (e) {
      debugPrint('LlmService: Error: $e');
      await _streamSubscription?.cancel();
      _streamSubscription = null;
      return GenerationResult.error(
        'Thinkly AI could not finish this answer. Please try again.',
      );
    } finally {
      await _streamSubscription?.cancel();
      _streamSubscription = null;
      _pendingResponse = null;
      _releaseLater();
    }
  }

  /// Stop an in-progress generation.
  Future<void> stopGeneration() async {
    ++_requestId;
    final pending = _pendingResponse;
    if (pending != null && !pending.isCompleted) {
      pending.complete('');
    }
    try {
      await _channel
          .invokeMethod<void>('stopGeneration')
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// Build a citation-grounded prompt for the on-device LLM.
  @visibleForTesting
  String buildGroundedPrompt({
    required String query,
    required String context,
    required List<Citation> citations,
    required List<ChatMessage> history,
  }) {
    // Qwen3 ChatML with explicit non-thinking assistant prefill.
    // Keep each question self-contained so excerpt grounding is unambiguous.
    final buffer = StringBuffer();
    buffer.writeln('<|im_start|>user');
    buffer.writeln(
      'You are Thinkly. Answer briefly using ONLY the document excerpts. '
      'Cite every claim using [Page X]. If the excerpts do not answer the '
      'question, say "I could not find this information in the document."',
    );
    final recentHistory =
        history.length > 2 ? history.sublist(history.length - 2) : history;
    // Keep evidence before changing dialogue so the native KV prefix can match.
    String safe(String value) => value.replaceAll(RegExp(r'<+\|'), '');
    buffer.writeln('--- DOCUMENT EXCERPTS ---');
    buffer.writeln(safe(context));
    buffer.writeln('--- END EXCERPTS ---');
    final followUp = RagService.isFollowUp(query);
    if (recentHistory.isNotEmpty && followUp) {
      buffer.writeln('Previous conversation (context only):');
      for (final msg in recentHistory) {
        final text = msg.content.length > 200
            ? msg.content.substring(0, 200)
            : msg.content;
        buffer.writeln('${msg.isUser ? "Question" : "Answer"}: ${safe(text)}');
      }
    }
    buffer.writeln('Question: ${safe(query)}');
    if (RegExp(r'\b(veg|vegetarian)\b', caseSensitive: false).hasMatch(query))
      buffer.writeln(
          'Quote only explicit vegetarian labels. Never treat non-veg as veg.');
    buffer.writeln('/no_think');
    buffer.writeln('<|im_end|>');
    buffer.writeln('<|im_start|>assistant');
    buffer.write('<think>\n\n</think>\n\n');

    return buffer.toString();
  }

  /// Parse model response to extract and validate citations.
  _ParsedResponse _parseResponse(
    String responseText,
    List<Citation> availableCitations,
  ) {
    // Extract page references from the response text
    final pageRefs = RegExp(r'\[Page\s*(\d+)\]');
    final matches = pageRefs.allMatches(responseText);
    final referencedPages = <int>{};

    for (final match in matches) {
      final pageNum = int.tryParse(match.group(1) ?? '');
      if (pageNum != null) referencedPages.add(pageNum);
    }

    // Match to available citations
    final matched = availableCitations
        .where((c) => referencedPages.contains(c.pageNumber))
        .toList();

    // Do not attach uncited excerpts as though the answer cited them.

    // Clean up response text
    var cleaned = responseText.trim();
    cleaned = cleaned.replaceAll('<|im_end|>', '');
    cleaned = cleaned.replaceAll('<|im_start|>', '');
    cleaned = cleaned.replaceAll('<|endoftext|>', '');

    return _ParsedResponse(cleanedText: cleaned, matchedCitations: matched);
  }

  void dispose() {
    _idle?.cancel();
    _streamSubscription?.cancel();
    _streamSubscription = null;
    if (_isModelLoaded) {
      try {
        _channel.invokeMethod('unloadModel');
      } catch (_) {}
    }
    _isModelLoaded = false;
    debugPrint('LlmService: Disposed');
  }
}

class _ParsedResponse {
  final String cleanedText;
  final List<Citation> matchedCitations;
  _ParsedResponse({required this.cleanedText, required this.matchedCitations});
}
