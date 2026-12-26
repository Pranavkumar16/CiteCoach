import '../../core/theme/task_tone.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart';
import 'automation.dart';
import 'plan.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../chat/data/llm_service.dart';
import '../setup/providers/setup_provider.dart';
import 'study.dart';
import 'today.dart';
import 'listen.dart';
import 'access.dart';

const tabs16 = ['/home', '/study', '/agents', '/library'];

class Dock16 extends StatelessWidget {
  final int index;
  const Dock16(this.index, {super.key});
  @override
  Widget build(BuildContext c) => NavigationBar(
        height: 68,
        elevation: 0,
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        selectedIndex: index,
        onDestinationSelected: (i) {
          if (i != index) {
            HapticFeedback.selectionClick();
            c.go(tabs16[i]);
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            label: 'Study',
          ),
          NavigationDestination(
            icon: Icon(Icons.hub_outlined),
            label: 'Agents',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            label: 'Library',
          ),
        ],
      );
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _Dashboard();
}

class _Dashboard extends State<Dashboard> with WidgetsBindingObserver {
  List<Entry> open = [];
  int changes = 0;
  bool error = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final container = ProviderScope.containerOf(context, listen: false);
      if (container.read(setupProvider).isModelDownloaded)
        container.read(llmServiceProvider).initialize();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    try {
      final t = await tracked();

      int rank(Entry e) => e['due'] == 0 ? 9007199254740991 : e['due'] as int;
      if (mounted)
        setState(() {
          open = t.where((e) => e['done'] != true).toList()
            ..sort((x, y) => rank(x).compareTo(rank(y)));

          changes = reviews().length;
          error = false;
        });
    } catch (_) {
      if (mounted) setState(() => error = true);
    }
  }

  Future<void> showTasks() async {
    await today(context);
    if (mounted) await load();
  }

  Widget task(Entry e) {
    final due = e['due'] as int;
    final date = DateTime.fromMillisecondsSinceEpoch(due);
    final late = due > 0 && date.isBefore(DateTime.now());
    final when = due == 0
        ? 'No deadline'
        : DateFormat(
            DateUtils.isSameDay(date, DateTime.now())
                ? "'Today' · h:mm a"
                : 'EEE d MMM · h:mm a',
          ).format(date);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      horizontalTitleGap: 6,
      leading: IconButton(
        tooltip: 'Mark done',
        icon: const Icon(Icons.radio_button_unchecked),
        onPressed: () async {
          try {
            await bridge14.invokeMethod('done', {'id': e['id']});
            await load();
          } catch (_) {
            if (mounted) await showTasks();
          }
        },
      ),
      title: Text(
        e['title'],
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        late ? 'Overdue · $when' : when,
        style: TextStyle(
          fontSize: 12,
          color: late ? Theme.of(context).colorScheme.error : null,
        ),
      ),
      onTap: showTasks,
    );
  }

  @override
  Widget build(BuildContext c) {
    final title = Theme.of(
      c,
    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold);
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      'assets/icons/app_icon.png',
                      width: 32,
                      height: 32,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text('Thinkly', style: title)),
                  IconButton(
                    tooltip: 'Privacy and alerts',
                    onPressed: () => deviceSettings(c),
                    icon: const Icon(Icons.shield_outlined),
                  ),
                  IconButton(
                    tooltip: 'Settings',
                    onPressed: () => c.push('/settings'),
                    icon: const Icon(Icons.settings_outlined),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text('What can I help with?',
                  style: Theme.of(c).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700, letterSpacing: -.6)),
              const SizedBox(height: 16),
              Material(
                  color: const Color(0xff102F50),
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(26),
                  child: Ink(
                      decoration: const BoxDecoration(
                          gradient: LinearGradient(colors: [
                        Color(0xff102F50),
                        Color(0xff075269),
                        Color(0xff00695F)
                      ])),
                      child: InkWell(
                          onTap: () => c.push('/ask'),
                          child: const Padding(
                              padding: EdgeInsets.fromLTRB(18, 23, 16, 23),
                              child: Row(children: [
                                Icon(Icons.auto_awesome_rounded,
                                    color: Color(0xff98f7ce)),
                                SizedBox(width: 12),
                                Expanded(
                                    child: Text('Ask a question',
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white))),
                                Icon(Icons.arrow_forward_rounded,
                                    color: Colors.white)
                              ]))))),
              const SizedBox(height: 14),
              LayoutBuilder(builder: (ctx, b) {
                final width = (b.maxWidth - 12) / 2;
                return Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final item
                      in <(IconData, String, TaskTone, VoidCallback)>[
                    (
                      Icons.subject_rounded,
                      'Summarise a document',
                      TaskTone.document,
                      () => c.push('/scan?goal=summary')
                    ),
                    (
                      Icons.graphic_eq_rounded,
                      'Turn a meeting into tasks',
                      TaskTone.meeting,
                      () async {
                        await dictate(c, agent: 'You are a meeting assistant.');
                        if (mounted) await load();
                      }
                    ),
                    (
                      Icons.school_outlined,
                      'Study & Practise',
                      TaskTone.learning,
                      () => c.go('/study')
                    ),
                    (
                      Icons.document_scanner_outlined,
                      'Scan notes',
                      TaskTone.notes,
                      () => c.push('/scan')
                    ),
                  ])
                    SizedBox(
                        width: width,
                        child: HomeAction(item.$1, item.$2, item.$3, item.$4))
                ]);
              }),
              if (savedLessons().isNotEmpty) ...[
                const SizedBox(height: 20),
                ListTile(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    tileColor: Theme.of(c).colorScheme.surfaceContainerLow,
                    leading: const Icon(Icons.bookmark_outline),
                    title: const Text('Continue studying'),
                    subtitle: Text(savedLessons().first.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.arrow_forward),
                    onTap: () => c.go('/study')),
              ],
              const SizedBox(height: 18),
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_none_rounded),
                  title: const Text('Task reminders'),
                  subtitle: const Text('Add a note or set a reminder'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: showTasks),
              if (error)
                TextButton(onPressed: load, child: const Text('Refresh')),
              if (changes > 0)
                ListTile(
                  leading: const Icon(Icons.inbox_outlined),
                  title: Text('$changes for review'),
                  onTap: showTasks,
                ),
              if (open.isNotEmpty)
                Row(
                  children: [
                    Expanded(child: Text('Up next', style: title)),
                    TextButton(
                      onPressed: showTasks,
                      child: const Text('See all'),
                    ),
                  ],
                ),
              for (final e in open.take(3)) task(e),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeAction extends StatelessWidget {
  const HomeAction(this.icon, this.title, this.tint, this.onTap, {super.key});
  final IconData icon;
  final String title;
  final TaskTone tint;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
        color: tint.fill(colors.brightness),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
                color: tint.ink(colors.brightness).withValues(alpha: .14))),
        child: InkWell(
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        tint.badge(context, icon, onTint: true),
                        const Spacer(),
                        Icon(Icons.north_east,
                            size: 16, color: tint.ink(colors.brightness))
                      ]),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                          constraints: BoxConstraints(
                              minHeight:
                                  MediaQuery.textScalerOf(context).scale(16) *
                                      2.6),
                          child: Text(title,
                              style: TextStyle(
                                  fontSize: 16,
                                  height: 1.25,
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurface))),
                    ]))));
  }
}
