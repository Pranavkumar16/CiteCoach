import 'automation.dart';
import 'insights.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'actions.dart';
import 'plan.dart';
import 'reminders.dart';

Future<void> today(BuildContext c) async {
  await Navigator.push(c, MaterialPageRoute(builder: (_) => const Today()));
}

Future<int> captureTasks(
  String notes, {
  String source = 'Notes',
  int? selected,
}) => dispatchNotes(notes, source, selected: selected);

Future<void> autoTrack(
  BuildContext c,
  String notes, {
  String source = 'Meetings',
  int? selected,
}) async {
  try {
    final n = await captureTasks(notes, source: source, selected: selected);
    if (!c.mounted || n == 0) return;
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            n == -2
                ? 'Review suggestions in Today'
                : n < 0
                ? 'Free slots full. Review remaining tasks in Today.'
                : '$n new tasks in Today',
          ),
          action: SnackBarAction(
            label: 'View',
            onPressed: () {
              if (c.mounted) today(c);
            },
          ),
        ),
      );
  } catch (_) {
    if (c.mounted)
      ScaffoldMessenger.of(c).showSnackBar(
        const SnackBar(content: Text('Check Today to verify your tasks.')),
      );
  }
}

class Today extends StatefulWidget {
  const Today({super.key});
  @override
  State<Today> createState() => _Today();
}

