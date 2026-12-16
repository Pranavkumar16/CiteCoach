import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/chat_repository.dart';
import '../data/llm_service.dart';
import '../data/rag_service.dart';
import '../domain/chat_message.dart';

/// State for a chat session.
class ChatState extends Equatable {
  const ChatState({
    this.documentId,
    this.messages = const [],
    this.isLoading = false,
    this.isGenerating = false,
    this.streamingContent = '',
    this.error,
    this.activity = 'Finding evidence…',
  });

  /// The document being chatted about.
  final int? documentId;

  /// All messages in the conversation.
  final List<ChatMessage> messages;

  /// Whether initial messages are loading.
  final bool isLoading;

  /// Whether a response is being generated.
  final bool isGenerating;

  /// Content being streamed (for display during generation).
  final String streamingContent;

  /// Error message if something went wrong.
  final String? error;
  final String activity;

  /// Check if chat is ready.
  bool get isReady => documentId != null && !isLoading;

  /// Check if input should be disabled.
  bool get isInputDisabled => isLoading || isGenerating;

  /// Get the last user message.
  ChatMessage? get lastUserMessage {
    for (int i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUser) return messages[i];
    }
    return null;
  }

  /// Copy with updated fields.
  ChatState copyWith({
    int? documentId,
    List<ChatMessage>? messages,
    bool? isLoading,
    bool? isGenerating,
    String? streamingContent,
    String? error,
    bool clearError = false,
    String? activity,
  }) {
    return ChatState(
      activity: activity ?? this.activity,
      documentId: documentId ?? this.documentId,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isGenerating: isGenerating ?? this.isGenerating,
      streamingContent: streamingContent ?? this.streamingContent,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [
        documentId,
        messages,
        isLoading,
        isGenerating,
        streamingContent,
        activity,
        error,
      ];
}

/// Provider for the chat notifier, scoped to a document.
final chatProvider = StateNotifierProvider.autoDispose<ChatNotifier, ChatState>(
  (ref) {
    final repository = ref.watch(chatRepositoryProvider);
    final ragService = ref.watch(ragServiceProvider);
    final llmService = ref.watch(llmServiceProvider);

    return ChatNotifier(
      repository: repository,
      ragService: ragService,
      llmService: llmService,
    );
  },
);

/// Notifier for managing chat state and interactions.
class ChatNotifier extends StateNotifier<ChatState> {
  ChatNotifier({
    required ChatRepository repository,
    required RagService ragService,
    required LlmService llmService,
  })  : _repository = repository,
        _ragService = ragService,
        _llmService = llmService,
        super(const ChatState());

  final ChatRepository _repository;
  final RagService _ragService;
  final LlmService _llmService;

  int _requestId = 0;
  bool _isCurrent(int requestId) => mounted && requestId == _requestId;

  void cancelGeneration() {
    ++_requestId;
    unawaited(_llmService.stopGeneration());
    if (mounted) {
      state = state.copyWith(isGenerating: false, streamingContent: '');
    }
  }

  @override
  void dispose() {
    if (state.isGenerating) unawaited(_llmService.stopGeneration());
    ++_requestId;
    super.dispose();
  }

  /// Initialize chat for a document.
  Future<void> initialize(int documentId) async {
    debugPrint('ChatNotifier: Initializing for document $documentId');

    state = state.copyWith(
      documentId: documentId,
      isLoading: true,
      clearError: true,
    );

    try {
      // Load existing messages
      final messages = await _repository.getMessages(documentId);
      if (!mounted) return;

      state = state.copyWith(messages: messages, isLoading: false);

      debugPrint('ChatNotifier: Loaded ${messages.length} messages');
    } catch (e) {
      if (!mounted) return;
      debugPrint('ChatNotifier: Failed to load messages: $e');
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to load messages: ${e.toString()}',
      );
    }
  }

  /// Send a message and get a response.
  Future<void> sendMessage(
    String content, {
    InputMethod inputMethod = InputMethod.text,
  }) =>
      _answerMessage(content, inputMethod: inputMethod);

  Future<void> _answerMessage(
    String content, {
    InputMethod inputMethod = InputMethod.text,
    ChatMessage? existingMessage,
  }) async {
    final documentId = state.documentId;
    if (documentId == null || content.trim().isEmpty || state.isInputDisabled)
      return;
    final requestId = ++_requestId;
    state = state.copyWith(
      isGenerating: true,
      clearError: true,
      activity: 'Finding evidence…',
    );

    try {
      debugPrint(
        'ChatNotifier: Sending message: "${content.substring(0, content.length.clamp(0, 50))}..."',
      );

      // Create and save user message
      final userMessage = ChatMessage.user(
        documentId: documentId,
        content: content.trim(),
        inputMethod: inputMethod,
      );

      final savedUserMessage =
          existingMessage ?? await _repository.saveMessage(userMessage);
      if (!_isCurrent(requestId)) return;
      if (savedUserMessage == null) {
        state = state.copyWith(
          isGenerating: false,
          error: 'Failed to save message',
        );
        return;
      }

      // Add user message to state
      state = state.copyWith(
        messages: [...state.messages, savedUserMessage],
        isGenerating: true,
        streamingContent: '',
        clearError: true,
      );

      // Check cache first
      final cachedAnswer = await _repository.getCachedAnswer(
        documentId,
        content.trim(),
      );
      if (!_isCurrent(requestId)) return;

      if (cachedAnswer != null) {
        debugPrint('ChatNotifier: Cache hit!');

        // Convert page numbers to Citation objects
        final citations = cachedAnswer.citations
            .map(
              (pageNum) =>
                  Citation(pageNumber: pageNum, chunkIndex: 0, text: ''),
            )
            .toList();

        final assistantMessage = ChatMessage.assistant(
          documentId: documentId,
          content: cachedAnswer.answer,
          citations: citations,
        );

        final savedAssistant = await _repository.saveMessage(assistantMessage);
        if (!_isCurrent(requestId)) return;
        if (savedAssistant != null) {
          state = state.copyWith(
            messages: [...state.messages, savedAssistant],
            isGenerating: false,
          );
        }
        return;
      }

      final direct = await _ragService.lookup(documentId, content);
      if (!_isCurrent(requestId)) return;
      if (direct != null) {
        final refs = direct.evidence.entries
            .map((e) =>
                Citation(pageNumber: e.key, chunkIndex: 0, text: e.value))
            .toList();
        final saved = await _repository.saveMessage(ChatMessage.assistant(
            documentId: documentId, content: direct.text, citations: refs));
        if (!_isCurrent(requestId)) return;
        if (saved == null) throw StateError('Could not save answer');
        state = state.copyWith(
            messages: [...state.messages, saved], isGenerating: false);
        return;
      }

      // Retrieve relevant context
      debugPrint('ChatNotifier: Retrieving context...');
      final retrievalResult = await _ragService.retrieve(
        documentId,
        content.trim(),
      );
      if (!_isCurrent(requestId)) return;

      if (!retrievalResult.isSuccess) {
        debugPrint('ChatNotifier: Retrieval failed: ${retrievalResult.error}');
        state = state.copyWith(
          isGenerating: false,
          error: retrievalResult.error ?? 'No relevant content found',
        );
        return;
      }

      // Generate response
      debugPrint('ChatNotifier: Generating response...');
      state = state.copyWith(
        activity: _llmService.isModelLoaded
            ? 'Preparing your answer…'
            : 'Preparing offline AI…',
      );
      if (!_llmService.isModelLoaded) {
        final ready = await _llmService
            .initialize()
            .timeout(const Duration(seconds: 60), onTimeout: () => false);
        if (!_isCurrent(requestId)) return;
        if (!ready) {
          state = state.copyWith(
              isGenerating: false, error: _llmService.startupMessage);
          return;
        }
      }
      state = state.copyWith(activity: 'Reading the selected passages…');
      final generationResult = await _llmService.generate(
        query: content.trim(),
        retrievalResult: retrievalResult,
        conversationHistory: state.messages.sublist(
          0,
          state.messages.length - 1,
        ),
        onToken: (token) {
          if (!_isCurrent(requestId)) return;
          state = state.copyWith(
            streamingContent: state.streamingContent + token,
            activity: 'Writing your answer…',
          );
        },
      );

      if (!_isCurrent(requestId)) return;
      if (!generationResult.isSuccess) {
        debugPrint(
          'ChatNotifier: Generation failed: ${generationResult.error}',
        );
        state = state.copyWith(
          isGenerating: false,
          error: generationResult.error ?? 'Failed to generate response',
        );
        return;
      }

      // Save assistant message
      final assistantMessage = ChatMessage.assistant(
        documentId: documentId,
        content: generationResult.response,
        citations: generationResult.citations,
      );

      final savedAssistant = await _repository.saveMessage(assistantMessage);
      if (!_isCurrent(requestId)) return;
      if (savedAssistant != null) {
        state = state.copyWith(
          messages: [...state.messages, savedAssistant],
          isGenerating: false,
          streamingContent: '',
        );

        // Cache the response
        await _repository.cacheAnswer(
          documentId: documentId,
          question: content.trim(),
          answer: generationResult.response,
          context: retrievalResult.context,
          citations: generationResult.citations.map((c) => c.toJson()).toList(),
        );
      }

      debugPrint('ChatNotifier: Response generated successfully');
    } catch (e) {
      if (!_isCurrent(requestId)) return;
      debugPrint('ChatNotifier: Error during message processing: $e');
      state = state.copyWith(
        isGenerating: false,
        error: 'An error occurred: ${e.toString()}',
      );
    } finally {
      if (_isCurrent(requestId)) {
        state = state.copyWith(isGenerating: false, streamingContent: '');
      }
    }
  }

  /// Clear the conversation.
  Future<void> clearConversation() async {
    final documentId = state.documentId;
    if (documentId == null) return;

    cancelGeneration();
    debugPrint('ChatNotifier: Clearing conversation');

    await _repository.clearMessages(documentId);
    if (!mounted) return;
    state = state.copyWith(
      messages: [],
      streamingContent: '',
      clearError: true,
    );
  }

  /// Clear the current error.
  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Retry the last failed message.
  Future<void> retryLastMessage() async {
    if (state.isInputDisabled) return;
    final lastUser = state.lastUserMessage;
    if (lastUser == null) return;

    // Reuse the saved question on failure instead of inserting a duplicate.
    ChatMessage? existingMessage;
    final messages = state.messages.toList();
    if (messages.isNotEmpty && messages.last.isUser) {
      existingMessage = messages.removeLast();
      state = state.copyWith(messages: messages, clearError: true);
    }

    await _answerMessage(
      lastUser.content,
      inputMethod: lastUser.inputMethod,
      existingMessage: existingMessage,
    );
  }
}
