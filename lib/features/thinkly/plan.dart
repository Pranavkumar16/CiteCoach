import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/database_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bridge14 = MethodChannel('thinkly/reminders');

class Plan {
  static const preview = false;
  static late SharedPreferences prefs;
  static final status = ValueNotifier('');
  static bool get pro => prefs.getBool('playAccess') ?? false;
  static String period(String what) =>
      '$what-${DateTime.now().toIso8601String().substring(0, 7)}';
  static int used(String what) => prefs.getInt(period(what)) ?? 0;
  static Future<void> count(String what) async {
    if (!pro) await prefs.setInt(period(what), used(what) + 1);
  }

  static Future<bool> allow(BuildContext c, String what, int limit) async {
    if (pro || used(what) < limit) return true;
    await show(c, 'Your $limit free $what this month are used.');
    return false;
  }

  static Future<bool> chooseFree(BuildContext ctx) async {
    final db = await ProviderScope.containerOf(ctx, listen: false)
        .read(databaseProvider.future);
    final exists = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='space_tools'");
    if (exists.isEmpty) return true;
    final all = await db.query('space_tools', orderBy: 'id');
    final keep = <String, int>{};
    for (final kind in ['agent', 'flow']) {
      final options = all.where((t) => t['kind'] == kind).toList();
      if (options.isEmpty) continue;
      if (options.length == 1) {
        keep[kind] = options.first['id'] as int;
        continue;
      }
      if (!ctx.mounted) return false;
      final id = await showDialog<int>(
          context: ctx,
          builder: (d) =>
              SimpleDialog(title: Text('Keep one $kind active'), children: [
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                    child: Text(
                        'Your choice will be available in Work. The others stay saved and paused. Existing tasks keep their alerts.')),
                for (final opt in options)
                  SimpleDialogOption(
                      onPressed: () => Navigator.pop(d, opt['id']),
                      child: Text('${opt["name"]} · ${opt["space"]}')),
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(d),
                    child: const Text('Cancel'))
              ]));
      if (id == null) return false;
      keep[kind] = id;
    }
    for (final entry in keep.entries) {
      await prefs.setInt('keep_${entry.key}', entry.value);
    }
    return true;
  }

  static Future<void> grant(bool enabled) async {
    final stored = await prefs.setBool('playAccess', enabled);
    if (!stored) {
      await prefs.reload();
      throw StateError('Could not save Google Play access.');
    }
    try {
      await bridge14.invokeMethod(
          'tier', {'pro': enabled, 'keep': prefs.getInt('keep_agent') ?? 0});
    } catch (_) {}
    status.value =
        enabled ? 'Pro is active on this phone.' : 'Free plan active.';
  }

  static void init(SharedPreferences p) {
    prefs = p;
  }

  static const play = MethodChannel('thinkly/pro');

  static String? price;
  static bool waiting = false;
  static bool pending = false;

  static void connect() {
    play.setMethodCallHandler((call) async {
      if (call.method == 'ownership') {
        final owned = call.arguments as bool;
        if (owned != pro) {
          try {
            await grant(owned);
          } catch (_) {
            status.value = 'Could not save the purchase. Please restore again.';
            return false;
          }
        }
        if (owned && !pro) return false;
        pending = false;
        status.value =
            owned ? 'Pro is active on this phone.' : 'Free plan active.';
        return true;
      }
      if (call.method == 'price') price = call.arguments as String?;
      if (call.method == 'pending') pending = true;
      if (call.method == 'notice') status.value = call.arguments as String;
      if (call.method == 'price')
        status.value = pending
            ? 'Payment pending.'
            : price == null
                ? 'Pro is unavailable in Google Play.'
                : 'Google Play connected.';
      if (call.method == 'pending')
        status.value =
            'Payment pending. Pro unlocks after Google Play confirms payment.';
      return null;
    });
    request('refresh');
  }

  static Future<void> request(String action) async {
    if (waiting) return;
    if (action == 'buy' && (pending || pro || price == null)) return;
    waiting = true;
    status.value = 'Contacting Google Play…';
    try {
      await play
          .invokeMethod<void>(action, action == 'buy' ? price : null)
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      status.value =
          'Google Play is unavailable. Check your connection and retry.';
    } finally {
      waiting = false;
    }
  }

  static const comparison = [
    ('Offline chat', 'Included', 'Included'),
    ('Documents / month', '5', 'Unlimited'),
    ('Practice papers / month', '3', 'Unlimited'),
    ('Active tasks', '5', 'Unlimited'),
    ('Custom assistants', '1', 'Multiple'),
    ('Saved actions', '1', 'Multiple'),
    ('Spaces', 'Work', 'Work, Education, Personal'),
    ('Task alerts', 'At due time', 'Up to a day early'),
  ];
  static Future<void> show(BuildContext c, [String reason = '']) async {
    if (price == null) request('refresh');
    await showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
        child: ValueListenableBuilder<String>(
            valueListenable: status,
            builder: (_, message, child) {
              final theme = Theme.of(ctx);
              final colors = theme.colorScheme;
              final large = MediaQuery.textScalerOf(ctx).scale(14) > 18 ||
                  MediaQuery.sizeOf(ctx).width < 345;
              final displayed = price;
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: const LinearGradient(colors: [
                              Color(0xff103353),
                              Color(0xff007269)
                            ])),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  pro ? 'Thinkly Pro is active' : 'Thinkly Pro',
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Text(
                                  pro
                                      ? 'One-time purchase. No renewals.'
                                      : displayed == null
                                          ? 'One-time purchase'
                                          : '$displayed once · No subscription',
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 16)),
                              const SizedBox(height: 8),
                              const Text(
                                  'Organise work, study and personal files separately. Create more assistants and get earlier reminders.',
                                  style: TextStyle(color: Colors.white)),
                            ])),
                    const SizedBox(height: 12),
                    if (!pro)
                      FilledButton(
                          onPressed: pending
                              ? null
                              : () =>
                                  request(price == null ? 'refresh' : 'buy'),
                          child: Text(pending
                              ? 'Payment pending'
                              : price == null
                                  ? 'Buy Pro · Check price'
                                  : 'Buy Pro · $price')),
                    TextButton(
                        onPressed: () => request('restore'),
                        child: const Text('Restore purchase')),
                    if (!pro && price == null)
                      const Text(
                          'Connect to Google Play to check the one-time price. You will confirm the purchase in Google Play.'),
                    if (message.isNotEmpty)
                      Semantics(liveRegion: true, child: Text(message)),
                    if (reason.isNotEmpty)
                      Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Text(reason)),
                    if (!pro) ...[
                      const SizedBox(height: 16),
                      Text('Your free usage this month',
                          style: theme.textTheme.titleMedium),
                      for (final item in [
                        ('documents', 5, 'Documents'),
                        ('papers', 3, 'Practice papers')
                      ]) ...[
                        const SizedBox(height: 8),
                        Text('${item.$3}   ${used(item.$1)} of ${item.$2}'),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                            value: (used(item.$1) / item.$2).clamp(0.0, 1.0),
                            borderRadius: BorderRadius.circular(6)),
                      ]
                    ],
                    const SizedBox(height: 16),
                    if (!large)
                      Row(children: [
                        const Spacer(flex: 4),
                        Expanded(
                            flex: 2,
                            child: Text('Free',
                                style: theme.textTheme.titleSmall)),
                        Expanded(
                            flex: 3,
                            child: Text('Pro',
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(color: colors.primary)))
                      ]),
                    for (final row in comparison) ...[
                      const Divider(height: 18),
                      if (large)
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(row.$1, style: theme.textTheme.titleSmall),
                              Text('Free · ${row.$2}'),
                              Text('Pro · ${row.$3}',
                                  style: TextStyle(color: colors.primary))
                            ])
                      else
                        Row(children: [
                          Expanded(
                              flex: 4,
                              child: Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Text(row.$1))),
                          Expanded(flex: 2, child: Text(row.$2)),
                          Expanded(
                              flex: 3,
                              child: Text(row.$3,
                                  style: TextStyle(
                                      color: colors.primary,
                                      fontWeight: FontWeight.w600)))
                        ]),
                    ],
                    const SizedBox(height: 16),
                    const Text(
                        'Both plans run on your phone after model setup. Optional browser searches use the internet. Device storage and file limits still apply.'),
                    const SizedBox(height: 12),
                    OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Close')),
                  ]);
            }),
      )),
    );
  }
}
