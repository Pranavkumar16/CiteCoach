import 'package:citecoach/core/widgets/liquid_glass.dart';
import 'spaces.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../chat/data/llm_service.dart';
import '../setup/providers/setup_provider.dart';
import 'paper_screen.dart';

class AskScreen extends ConsumerStatefulWidget {
  const AskScreen({super.key});
  @override
  ConsumerState<AskScreen> createState() => _AskState();
}

class _AskState extends ConsumerState<AskScreen> {
  final field = TextEditingController();
  final scroll = ScrollController();
  final messages = <(String, String)>[];
  bool busy = false;
  String partial = '';
  @override
  void initState() {
    super.initState();
    if (ref.read(setupProvider).isModelDownloaded)
      ref.read(llmServiceProvider).initialize();
  }

  void bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients)
          scroll.animateTo(scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut);
      });
  Future<void> send() async {
    final q = field.text.trim();
    if (busy || q.isEmpty) return;
    final history = messages.reversed
        .take(2)
        .toList()
        .reversed
        .map((m) => '${m.$1}: ${m.$2.characters.take(250)}')
        .join('\n');
    field.clear();
    setState(() {
      busy = true;
      messages.add(('You', q));
    });
    bottom();
    try {
      final reply = await ref
          .read(llmServiceProvider)
          .askOffline('$history\nQuestion: $q', onToken: (s) {
        if (!mounted) return;
        setState(() => partial += s);
        bottom();
      });
      if (mounted) messages.add(('Thinkly', reply));
    } catch (_) {
      if (mounted)
        messages.add((
          'Thinkly',
          'I couldn’t answer. Check offline access and try again.'
        ));
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          partial = '';
        });
        bottom();
      }
    }
  }

  @override
  void dispose() {
    field.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ready = ref.watch(setupProvider).isModelDownloaded;
    return Scaffold(
        appBar: AppBar(title: const Text('Ask Thinkly'), actions: [
          if (messages.isNotEmpty)
            IconButton(
                tooltip: 'Clear chat',
                onPressed: busy ? null : () => setState(messages.clear),
                icon: const Icon(Icons.delete_outline)),
          IconButton(
              tooltip: 'Settings',
              onPressed: () => context.push('/settings'),
              icon: const Icon(Icons.settings_outlined))
        ]),
        body: SafeArea(
            child: Column(children: [
          Expanded(
              child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(20),
                  children: [
                LiquidGlass(
                    child: ListTile(
                        textColor: Colors.white,
                        iconColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 8),
                        leading: const Icon(Icons.workspaces_outline),
                        title: const Text("Thinkly Spaces"),
                        subtitle: const Text("Documents, agents and flows"),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const Spaces())))),
                if (messages.isEmpty) ...[
                  const SizedBox(height: 24),
                  Icon(Icons.auto_awesome_rounded,
                      color: colors.primary, size: 62),
                  const SizedBox(height: 20),
                  Text('What would you like to know?',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 28),
                  for (final choice in [
                    ('Why do leaves look green?', Icons.eco_outlined),
                    ('Explain my notes', Icons.library_books_outlined),
                    ('Create a maths test', Icons.school_outlined)
                  ])
                    Card(
                        child: ListTile(
                            leading: Icon(choice.$2),
                            title: Text(choice.$1),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              if (choice.$2 == Icons.school_outlined) {
                                Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                        builder: (_) => const PaperScreen()));
                              } else if (choice.$2 ==
                                  Icons.library_books_outlined) {
                                context.go('/library');
                              } else {
                                field.text = choice.$1;
                                if (ready) send();
                              }
                            })),
                  const SizedBox(height: 15),
                  const Text(
                      'General chat stays in this session. Open a library document for answers with page references.',
                      textAlign: TextAlign.center)
                ],
                for (final m in [
                  ...messages,
                  if (partial.isNotEmpty) ('Thinkly', partial)
                ])
                  Align(
                      alignment: m.$1 == 'You'
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                          constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * .8),
                          padding: const EdgeInsets.all(16),
                          margin: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                              color: m.$1 == 'You'
                                  ? colors.primary
                                  : colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(22)),
                          child: SelectableText(m.$2,
                              style: TextStyle(
                                  color: m.$1 == 'You'
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                  fontSize: 16)))),
                if (busy) const LinearProgressIndicator()
              ])),
          Padding(
              padding: const EdgeInsets.all(14),
              child: ready
                  ? TextField(
                      controller: field,
                      maxLines: 3,
                      minLines: 1,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                          hintText: 'Ask a question',
                          counterText: '',
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26)),
                          suffixIcon: IconButton.filled(
                              tooltip: 'Send',
                              onPressed: busy ? null : send,
                              icon: const Icon(Icons.arrow_upward))))
                  : FilledButton(
                      onPressed: () async {
                        await ref.read(setupProvider.notifier).startDownload();
                        if (context.mounted) context.go('/setup/download');
                      },
                      child: const Text('Download for offline use')))
        ])));
  }
}
