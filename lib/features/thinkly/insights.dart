import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'plan.dart';
import 'today.dart';
import 'spaces.dart';
import 'actions.dart';
import '../../core/database/database_provider.dart';
import '../library/providers/library_provider.dart';

const templates=<String,String>{
 'Meeting assistant':'Write concise minutes. Separate confirmed decisions, action owners, due dates and open questions. Flag missing details.',
 'Study coach':'Explain the main ideas simply. Give one worked example and three questions with answers based on the notes.',
 'Project analyst':'Summarise project progress, dependencies, risks and next actions. Quote supporting evidence for each issue.',
 'Personal planner':'Group my commitments by deadline. Suggest a practical ordering and identify anything with no date.',
};
String minutesFor(String input,DateTime now){
 final lines=input.split(RegExp(r'[\n;]+|(?<=[.!?])\s+')).map((s)=>s.trim()).where((s)=>s.isNotEmpty).toList();
 final decisions=lines.where((s)=>RegExp(r'\b(agreed|decided|approved|decision|confirmed)\b',caseSensitive:false).hasMatch(s));
 final questions=lines.where((s)=>s.endsWith('?'));
 final tasks=commitments(input,now);
 String bullets(Iterable<String> lines)=>lines.isEmpty?'None identified':lines.map((s)=>'• $s').join('\n');
 final result=['Meeting notes · ${DateFormat("d MMM yyyy").format(now)}','Decisions\n${bullets(decisions)}','Action items\n${bullets(tasks.map((e)=>e["title"] as String))}','Open questions\n${bullets(questions)}'];
 if(decisions.isEmpty&&tasks.isEmpty&&questions.isEmpty)result.add('Opening notes\n${lines.take(3).join(" ")}');
 return result.join('\n\n');
}
Future<void> logAgent(String name,String event)async{
 try{
 final entries=Plan.prefs.getStringList('agentEvents')??<String>[];
 await Plan.prefs.setStringList('agentEvents',[jsonEncode([DateTime.now().millisecondsSinceEpoch,name,event]),...entries.take(79)]);
 }catch(_){}
}
String weekText(List<Map<String,dynamic>> rows,DateTime now){
 final start=DateTime(now.year,now.month,now.day-6).millisecondsSinceEpoch;
 int recent(String key)=>rows.where((t)=>(t[key] as int? ?? 0)>=start).length;
 final open=rows.where((t)=>t['done']!=true).toList();
 final late=open.where((t)=>t['due']>0&&t['due']<now.millisecondsSinceEpoch).length;
 return '${recent("createdAt")} added · ${recent("completedAt")} completed\n${open.length} still open · $late overdue';
}
Future<void> history(BuildContext c)async{
 final entries=Plan.prefs.getStringList('agentEvents')??[];
 await Navigator.push(c,MaterialPageRoute(builder:(ctx)=>Scaffold(appBar:AppBar(title:const Text('Agent activity'),actions:[
 if(entries.isNotEmpty)IconButton(tooltip:'Clear activity',icon:const Icon(Icons.delete_sweep_outlined),onPressed:()async{
 final ok=await showDialog<bool>(context:ctx,builder:(d)=>AlertDialog(title:const Text('Clear activity history?'),content:const Text('Your tasks and documents will stay on this phone.'),actions:[TextButton(onPressed:()=>Navigator.pop(d,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('Clear'))]));
 if(ok==true){await Plan.prefs.remove('agentEvents');if(ctx.mounted)Navigator.pop(ctx);}
 })
 ]),body:ListView(padding:const EdgeInsets.all(16),children:[
 const Text('Recent activity on this phone. This log omits document text and conversation content.'),
 if(entries.isEmpty)const ListTile(title:Text('No activity yet. Try a meeting or ask an assistant about your files.')),
 for(final item in entries)Builder(builder:(_){
 final e=jsonDecode(item) as List;
 return ListTile(leading:const Icon(Icons.auto_awesome_outlined),title:Text(e[1] as String),subtitle:Text('${e[2]}\n${DateFormat("d MMM, h:mm a").format(DateTime.fromMillisecondsSinceEpoch(e[0] as int))}'));})
 ]))));
}
class Overview141 extends ConsumerStatefulWidget{
 const Overview141({super.key});
 @override ConsumerState<Overview141> createState()=>_Overview();
}
class _Overview extends ConsumerState<Overview141> with WidgetsBindingObserver{
 int pending=0,late=0,agents=0;
 bool loaded=false;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed)load();}
 Future<void> load()async{
 try{
 final db=await ref.read(databaseProvider.future);
 await SpaceStore(db).init();
 agents=(await db.query('space_tools',columns:['id'],where:"kind='agent'",limit:1)).length;
 final data=await bridge14.invokeMapMethod<String,dynamic>('list');
 final rows=(data?['items'] as List? ?? []).map((e)=>jsonDecode(e as String)).where((r)=>r['key']!=null&&r['done']!=true).toList();
 pending=rows.length;
 late=rows.where((r)=>r['due']>0&&r['due']<DateTime.now().millisecondsSinceEpoch).length;
 loaded=true;
 }catch(_){}
 if(mounted)setState((){});
 }
 Future<void> spaces()async{
 await Navigator.push(context,MaterialPageRoute(builder:(_)=>const Spaces()));
 if(mounted)await load();
 }
 @override Widget build(BuildContext c){
 final docs=ref.watch(documentsProvider);
 final pro=Plan.pro;
 final first=agents==0;
 final dismiss=first?'introAgent141':'proAgent141';
 final theme=Theme.of(c);
 final tone=theme.colorScheme.primary;
 return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 Container(padding:const EdgeInsets.fromLTRB(18,15,12,10),decoration:BoxDecoration(gradient:const LinearGradient(colors:[Color(0xff12354e),Color(0xff006c68)]),borderRadius:BorderRadius.circular(26)),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 InkWell(onTap:()async{await today(c);if(mounted)await load();},child:Row(children:[
 Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 const Text('Thinkly Today',style:TextStyle(color:Colors.white,fontSize:19,fontWeight:FontWeight.bold)),
 const SizedBox(height:6),
 Text(loaded?'$pending pending  ·  $late overdue':'View your action items',style:const TextStyle(color:Colors.white))])),
 const Icon(Icons.chevron_right,color:Colors.white)])),
 const Divider(color:Colors.white24),
 Row(children:[
 Expanded(child:InkWell(onTap:()=>c.go('/library'),child:Padding(padding:const EdgeInsets.symmetric(vertical:9),child:Text('Library  ·  ${docs.length}',style:const TextStyle(color:Colors.white))))),
 Expanded(child:InkWell(onTap:()async{await Plan.show(c);if(mounted)await load();},child:Padding(padding:const EdgeInsets.symmetric(vertical:9),child:Text(pro?'Pro active':'${Plan.used("documents")}/5 scans & files',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w600))))),
 ])])),
 const SizedBox(height:12),
 if(loaded&&!pro&&Plan.prefs.getBool(dismiss)!=true)...[
 Material(color:theme.colorScheme.surfaceContainerHigh,borderRadius:BorderRadius.circular(22),child:Padding(padding:const EdgeInsets.fromLTRB(14,6,2,10),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Padding(padding:const EdgeInsets.only(top:10,right:10),child:Icon(first?Icons.tips_and_updates_outlined:Icons.layers_outlined,color:tone)),
 Expanded(child:InkWell(onTap:first?spaces:()async{await Plan.show(c);if(mounted)await load();},child:Padding(padding:const EdgeInsets.only(top:8),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text(first?'Leave with a plan':'Keep work and study separate',style:theme.textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold)),
 Text.rich(TextSpan(children:[TextSpan(text:first?'Turn meeting notes into actions with owners and dates. ':'Add a study coach without rewriting your work agent’s instructions. '),TextSpan(text:first?'Choose a template':'Explore Pro',style:TextStyle(color:tone,fontWeight:FontWeight.bold))]))
 ])))),
 IconButton(tooltip:'Dismiss tip',onPressed:()async{await Plan.prefs.setBool(dismiss,true);if(mounted)setState((){});},icon:const Icon(Icons.close,size:19))
 ]))),
 const SizedBox(height:10)],
 Card(child:ListTile(leading:const Icon(Icons.workspaces_outline),title:const Text('AI assistants'),subtitle:const Text('Ask about files and run saved actions'),onTap:spaces,trailing:IconButton(tooltip:'Agent activity',onPressed:()=>history(c),icon:const Icon(Icons.history))))
 ]);
 }
}
