import '../../core/theme/task_tone.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'ask.dart';
import 'listen.dart';
import 'spaces.dart';

class AgentsHome extends StatelessWidget {
  const AgentsHome({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
        appBar: AppBar(title: const Text('Agents')),
        body: SafeArea(
            child: ListView(padding: const EdgeInsets.all(18), children: [
          Text('Who can help?',
              style: theme.textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Choose a helper and start right away.'),
          const SizedBox(height: 18),
          for (final (tone, icon, name, detail, rule) in [
            (
              TaskTone.learning,
              Icons.school_outlined,
              'Tutor',
              'Understand a tricky topic',
              'Explain the topic in small steps. Give a simple example and ask one question to check understanding.'
            ),
            (
              TaskTone.notes,
              Icons.edit_note,
              'Writing coach',
              'Improve a draft',
              'Rewrite the draft clearly, preserve the meaning and explain the main change.'
            ),
            (
              TaskTone.document,
              Icons.insights_outlined,
              'Analyst',
              'Compare choices and spot risks',
              'Compare the options using the facts given. Separate risks from assumptions.'
            ),
            (
              TaskTone.meeting,
              Icons.graphic_eq,
              'Meeting assistant',
              'Turn conversations into tasks',
              ''
            )
          ])
            Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    leading: tone.badge(context, icon),
                    title: Text(name),
                    subtitle: Text(detail),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      if (rule.isEmpty) {
                        dictate(context, agent: 'You are a meeting assistant.');
                        return;
                      }
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  AskScreen(role: name, instruction: rule)));
                    })),
          const SizedBox(height: 14),
          Text('My agents', style: theme.textTheme.titleLarge),
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.folder_open_outlined),
              title: const Text('Use my files and saved agents'),
              subtitle: const Text('Manage files, actions and schedules'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/agent-files')),
          FilledButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('New agent'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const Spaces(startNew: true)))),
        ])));
  }
}
