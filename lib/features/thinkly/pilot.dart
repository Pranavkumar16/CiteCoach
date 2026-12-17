import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'automation.dart';
import 'actions.dart';
import 'plan.dart';
import 'today.dart';

const signals=MethodChannel('thinkly/signals');
Future<Entry> signalsState([String op='state', Entry? args]) async =>
 await signals.invokeMapMethod<String,dynamic>(op,args)??{};
List<Entry> inbox(Entry state)=>(state['items'] as List? ?? []).map((s)=>jsonDecode(s) as Entry).toList();

class Pilot extends StatefulWidget{
 const Pilot({super.key});
 @override State<Pilot> createState()=>_Pilot();
}
class _Pilot extends State<Pilot> with WidgetsBindingObserver{
 Entry state={};
 List<Entry> tasks=[];
 bool busy=false;
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);refresh();}
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
 @override void didChangeAppLifecycleState(AppLifecycleState s){if(s==AppLifecycleState.resumed&&!busy)refresh();}
 void info(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
 Future<void> refresh([String op='state',Entry? args])async{
 if(busy)return;
 setState(()=>busy=true);
 try{
 final data=await signalsState(op,args);
 final current=await tracked();
 if(mounted)setState((){state=data;tasks=current.where((e)=>e['done']!=true).toList();});
 }catch(_){info('Could not load suggestions. Check Android permissions.');}
 finally{if(mounted)setState(()=>busy=false);}
 }
 Future<void> accept(Entry item,List<Entry> lines,List<Entry> matches)async{
 if(busy)return;
 setState(()=>busy=true);
 try{
 if(matches.length==1){
 await bridge14.invokeMethod('done',{'id':matches.single['task']});
 }else if(lines.isNotEmpty){
 final count=await submitLines(lines);
 if(count<0){info('Task limit reached. Check Today.');return;}
 info(count==0?'Already tracked':'Added to Today');
 }else{
 await today(context);return;
 }
 state=await signalsState('remove',{'id':item['id']});
 }catch(_){info('Check Today before trying again.');}
 finally{if(mounted){setState(()=>busy=false);await refresh();}}
 }
 Widget suggestion(Entry item){
 final raw=item['text'] as String;
 final date=DateTime.fromMillisecondsSinceEpoch(item['at'] as int);
 final text=raw.replaceFirst(RegExp(r'^(please |can you |could you )',caseSensitive:false),'').replaceFirst(RegExp(r'\?$'),'');
 final lines=commitments(text,date).map((l)=>Entry.from(l)).toList();
 final matches=completionMatches(raw,tasks);
 return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text('${item["app"]} · ${DateFormat("EEE h:mm a").format(date)}',style:Theme.of(context).textTheme.labelMedium),
 const SizedBox(height:8),Text(raw),
 if(matches.length==1)Text('Mark complete? ${matches.first["title"]}',style:const TextStyle(fontWeight:FontWeight.bold))
 else for(final l in lines)Text('${l["title"]} · ${l["due"]==0?"No date":DateFormat("MMM d, h:mm a").format(DateTime.fromMillisecondsSinceEpoch(l["due"]))}',style:Theme.of(context).textTheme.bodySmall),
 Wrap(spacing:8,children:[
 if(matches.length==1||lines.isNotEmpty)FilledButton(onPressed:busy?null:()=>accept(item,lines,matches),child:Text(matches.length==1?'Confirm done':'Track in Today'))
 else TextButton(onPressed:busy?null:()async{await today(context);await refresh();},child:const Text('Open Today')),
 TextButton(onPressed:busy?null:()=>refresh('remove',{'id':item['id']}),child:const Text('Dismiss'))])
 ])));
 }
 @override Widget build(BuildContext context){
 final apps=List<String>.from(state['apps']??[]);
 final allowed=state['allowed']==true;
 final rows=inbox(state);
 return Scaffold(appBar:AppBar(title:const Text('Autopilot'),actions:[IconButton(tooltip:'Refresh',onPressed:busy?null:()=>refresh(),icon:const Icon(Icons.refresh))]),
 body:SafeArea(child:ListView(padding:const EdgeInsets.all(20),children:[
 if(busy)const LinearProgressIndicator(),
 if(rows.isNotEmpty)...[Row(children:[Expanded(child:Text('For review',style:Theme.of(context).textTheme.titleLarge)),TextButton(onPressed:busy?null:()=>refresh('clear'),child:const Text('Clear all'))]),...rows.map(suggestion),const SizedBox(height:20)],
 Text(allowed&&apps.isNotEmpty?'Watching selected alerts':'Suggestions off',style:Theme.of(context).textTheme.headlineSmall),
 const SizedBox(height:8),
 const Text('Android grants broad notification access. Thinkly filters by app first. You approve every task change.'),
 const SizedBox(height:12),
 for(final app in ['WhatsApp','Teams','Google Calendar'])
 SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(app),value:apps.contains(app),onChanged:busy?null:(v){
 if(v){apps.add(app);}else{apps.remove(app);}
 refresh('select',{'apps':apps});
 }),
 const Text('Up to 12 matching snippets stay on this phone. Items older than 24 hours clear on the next check. Turning an app off clears its suggestions.'),
 const SizedBox(height:16),
 FilledButton(onPressed:busy||(!allowed&&apps.isEmpty)?null:()async{if(!allowed)await bridge14.invokeMethod('permission');if(mounted)await refresh('open');},child:Text(allowed?'Manage Android access':'Allow notification access')),
 if(apps.isNotEmpty)TextButton(onPressed:busy?null:()=>refresh('select',{'apps':<String>[]}),child:const Text('Turn off and clear suggestions')),
 const ExpansionTile(title:Text('How it works'),children:[Text('English task keywords in notification previews trigger a quiet alert at most every 30 minutes. Hidden messages and full calendars are unavailable. Sensitive details may appear in suggestions. Revoke notification access in Android to disconnect completely.')])
 ])));
 }
}
