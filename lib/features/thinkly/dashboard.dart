import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'automation.dart';
import 'plan.dart';
import 'today.dart';
import 'listen.dart';
import 'access.dart';

const tabs16 = ['/home', '/ask', '/scan', '/agents', '/library'];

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
      if (i != index) c.go(tabs16[i]);
    },
    destinations: const [
      NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Home',
      ),
      NavigationDestination(
        icon: Icon(Icons.chat_bubble_outline_rounded),
        label: 'Chat',
      ),
      NavigationDestination(
        icon: Icon(Icons.document_scanner_outlined),
        label: 'Scan',
      ),
      NavigationDestination(
        icon: Icon(Icons.auto_awesome_outlined),
        label: 'Agents',
      ),
      NavigationDestination(
        icon: Icon(Icons.auto_stories_outlined),
        label: 'Library',
      ),
    ],
  );
}

class Sunrise extends CustomPainter {
  const Sunrise();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final center = Offset(.81 * w, h * .37);
    canvas.drawCircle(
      center,
      w * .16,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x77ffe1b6), Color(0x00ffffff)],
        ).createShader(Rect.fromCircle(center: center, radius: w * .16)),
    );
    canvas.drawCircle(
      center,
      w * .062,
      Paint()..color = const Color(0xffffe2ad),
    );
    for (final (i, color) in const [
      0x554cebd1,
      0x9940cebc,
      0x99349c9c,
      0xcc105977,
      0xff103951,
    ].indexed) {
      final y = h * (.48 + i * .095);
      final x = w * (.72 + i * .04);
      final path = Path()
        ..moveTo(w, h)
        ..lineTo(w, y - h * .18)
        ..cubicTo(x, y - h * .22, w * .69, y + h * .35, w * .38, y + h * .23)
        ..quadraticBezierTo(w * .17, y + h * .14, 0, y + h * .3)
        ..lineTo(0, h)
        ..close();
      canvas.drawPath(path, Paint()..color = Color(color));
    }
  }

  @override
  bool shouldRepaint(Sunrise oldDelegate) => false;
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _Dashboard();
}

class _Dashboard extends State<Dashboard> with WidgetsBindingObserver {
  List<Entry> open = [], agents = [];
  int changes = 0;
  bool error = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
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
      final a = await configs();
      int rank(Entry e) => e['due'] == 0 ? 9007199254740991 : e['due'] as int;
      if (mounted)
        setState(() {
          open = t.where((e) => e['done'] != true).toList()
            ..sort((x, y) => rank(x).compareTo(rank(y)));
          agents = a.where(running).toList();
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
    final scheme = Theme.of(c).colorScheme;
    final now = DateTime.now();
    final urgent = open.where((e) {
      final due = e['due'] as int;
      return due > 0 && due < now.millisecondsSinceEpoch;
    }).length;
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 18
        ? 'Good afternoon'
        : 'Good evening';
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
              const SizedBox(height: 14),
              Semantics(
                button: true,
                label: 'Open Today',
                child: GestureDetector(
                  onTap: showTasks,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xff102f50),
                          Color(0xff006c74),
                          Color(0xff29ae9a),
                        ],
                        stops: [0, .63, 1],
                      ),
                    ),
                    child: CustomPaint(
                      painter: const Sunrise(),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 21, 18, 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat(
                                'EEEE, d MMM',
                              ).format(now).toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FractionallySizedBox(
                              widthFactor: .76,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  greeting,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 27,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -.8,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 26),
                            if (!error && (urgent > 0 || changes > 0))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    for (final item in [
                                      if (urgent > 0) '$urgent overdue',
                                      if (changes > 0) '$changes to review',
                                    ])
                                      DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: const Color(0xaa102f50),
                                          borderRadius: BorderRadius.circular(
                                            18,
                                          ),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 6,
                                          ),
                                          child: Text(
                                            item,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    error
                                        ? 'Open Today'
                                        : open.isEmpty
                                        ? 'Plan your day'
                                        : '${open.length} open task${open.length == 1 ? "" : "s"}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  for (final (i, icon, label) in [
                    (0, Icons.add_rounded, 'Add note'),
                    (1, Icons.graphic_eq_rounded, 'Record'),
                    (2, Icons.school_outlined, 'Learn'),
                  ])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              vertical: 14,
                              horizontal: 4,
                            ),
                            backgroundColor: scheme.surfaceContainerLow,
                            shape: RoundedRectangleBorder(
                              side: BorderSide(color: scheme.outlineVariant),
                              borderRadius: BorderRadius.circular(20),
                            ),
                          ),
                          onPressed: () async {
                            if (i == 0) {
                              await showTasks();
                            } else if (i == 1) {
                              await dictate(
                                c,
                                agent: 'You are a meeting assistant.',
                              );
                              if (mounted) await load();
                            } else {
                              c.push('/learn');
                            }
                          },
                          child: Column(
                            children: [
                              CircleAvatar(
                                backgroundColor: scheme.primary.withValues(
                                  alpha: .09,
                                ),
                                child: Icon(icon, color: scheme.primary),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              if (error)
                TextButton(onPressed: load, child: const Text('Refresh')),
              if (changes > 0)
                ListTile(
                  leading: const Icon(Icons.inbox_outlined),
                  title: Text('$changes for review'),
                  onTap: showTasks,
                ),
              Row(
                children: [
                  Expanded(child: Text('Up next', style: title)),
                  TextButton(
                    onPressed: showTasks,
                    child: const Text('See all'),
                  ),
                ],
              ),
              if (open.isEmpty)
                Card(
                  elevation: 0,
                  color: scheme.surfaceContainerLow,
                  child: ListTile(
                    leading: const Icon(Icons.task_alt_rounded),
                    title: Text(error ? 'Open Today' : 'No open tasks'),
                    subtitle: Text(
                      error
                          ? 'Check your reminders'
                          : 'Add a note to track your next step.',
                    ),
                    trailing: const Icon(Icons.add),
                    onTap: showTasks,
                  ),
                ),
              for (final e in open.take(3)) task(e),
              const Divider(height: 26),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.notifications_none_rounded,
                  color: scheme.primary,
                ),
                title: const Text('Task reminders'),
                subtitle: const Text('Review notes and follow-ups'),
                trailing: const Icon(Icons.chevron_right),
                onTap: showTasks,
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.hub_outlined),
                title: Text(
                  agents.isEmpty ? 'Create an agent' : agents.first['name'],
                ),
                subtitle: Text(
                  agents.isEmpty
                      ? 'Set a goal'
                      : '${agents.first["mode"]} · ${agents.first["space"]}',
                ),
                onTap: () => c.go('/agents'),
                trailing: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
