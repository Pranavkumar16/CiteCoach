import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'task_time.dart';

const _bridge = MethodChannel('thinkly/reminders');

Future<void> reminders(BuildContext context, [String text = '']) async {
  await Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ReminderPage(text)));
}

class SuggestReminders extends StatelessWidget {
  final String text;
  const SuggestReminders(this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final count = TaskTime.suggestions(text).length;
    return OutlinedButton.icon(
        icon: const Icon(Icons.notifications_active_outlined),
        label: Text(count == 0 ? 'Add reminder' : 'Review reminders ($count)'),
        onPressed: () => reminders(context, text));
  }
}

class ReminderPage extends StatefulWidget {
  final String text;
  const ReminderPage(this.text, {super.key});
  @override
  State<ReminderPage> createState() => _Page();
}

class _Page extends State<ReminderPage> with WidgetsBindingObserver {
  late final candidates = TaskTime.suggestions(widget.text);
  List<Map<String, dynamic>> rows = [];
  bool enabled = false, ready = false, saving = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    if (TaskTime.request(widget.text) && candidates.length == 1)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) edit(candidates.first);
      });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) refresh();
  }

  void message(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> refresh() async {
    try {
      final data = await _bridge.invokeMapMethod<String, dynamic>('list');
      if (!mounted || data == null) return;
      setState(() {
        ready = true;
        enabled = data['enabled'] == true;
        rows = [
          for (final row in data['items'] as List)
            jsonDecode(row as String) as Map<String, dynamic>
        ];
      });
    } catch (_) {
      message('Could not read reminders.');
    }
  }

  Future<void> act(String verb, int id) async {
    try {
      await _bridge.invokeMethod(verb, {'id': id});
      await refresh();
    } catch (_) {
      message('Could not update reminder.');
    }
  }

  Future<void> edit(String raw,
      {Map<String, dynamic>? row, bool test = false}) async {
    if (saving) return;
    final now = DateTime.now();
    final parsed = TaskTime.parse(raw, now);
    var date = row != null
        ? DateTime.fromMillisecondsSinceEpoch(row['at'] as int)
        : parsed.at ?? now.add(const Duration(hours: 1));
    var daily = row == null ? parsed.daily : row['daily'] == true;
    String title = test ? 'Your Thinkly reminders are working' : raw;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
              final valid = title.trim().isNotEmpty &&
                  (test || date.isAfter(DateTime.now()));
              return AlertDialog(
                  title: Text(test ? 'Test notification' : 'Review reminder'),
                  content: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        if (test)
                          const Text(
                              'Send a test alert in about 15 seconds. Leave the app open or return to your home screen.')
                        else ...[
                          TextFormField(
                              initialValue: title,
                              maxLength: 320,
                              minLines: 1,
                              maxLines: 4,
                              decoration:
                                  const InputDecoration(labelText: 'Task'),
                              onChanged: (s) => update(() => title = s)),
                          const Text(
                              'Confirm the date and time. Missing details use suggested values.'),
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading:
                                  const Icon(Icons.calendar_today_outlined),
                              title: Text(MaterialLocalizations.of(ctx)
                                  .formatMediumDate(date)),
                              onTap: () async {
                                final start =
                                    DateUtils.dateOnly(DateTime.now());
                                final chosen = await showDatePicker(
                                    context: ctx,
                                    initialDate:
                                        date.isBefore(start) ? start : date,
                                    firstDate: start,
                                    lastDate: DateTime(2101));
                                if (chosen != null && ctx.mounted)
                                  update(() => date = DateTime(
                                      chosen.year,
                                      chosen.month,
                                      chosen.day,
                                      date.hour,
                                      date.minute));
                              }),
                          ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.schedule),
                              title: Text(
                                  TimeOfDay.fromDateTime(date).format(ctx)),
                              onTap: () async {
                                final chosen = await showTimePicker(
                                    context: ctx,
                                    initialTime: TimeOfDay.fromDateTime(date));
                                if (chosen != null && ctx.mounted)
                                  update(() => date = DateTime(
                                      date.year,
                                      date.month,
                                      date.day,
                                      chosen.hour,
                                      chosen.minute));
                              }),
                          if (!date.isAfter(DateTime.now()))
                            Text('Choose a future time.',
                                style: TextStyle(
                                    color: Theme.of(ctx).colorScheme.error)),
                          SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Repeat daily'),
                              value: daily,
                              onChanged: (v) => update(() => daily = v))
                        ]
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed:
                            valid ? () => Navigator.pop(ctx, true) : null,
                        child: Text(test ? 'Send test' : 'Schedule reminder'))
                  ]);
            }));
    if (ok != true || !mounted) return;
    setState(() => saving = true);
    try {
      if (await _bridge.invokeMethod<bool>('permission') != true) {
        message('Allow notifications to schedule reminders.');
        await refresh();
        return;
      }
      if (test) date = DateTime.now().add(const Duration(seconds: 15));
      if (!date.isAfter(DateTime.now())) {
        message('Choose a future time.');
        return;
      }
      await _bridge.invokeMethod('save', {
        'id': row?['id'] ?? 0,
        'title': title.trim(),
        'at': date.millisecondsSinceEpoch,
        'daily': daily
      });
      if (!mounted) return;
      if (row == null && !test) candidates.remove(raw);
      await refresh();
      message(test
          ? 'Test scheduled for about 15 seconds.'
          : 'Reminder scheduled on this phone.');
    } catch (_) {
      message('Could not schedule. Check notification settings and try again.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
        appBar: AppBar(title: const Text('Reminders'), actions: [
          IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Add reminder',
              onPressed: saving ? null : () => edit(''))
        ]),
        body: SafeArea(
            child: RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(18),
                    children: [
                      if (candidates.isNotEmpty) ...[
                        Text('Suggested tasks',
                            style: theme.textTheme.titleLarge),
                        const Text(
                            'Tap a task to check its time. Only confirmed reminders will be scheduled.'),
                        for (final c in candidates)
                          Card(
                              margin: const EdgeInsets.only(top: 10),
                              child: ListTile(
                                  title: Text(c,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis),
                                  trailing:
                                      const Icon(Icons.add_alert_outlined),
                                  onTap: saving ? null : () => edit(c))),
                        const SizedBox(height: 20)
                      ],
                      FilledButton.icon(
                          onPressed: saving ? null : () => edit(''),
                          icon: const Icon(Icons.add),
                          label: const Text('New reminder')),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                          onPressed: saving ? null : () => edit('', test: true),
                          icon: const Icon(Icons.notifications_active_outlined),
                          label: const Text('Test in 15 seconds')),
                      if (ready && !enabled)
                        TextButton(
                            onPressed: () => _bridge.invokeMethod('settings'),
                            child: const Text('Open notification settings')),
                      const SizedBox(height: 12),
                      Text('On this phone', style: theme.textTheme.titleLarge),
                      const Text(
                          'Works offline. Android may delay alerts to save power. Pull down to refresh.'),
                      if (ready && rows.isEmpty)
                        const Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Center(child: Text('No reminders yet.'))),
                      for (final row in rows)
                        Builder(builder: (ctx) {
                          final at = DateTime.fromMillisecondsSinceEpoch(
                              row['at'] as int);
                          final repeat = row['daily'] == true;
                          return Card(
                              margin: const EdgeInsets.only(top: 12),
                              child: ListTile(
                                  title: Text(row['title'] as String),
                                  subtitle: Text(
                                      '${repeat ? "Daily · " : row["sent"] == true ? "Delivered · " : ""}${MaterialLocalizations.of(ctx).formatMediumDate(at)} · ${TimeOfDay.fromDateTime(at).format(ctx)}'),
                                  onTap: saving
                                      ? null
                                      : () => edit(row['title'], row: row),
                                  trailing: PopupMenuButton<String>(
                                      onSelected: (s) => act(s, row['id']),
                                      itemBuilder: (_) => [
                                            if (!repeat)
                                              const PopupMenuItem(
                                                  value: 'done',
                                                  child: Text('Mark done')),
                                            const PopupMenuItem(
                                                value: 'snooze',
                                                child: Text('Snooze 10 min')),
                                            const PopupMenuItem(
                                                value: 'delete',
                                                child: Text('Cancel reminder'))
                                          ])));
                        })
                    ]))));
  }
}
