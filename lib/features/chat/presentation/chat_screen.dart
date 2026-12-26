import '../../thinkly/ask.dart';
import '../../thinkly/reminders.dart';
import '../../thinkly/task_time.dart';
import '../../thinkly/listen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/constants.dart';
import '../../../core/preferences/user_preferences.dart';
import '../../../core/theme/app_theme_data.dart';
import '../../../core/widgets/widgets.dart';
import '../../../core/widgets/glass_surface.dart';
import 'widgets/generation_status.dart';
import '../../../routing/app_router.dart';
import '../../library/domain/document.dart';
import '../../library/providers/library_provider.dart';
import '../../voice/data/tts_service.dart';
import '../domain/chat_message.dart';
import '../data/llm_service.dart';
import '../providers/chat_provider.dart';
import 'widgets/citation_badge.dart';
import 'widgets/document_dna_strip.dart';
import 'widgets/empty_chat_view.dart';
import 'widgets/living_chat_input.dart';
import 'widgets/message_actions_sheet.dart';
import 'widgets/message_bubble.dart';

/// Main chat screen for document Q&A.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.documentId});

  /// The ID of the document to chat about.
  final int documentId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  bool _showScrollToBottom = false;
  int _lastAutoReadMessageId = -1;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(chatProvider.notifier).initialize(widget.documentId);
        ref.read(llmServiceProvider).initialize();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    // Show FAB when user has scrolled up >150px from the bottom.
    final distanceFromBottom = _scrollController.position.maxScrollExtent -
        _scrollController.position.pixels;
    final shouldShow = distanceFromBottom > 150;
    if (shouldShow != _showScrollToBottom) {
      setState(() => _showScrollToBottom = shouldShow);
    }
  }

  void _scrollToBottom() {
    if (mounted && _scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _handleBack() {
    ref.read(chatProvider.notifier).cancelGeneration();
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.library);
    }
  }

  void _handleSend(String message) {
    if (TaskTime.request(message)) {
      reminders(context, message);
      return;
    }
    ref.read(appHapticsProvider).light();
    ref.read(chatProvider.notifier).sendMessage(message);
    Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
  }

  void _handleCitationTap(Citation citation, Document document) {
    ref.read(appHapticsProvider).medium();
    // Show citation details in a bottom sheet
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppDimensions.radiusLg),
        ),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(AppDimensions.spacingLg),
        child: CitationCard(
          citation: citation,
          onNavigate: () {
            Navigator.pop(context);
            context.push(
              '${AppRoutes.documentReader(document.id.toString())}?page=${citation.pageNumber}',
              extra: 'chat',
            );
          },
        ),
      ),
    );
  }

  void _handleDnaPageTap(int page, Document document) {
    ref.read(appHapticsProvider).light();
    context.push(
      '${AppRoutes.documentReader(document.id.toString())}?page=$page',
      extra: 'chat',
    );
  }

  void _handleVoiceStart() async {
    ref.read(appHapticsProvider).medium();
    final result = await dictate(context);

    if (mounted && result != null && result.isNotEmpty) {
      if (TaskTime.request(result)) {
        await reminders(context, result);
        return;
      }
      ref
          .read(chatProvider.notifier)
          .sendMessage(result, inputMethod: InputMethod.voice);
      Future.delayed(const Duration(milliseconds: 100), _scrollToBottom);
    }
  }

  void _handleClearChat() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Conversation'),
        content: const Text(
          'This will delete all messages in this conversation. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.errorRed),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      ref.read(appHapticsProvider).heavy();
      ref.read(chatProvider.notifier).clearConversation();
    }
  }

  /// Build a map of pageNumber → citation count from all AI messages.
  Map<int, int> _computeCitationCounts(List<ChatMessage> messages) {
    final counts = <int, int>{};
    for (final msg in messages) {
      if (!msg.isAssistant) continue;
      for (final c in msg.citations) {
        counts[c.pageNumber] = (counts[c.pageNumber] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Generate smart conversation starters based on the document.
  List<String> _suggestedQuestions(Document? doc) {
    if (doc == null) return const [];
    return [
      'What is this document about?',
      'Summarize the key points.',
      'What are the main arguments?',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatProvider);
    final libraryState = ref.watch(libraryProvider);
    final theme = Theme.of(context).extension<AppThemeData>()!;

    final document = libraryState.documents
        .where((d) => d.id == widget.documentId)
        .firstOrNull;

    final citationCounts = _computeCitationCounts(chatState.messages);

    final prefs = ref.watch(userPreferencesProvider);

    // Listen for new messages: scroll + auto-read TTS (if enabled)
    ref.listen<ChatState>(chatProvider, (prev, next) {
      final grew = (prev?.messages.length ?? 0) < next.messages.length;
      final streaming = next.streamingContent.isNotEmpty &&
          next.streamingContent != prev?.streamingContent;
      if ((grew || streaming) && !_showScrollToBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_scrollController.hasClients || _showScrollToBottom)
            return;
          if (streaming) {
            _scrollController
                .jumpTo(_scrollController.position.maxScrollExtent);
          } else {
            _scrollToBottom();
          }
        });
      }
      if (grew) {
        // Auto-read the new assistant message if enabled
        final newMsg = next.messages.last;
        if (prefs.autoReadResponses &&
            newMsg.isAssistant &&
            newMsg.id != null &&
            newMsg.id != _lastAutoReadMessageId &&
            newMsg.content.isNotEmpty) {
          _lastAutoReadMessageId = newMsg.id!;
          ref.read(ttsServiceProvider).speak(newMsg.content);
        }
      }
    });

    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          ref.read(chatProvider.notifier).cancelGeneration();
        } else {
          _handleBack();
        }
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        appBar: _buildAppBar(context, document),
        floatingActionButton:
            _showScrollToBottom ? _buildScrollToBottomFab(theme) : null,
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        body: GlassBackdrop(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.only(top: kToolbarHeight),
              child: Row(
                children: [
                  // Main chat column
                  Expanded(
                    child: Column(
                      children: [
                        if (chatState.error != null)
                          _buildErrorBanner(theme, chatState),
                        Expanded(
                          child: chatState.isLoading
                              ? const Center(
                                  child: LoadingIndicator(useGradient: true),
                                )
                              : chatState.messages.isEmpty
                                  ? EmptyChatView(
                                      documentTitle:
                                          document?.title ?? 'Document',
                                      onSampleQuestion: _handleSend,
                                    )
                                  : _buildMessageList(chatState, document),
                        ),
                        if (!chatState.isGenerating &&
                            chatState.messages.isNotEmpty &&
                            chatState.messages.last.isAssistant)
                          Align(
                              alignment: Alignment.centerLeft,
                              child: Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Speak(chatState.messages.last.content),
                                    PopupMenuButton<String>(
                                      tooltip: 'Use this answer',
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                            value: 'Tutor',
                                            child: Text('Explain with Tutor')),
                                        PopupMenuItem(
                                            value: 'Writing coach',
                                            child: Text(
                                                'Summarise with Writing coach')),
                                        PopupMenuItem(
                                            value: 'Reminder',
                                            child: Text('Set a reminder')),
                                      ],
                                      onSelected: (role) {
                                        final text =
                                            chatState.messages.last.content;
                                        if (role == 'Reminder') {
                                          reminders(context, text);
                                          return;
                                        }
                                        final task = role == 'Tutor'
                                            ? 'Explain in simple steps'
                                            : 'Summarise in three bullets';
                                        Navigator.of(context).push(
                                            MaterialPageRoute(
                                                builder: (_) => AskScreen(
                                                    role: role,
                                                    instruction: task,
                                                    initialText:
                                                        '$task using this excerpt: ${text.characters.take(430)}')));
                                      },
                                      child: const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Text('Use answer ▾')),
                                    )
                                  ])),
                        if (chatState.isGenerating)
                          GenerationStatus(
                            label: chatState.activity,
                            onStop: () => ref
                                .read(chatProvider.notifier)
                                .cancelGeneration(),
                          ),
                        LivingChatInput(
                          onSend: _handleSend,
                          onVoiceStart: _handleVoiceStart,
                          suggestions: chatState.messages.isEmpty
                              ? _suggestedQuestions(document)
                              : const [],
                          isDisabled: chatState.isInputDisabled,
                        ),
                      ],
                    ),
                  ),
                  // Document DNA strip — only if the document has pages and
                  // there's at least one citation.
                  if (document != null &&
                      document.pageCount > 0 &&
                      citationCounts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 4,
                      ),
                      child: DocumentDnaStrip(
                        pageCount: document.pageCount,
                        citationCounts: citationCounts,
                        onPageTap: (p) => _handleDnaPageTap(p, document),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, Document? document) {
    final theme = Theme.of(context).extension<AppThemeData>()!;
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: const GlassSurface(radius: 0, child: SizedBox.expand()),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back),
        tooltip: 'Back to Library',
        onPressed: _handleBack,
      ),
      title: Tooltip(
        message: document?.title ?? 'Chat',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              document?.title ?? 'Chat',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Private document chat',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: theme.textSecondary,
              ),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.menu_book_rounded),
          tooltip: 'Open in Reader',
          onPressed: document != null
              ? () {
                  ref.read(appHapticsProvider).light();
                  context.push(
                    AppRoutes.documentReader(document.id.toString()),
                    extra: 'chat',
                  );
                }
              : null,
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            if (value == 'clear') _handleClearChat();
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'clear',
              child: Row(
                children: [
                  Icon(Icons.delete_outline, size: 20),
                  SizedBox(width: 12),
                  Text('Clear conversation'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildErrorBanner(AppThemeData theme, ChatState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: GlassSurface(
        blur: false,
        radius: 20,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline_rounded, color: theme.error, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Couldn’t finish that answer',
                    style: TextStyle(
                      color: theme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss error',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => ref.read(chatProvider.notifier).clearError(),
                ),
              ],
            ),
            Text(
              state.error!,
              style: TextStyle(
                color: theme.textSecondary,
                fontSize: 13,
                height: 1.45,
              ),
            ),
            if (state.lastUserMessage != null)
              TextButton.icon(
                onPressed: state.isInputDisabled
                    ? null
                    : () => ref.read(chatProvider.notifier).retryLastMessage(),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Try again'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageList(ChatState state, Document? document) {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      itemCount: state.messages.length + (state.isGenerating ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == state.messages.length && state.isGenerating) {
          if (state.streamingContent.isEmpty) return const SizedBox.shrink();
          return MessageBubble(
            message: ChatMessage.streaming(widget.documentId),
            streamingContent: state.streamingContent,
          );
        }

        final message = state.messages[index];
        return MessageBubble(
          message: message,
          onCitationTap: document != null
              ? (citation) => _handleCitationTap(citation, document)
              : null,
          onLongPress: () => _handleMessageLongPress(message),
        );
      },
    );
  }

  void _handleMessageLongPress(ChatMessage message) {
    ref.read(appHapticsProvider).medium();
    MessageActionsSheet.show(
      context,
      message: message,
      onRegenerate: !message.isUser
          ? null
          : () async {
              await ref.read(chatProvider.notifier).retryLastMessage();
            },
    );
  }

  Widget _buildScrollToBottomFab(AppThemeData theme) {
    return GestureDetector(
      onTap: () {
        ref.read(appHapticsProvider).light();
        _scrollToBottom();
      },
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: theme.accentGradient,
          boxShadow: [
            BoxShadow(
              color: theme.shadow,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          Icons.arrow_downward_rounded,
          color: Theme.of(context).colorScheme.onPrimary,
          size: 22,
        ),
      ),
    );
  }
}