class _Today extends State<Today> with WidgetsBindingObserver {
  final notes = TextEditingController();
  List<Entry> queue = [];
  List<Map<String, dynamic>> rows = [];
  bool enabled = true, busy = false;
  String message = '';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    notes.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) load();
  }

  Future<void> load() async {
    try {
      final data = await bridge14.invokeMapMethod<String, dynamic>('list');
      if (!mounted || data == null) return;
      setState(() {
        final current = (data['items'] as List)
            .map((e) => jsonDecode(e as String) as Entry)
            .where((e) => e['done'] != true)
            .map((e) => e['id'])
            .toSet();
        queue = reviews()
            .where(
              (r) =>
                  (r['task'] == null || current.contains(r['task'])) &&
                  (r['by'] == 0 ||
                      Plan.pro ||
                      Plan.prefs.getInt('keep_agent') == r['by']),
            )
            .toList();
        enabled = data['enabled'] == true;
        rows = (data['items'] as List)
            .map((s) => jsonDecode(s as String) as Map<String, dynamic>)
            .where((e) => e.containsKey('key'))
            .toList();
        int order(Map<String, dynamic> t) =>
            t['due'] == 0 ? 9000000000000000 : t['due'] as int;
        rows.sort((a, b) => order(a).compareTo(order(b)));
      });
    } catch (_) {
      if (mounted)
        setState(
          () => message = 'Could not refresh tasks. Pull down to retry.',
        );
    }
  }

  Future<void> add() async {
    if (busy || notes.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      final n = await captureTasks(notes.text);
      if (!mounted) return;
      message = n == -2
          ? 'Check the suggestions above.'
          : n < 0
          ? 'Five active tasks reached. Upgrade or complete a task, then retry.'
          : n == 0
          ? 'No new actions found. Try “Sam will send the report by Friday.”'
          : 'Added $n to Today.';
      if (n > 0) notes.clear();
      if (n == -1) {
        await Plan.show(
          context,
          'All five task slots are in use. Finish one to free a slot, or keep every project active with Pro. Your notes are still here.',
        );
        if (!mounted) return;
        if (Plan.pro)
          message = 'Tap Track action items to add the remaining tasks.';
      }
      await load();
    } catch (_) {
      message = 'Could not add tasks. Try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String stamp(int ms) => DateFormat(
    'EEE d MMM, h:mm a',
  ).format(DateTime.fromMillisecondsSinceEpoch(ms));
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final active = rows.where((r) => r['done'] != true).toList();
    String group(Map<String, dynamic> t) {
      if (t['done'] == true) return 'Completed';
      if (t['due'] == 0) return 'No deadline';
      final due = DateTime.fromMillisecondsSinceEpoch(t['due'] as int);
      if (due.isBefore(now)) return 'Overdue';
      return DateUtils.isSameDay(due, now) ? 'Due today' : 'Upcoming';
    }

    active.sort((a, b) {
      int deadline(Map<String, dynamic> task) =>
          task['due'] == 0 ? 9007199254740991 : task['due'] as int;
      return deadline(a).compareTo(deadline(b));
    });
    final overdue = active.where((t) => group(t) == 'Overdue').length;
    final due = active.where((t) => group(t) == 'Due today').length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Thinkly Today'),
        actions: [
          TextButton(
            onPressed: () async {
              await Plan.show(context);
              await load();
            },
            child: Text(Plan.pro ? 'Pro' : 'View Pro'),
          ),
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            tooltip: 'Reminders',
            onPressed: () async {
              await reminders(context);
              await load();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const LinearGradient(
                  colors: [Color(0xff123757), Color(0xff00766b)],
                ),
              ),
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  height: 1.4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(DateFormat('EEEE, d MMMM').format(now)),
                    const SizedBox(height: 8),
                    Text(
                      '${active.length} pending',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 29,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final label in [
                          '$overdue overdue',
                          '$due due today',
                        ])
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .13),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (Plan.pro && active.isNotEmpty)
                      Text(
                        'Focus on ${active.first["title"]}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    const Divider(color: Colors.white30),
                    Text(
                      Plan.pro
                          ? '8 AM briefing · Daily follow-ups'
                          : '8 AM briefing · Daily follow-ups · 5 slots',
                    ),
                  ],
                ),
              ),
            ),
            ReviewQueue(queue, load),
            if (!enabled)
              FilledButton.tonalIcon(
                onPressed: () => bridge14.invokeMethod('settings'),
                icon: const Icon(Icons.notifications_off_outlined),
                label: const Text('Enable alerts in notification settings'),
              ),
            const SizedBox(height: 18),
            Card(
              child: ListTile(
                leading: const Icon(Icons.insights_outlined),
                title: const Text('Last 7 days'),
                subtitle: Text(weekText(rows, now)),
                trailing: const Icon(Icons.history),
                onTap: () => history(context),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Meeting notes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Thinkly tracks English action items from notes, meeting transcripts and imports on this phone. Check inferred times and remove mistakes. Times are local.',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Sam will finish testing by Friday.',
              ),
            ),
            if (rows.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.article_outlined),
                  label: const Text('Try sample notes'),
                  onPressed: busy
                      ? null
                      : () {
                          if (notes.text.trim().isEmpty) {
                            notes.text =
                                'Alex will send the quote in two minutes. Sam will review the report tomorrow at 9 AM.';
                          } else {
                            setState(
                              () => message =
                                  'Clear your notes first to try the sample.',
                            );
                          }
                        },
                ),
              ),
            FilledButton.icon(
              onPressed: busy ? null : add,
              icon: const Icon(Icons.playlist_add_check),
              label: const Text('Track action items'),
            ),
            if (message.isNotEmpty) Text(message),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'No tasks yet. Add notes above or record a meeting.',
                ),
              ),
            for (final name in [
              'Overdue',
              'Due today',
              'Upcoming',
              'No deadline',
              'Completed',
            ])
              if (rows.any((t) => group(t) == name)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 20, bottom: 6),
                  child: Text(
                    name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: name == 'Overdue'
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
                for (final row in rows.where((t) => group(t) == name))
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            row['title'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          if (row['due'] != 0)
                            Text('Due ${stamp(row["due"] as int)}'),
                          if (row['done'] != true && !enabled)
                            const Text('Alerts are off')
                          else if (row['done'] != true)
                            Text('Next alert ${stamp(row["at"] as int)}'),
                          Wrap(
                            children: [
                              if (row['done'] != true && row['due'] != 0)
                                IconButton(
                                  tooltip: 'Add to calendar',
                                  onPressed: () => calendarDraft(context, row),
                                  icon: const Icon(Icons.event_available),
                                ),
                              for (final op in [
                                if (row['done'] != true) ...['done', 'snooze'],
                                'delete',
                              ])
                                TextButton(
                                  onPressed: () async {
                                    await bridge14.invokeMethod(op, {
                                      'id': row['id'],
                                    });
                                    await load();
                                  },
                                  child: Text(
                                    op == 'done'
                                        ? 'Complete'
                                        : op == 'snooze'
                                        ? 'Snooze 10 min'
                                        : 'Remove',
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            const SizedBox(height: 20),
            const Text(
              'Alerts go only to this phone. Android may delay them. Removing a document keeps its tracked tasks until you remove them here.',
            ),
          ],
        ),
      ),
    );
  }
}
