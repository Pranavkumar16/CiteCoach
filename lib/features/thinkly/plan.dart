import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/database/database_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bridge14 = MethodChannel('thinkly/reminders');

class Plan {
  static const preview = true;
  static late SharedPreferences prefs;
  static final status = ValueNotifier('');
  static bool get pro =>
      prefs.getBool(preview ? 'previewAccess' : 'playAccess') ?? false;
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

  static Future<bool> chooseFree(BuildContext ctx)async{
    final db=await ProviderScope.containerOf(ctx,listen:false).read(databaseProvider.future);
    final exists=await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='space_tools'");
    if(exists.isEmpty)return true;
    final all=await db.query('space_tools',orderBy:'id');
    final keep=<String,int>{};
    for(final kind in ['agent','flow']){
      final options=all.where((t)=>t['kind']==kind).toList();
      if(options.isEmpty)continue;
      if(options.length==1){keep[kind]=options.first['id'] as int;continue;}
      if(!ctx.mounted)return false;
      final id=await showDialog<int>(context:ctx,builder:(d)=>SimpleDialog(title:Text('Keep one $kind active'),children:[
        const Padding(padding:EdgeInsets.symmetric(horizontal:22,vertical:10),child:Text('Your choice will be available in Work. The others stay saved and paused. Existing tasks keep their alerts.')),
        for(final opt in options)SimpleDialogOption(onPressed:()=>Navigator.pop(d,opt['id']),child:Text('${opt["name"]} · ${opt["space"]}')),
        SimpleDialogOption(onPressed:()=>Navigator.pop(d),child:const Text('Cancel'))
      ]));
      if(id==null)return false;
      keep[kind]=id;
    }
    for(final entry in keep.entries){await prefs.setInt('keep_${entry.key}',entry.value);}
    return true;
  }
  static Future<void> grant(bool enabled) async {
    await prefs.setBool(preview ? 'previewAccess' : 'playAccess', enabled);
    try {
      await bridge14.invokeMethod('tier', {'pro': enabled,'keep':prefs.getInt('keep_agent')??0});
    } catch (_) {}
    status.value = enabled
        ? 'Pro is active on this phone.'
        : 'Free plan active.';
  }

  static void init(SharedPreferences p) {
    prefs = p;
  }
  static Future<void> show(BuildContext c, [String reason = '']) async {
    await showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          child: ValueListenableBuilder<String>(
            valueListenable: status,
            builder: (_, message, child) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                      colors: [Color(0xff103353), Color(0xff007269)],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pro ? 'Thinkly Pro' : 'Unlock Thinkly Pro',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 25,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        preview
                            ? 'S\$29.99 lifetime · Test build'
                            : 'One payment · Lifetime access',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
                if (reason.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(reason),
                  ),
                const SizedBox(height: 16),
                if (!pro)
                  Text(
                    'Free this month   ·   ${used("documents")}/5 documents   ·   ${used("papers")}/3 papers',
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Free includes Work, one custom agent, one flow and five active tasks. Chat stays free.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Both plans follow up daily. Pro adds these benefits',
                ),
                const SizedBox(height: 14),
                for (final line in const [
                  'Keep separate agents for work, study and home',
                  'Track more than five tasks at once',
                  'Get a day of advance notice and a priority in your morning briefing',
                  'Unlock unlimited documents, papers and flows',
                ]) Padding(padding: const EdgeInsets.only(bottom:8),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[const Icon(Icons.check_circle_outline,size:19),const SizedBox(width:8),Expanded(child:Text(line))])),
                if (preview) ...[
                  const Text(
                    'Preview only. No charge or subscription. Switch back anytime.',
                  ),
                  FilledButton(
                    onPressed: () async {
                      if(pro){
                        try{if(!await chooseFree(ctx)||!ctx.mounted)return;}catch(_){status.value='Could not load saved agents. Please retry.';return;}
                      }
                      await grant(!pro);
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    child: Text(pro ? 'Return to Free' : 'Try Pro for free'),
                  ),
                ],
                Text(message),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Close'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
