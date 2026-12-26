import 'package:flutter/material.dart';
import 'plan.dart';
import 'web_page.dart';

const searchKey = 'ask.websiteReading';
bool get searchEnabled => Plan.prefs.getBool(searchKey) ?? false;

const autoWebKey = 'ask.autoWeb';
bool get autoWeb => Plan.prefs.getBool(autoWebKey) ?? false;
const webNotice =
    'When Web is on, general questions go to DuckDuckGo, with Bing as a fallback. Short follow-ups can include the preceding web question. Thinkly reads up to three results and checks supported gold prices on GoldRate24. Links go directly to the site. Sites see your IP address. Avoid private details.';

class OptionalSearch extends StatefulWidget {
  const OptionalSearch(this.draft, {super.key, this.page});
  final String draft;
  final WebPage? page;
  @override
  State<OptionalSearch> createState() => _OptionalSearchState();
}

class _OptionalSearchState extends State<OptionalSearch> {
  late final input = TextEditingController(
      text: widget.page?.uri.toString() ??
          (widget.draft.trim().startsWith('https://')
              ? widget.draft.trim()
              : ''));
  late WebPage? page = widget.page;
  final reader = PageReader();
  bool loading = false;
  String? error;

  @override
  void dispose() {
    reader.cancel();
    input.dispose();
    super.dispose();
  }

  Future<void> read() async {
    if (!searchEnabled || loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      error = null;
      page = null;
    });
    try {
      final result = await reader.read(input.text);
      if (mounted && searchEnabled) page = result;
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error =
          'Unable to read this page. Check your connection or try another public link.';
    } finally {
      if (mounted)
        setState(() {
          loading = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Read website')),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(18), children: [
        const Text(
            'Read one public page inside Thinkly. The site receives the URL and your IP address when you tap Read. Your questions and documents stay on this phone.'),
        const SizedBox(height: 18),
        TextField(
            controller: input,
            enabled: !loading,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 2048,
            maxLines: 3,
            minLines: 1,
            onChanged: (_) => setState(() {
                  page = null;
                  error = null;
                }),
            decoration: const InputDecoration(
                labelText: 'Public website link',
                hintText: 'https://example.org',
                border: OutlineInputBorder())),
        FilledButton.icon(
            onPressed: loading || input.text.trim().isEmpty ? null : read,
            icon: const Icon(Icons.language),
            label: Text(loading ? 'Reading…' : 'Read')),
        if (loading) const LinearProgressIndicator(),
        if (error != null)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(error!,
                  style:
                      TextStyle(color: Theme.of(context).colorScheme.error))),
        if (page != null) ...[
          const SizedBox(height: 20),
          Text(page!.title, style: Theme.of(context).textTheme.titleLarge),
          SelectableText(page!.uri.toString()),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
              onPressed: () => Navigator.pop(context, page),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Ask about this page')),
          const SizedBox(height: 12),
          const Text(
              'Extracted text · up to 64 KB. Check important answers here.'),
          const Divider(),
          SelectableText(page!.text),
        ] else
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(loading ? 'Cancel' : 'Stay offline')),
      ])));
}
