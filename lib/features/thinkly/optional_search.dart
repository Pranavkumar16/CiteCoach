import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'plan.dart';

const searchKey = 'ask.onlineSearch';
bool get searchEnabled => Plan.prefs.getBool(searchKey) ?? false;

class OptionalSearch extends StatefulWidget {
  const OptionalSearch(this.draft, {super.key});
  final String draft;
  @override
  State<OptionalSearch> createState() => _OptionalSearchState();
}

class _OptionalSearchState extends State<OptionalSearch> {
  late final input = TextEditingController(text: widget.draft);
  String provider = 'DuckDuckGo';
  bool launching = false;
  String? error;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final query = input.text.trim();
    if (!searchEnabled || launching || query.isEmpty) return;
    setState(() {
      launching = true;
      error = null;
    });
    try {
      final uri = provider == 'Google'
          ? Uri.https('www.google.com', '/search', {'q': query})
          : Uri.https('duckduckgo.com', '/', {'q': query});
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        throw StateError('Search unavailable');
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted)
        setState(() {
          launching = false;
          error =
              'No compatible search app opened. Go back to continue offline.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Search online')),
      body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(18), children: [
        const Text(
            'The selected search provider will receive the text below. Remove anything private. Thinkly adds no documents, memory or previous messages.'),
        const SizedBox(height: 16),
        DropdownButton<String>(
            value: provider,
            items: const [
              DropdownMenuItem(value: 'DuckDuckGo', child: Text('DuckDuckGo')),
              DropdownMenuItem(value: 'Google', child: Text('Google')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => provider = v);
            }),
        TextField(
            controller: input,
            enabled: !launching,
            maxLines: 5,
            minLines: 1,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'Search text'),
            onChanged: (_) => setState(() {})),
        FilledButton.icon(
            icon: const Icon(Icons.open_in_new),
            onPressed: launching || input.text.trim().isEmpty ? null : search,
            label: const Text('Search in browser')),
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Stay offline')),
        if (error != null) Text(error!),
        const SizedBox(height: 12),
        const Text(
            'Results open outside Thinkly. To discuss a result privately, copy a short passage and paste it into Ask.'),
      ])));
}
