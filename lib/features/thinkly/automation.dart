import 'dart:convert';
import 'package:flutter/material.dart';
import 'actions.dart';
import 'plan.dart';
import 'insights.dart';

String modeLabel(String mode) => switch(mode) {
  'Assistant' => 'Only when I ask',
  'Proactive' => 'Suggest tasks',
  'Autonomous' => 'Track tasks automatically',
  _ => mode,
};

typedef Entry = Map<String,dynamic>;
const eventTypes=['Meetings','Notes','Documents','Shares'];
Future<List<Entry>> configs()async{
 final raw=await bridge14.invokeListMethod<String>('configs')??[];
 return raw.map((s)=>jsonDecode(s) as Entry).toList();
}
bool permitted(Entry a)=>Plan.pro||Plan.prefs.getInt('keep_agent')==a['id'];
bool running(Entry a)=>permitted(a)&&a['enabled']==true;
Future<List<Entry>> tracked()async{
 final data=await bridge14.invokeMapMethod<String,dynamic>('list');
 return (data?['items'] as List? ?? []).map((s)=>jsonDecode(s as String) as Entry).where((t)=>t.containsKey('key')).toList();
}
List<Entry> dataFor(String key)=>(Plan.prefs.getStringList(key)??[]).map((s)=>jsonDecode(s) as Entry).toList();
Future<void> putData(String key,Iterable<Entry> entries)async{
 await Plan.prefs.setStringList(key,entries.take(100).map((e)=>jsonEncode(e)).toList());
}
List<Entry> memory(int id)=>dataFor('facts$id');
Future<void> remember(int id,String text,String source)async{
 final facts=memory(id);
 if(text.trim().isEmpty||facts.any((x)=>x['text']==text))return;
 await putData('facts$id',[{'text':text,'source':source,'at':DateTime.now().millisecondsSinceEpoch},...facts]);
}
bool accepts(Entry a,String source,String text){
 if(a['enabled']!=true||a['mode']=='Assistant'||!(a['events'] as List).contains(source))return false;
 final terms=(a['filter'] as String? ?? '').split(',').map((s)=>s.toLowerCase().trim()).where((s)=>s.isNotEmpty);
 return terms.isEmpty||terms.any((w)=>text.toLowerCase().contains(w));
}
List<Entry> completionMatches(String input,List<Entry> open){
 final changes=<int,Entry>{};
 for(final sentence in input.split(RegExp(r'[.;!\n]+'))){
 final s=sentence.trim().toLowerCase();
 if(s.length>300||s.contains('?')||RegExp(r"\b(not|yet|never|almost|pending|if|will|when|might|cannot|hasn't|didn't|isn't|partially|unless|failed|incomplete|could|would|should|may|but)\b").hasMatch(s))continue;
 final m=RegExp(r'^([a-z]+)(?: has| have)? (completed|finished|sent|submitted|delivered|approved|closed|paid|reviewed|filed|uploaded) (.+)$').firstMatch(s);
 if(m==null)continue;
 const verbs={'completed':'complete','finished':'finish','sent':'send','submitted':'submit','delivered':'deliver','approved':'approve','closed':'close','paid':'pay','reviewed':'review','filed':'file','uploaded':'upload'};
 String clean(String a)=>a.replaceFirst(RegExp(r'\s+(?:by|before|at|on|in|tomorrow|today|successfully|yesterday|next)\b.*$'),'').replaceFirst(RegExp(r'^(?:the|my|a|an) '),'').trim();
 final found=open.where((t){
 if(t['done']==true||t['owner'].toString().toLowerCase()!=m[1])return false;
 final task=t['title'].toString().toLowerCase().split(' · ').last;
 final verb=task.split(' ').first;
 if(verb!=verbs[m[2]]&&!(const ['complete','finish'].contains(verb)&&const ['completed','finished'].contains(m[2])))return false;
 final obj=clean(task.substring(verb.length).trim());
 return obj.isNotEmpty&&obj==clean(m[3]!);
 }).toList();
 if(found.length==1){
 final t=found.single;
 changes[t['id'] as int]={'task':t['id'],'title':t['title'],'proof':sentence.trim(),'key':'done-${t["id"]}'};
 }
 }
 return changes.values.toList();
}
Future<int> submitLines(List<Entry> lines)async{
 if(lines.isEmpty)return 0;
 final n=await bridge14.invokeMethod<int>('track',{'lines':lines,'pro':Plan.pro})??0;
 if(n!=0&&!Plan.prefs.containsKey('askedTasks')){
 await Plan.prefs.setBool('askedTasks',true);
 await bridge14.invokeMethod('permission');
 }
 return n;
}
List<Entry> reviews()=>dataFor('review15');
Future<void> clearAgent(int id)async{
 await bridge14.invokeMethod('removeAgent',{'id':id});
 await Plan.prefs.remove('facts$id');
 await putData('review15',reviews().where((r)=>r['by']!=id&&r['partner']!=id));
}
Future<void> reviewDecision(Entry item,bool yes)async{
 if(yes){
 if(item['task']!=null){await bridge14.invokeMethod('done',{'id':item['task']});}
 else{
 final line=Entry.from(item)..remove('by')..remove('name')..remove('proof');
 if(await submitLines([line])<0)throw StateError('No free slot');
 }
 }
 await putData('review15',reviews().where((e)=>e['key']!=item['key']));
 await logAgent(item['name'] as String,yes?'Confirmed a suggested change':'Dismissed a suggestion');
}
Future<void> _tail=Future.value();
Future<int> dispatchNotes(String input,String source,{int? selected,bool manual=false}){
 final next=_tail.then((_)=>_process(input,source,selected,manual));
 _tail=next.then<void>((_){}).catchError((Object e){});
 return next;
}
Future<int> _process(String input,String source,int? selected,bool manual)async{
 final all=await configs();
 final enabled=all.where(running).toList();
 final listeners=enabled.where((a)=>manual?a['id']==selected:accepts(a,source,input)&&(selected==null||a['id']==selected)).toList();
 final open=await tracked();
 final fresh=commitments(input,DateTime.now()).map((e)=>Entry.from(e)).toList();
 final queued=reviews();
 final send=<String,Entry>{};
 final proposals=<Entry>[];
 if(listeners.isEmpty){
 if(manual)return 0;
 if(source!='Notes'&&source!='Shares'&&all.isNotEmpty)return 0;
 if(source=='Documents'||source=='Meetings')return 0;
 for(final l in fresh){send[l['key'] as String]=l;}
 proposals.addAll(completionMatches(input,open.where((t)=>t['agentId']==null).toList()).map((c)=>{...c,'by':0,'name':'Thinkly'}));
 }
 for(final a in listeners){
 final id=a['id'] as int;
 final name=a['name'] as String;
 final partner=enabled.any((b)=>b['id']==a['partner']&&b['space']==a['space']&&b['mode']!='Assistant')?a['partner']:0;
 final mine=open.where((t)=>t['agentId']==id||t['partner']==id).toList();
 final changes=completionMatches(input,mine);
 for(final change in changes){proposals.add({...change,'by':id,'name':name});}
 final seen=mine.map((t)=>t['key']).toSet();
 for(final base in fresh){
 if(seen.contains(base['key']))continue;
 final line=<String,dynamic>{...base,'agentId':id,'partner':partner};
 if(manual||a['mode']=='Autonomous'){send.putIfAbsent(line['key'] as String,()=>line);}
 else{proposals.add({...line,'name':name,'by':id});}
 }
 if(a['memory']==true){
 for(final raw in input.split(RegExp(r'[\n;]+|(?<=[.!?])\s+')).take(120)){
 final fact=raw.trim();
 if(fact.length<=280&&RegExp(r'^(decision\b|we agreed\b|we decided\b|remember\b)',caseSensitive:false).hasMatch(fact)){
 await remember(id,fact,source);
 }
 }
 }
 await logAgent(name,'$source · ${fresh.length} action candidates · ${changes.length} possible completions');
 }
 final n=await submitLines(send.values.toList());
 if(n<0){
 final keys=(await tracked()).map((e)=>e['key']).toSet();
 for(final l in send.values.where((e)=>!keys.contains(e['key']))){proposals.add({...l,'by':l['agentId']??0,'name':'Thinkly'});}
 }
 final dedup=queued.where((e)=>!send.containsKey(e['key'])).map((e)=>e['key']).toSet();
 final added=proposals.where((e)=>(n<0||!send.containsKey(e['key']))&&dedup.add(e['key'])).toList();
 await putData('review15',[...added,...queued.where((e)=>!send.containsKey(e['key']))]);
 if(n<0)return n;
 if(added.isNotEmpty)return -2;
 return n;
}

class ReviewQueue extends StatelessWidget{
 final List<Entry> entries;
 final Future<void> Function() reload;
 const ReviewQueue(this.entries,this.reload,{super.key});
 @override Widget build(BuildContext c)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
 if(entries.isNotEmpty)Text('Needs review · ${entries.length}',style:Theme.of(c).textTheme.titleMedium),
 for(final item in entries)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
 Text('${item["name"]} · ${item["task"]==null?"Suggested action":"Possible completion"}',style:Theme.of(c).textTheme.labelLarge),
 Text(item['title'] as String),
 if(item['proof']!=null)Text('“${item["proof"]}”'),
 Wrap(children:[for(final yes in [true,false])TextButton(onPressed:()async{
 try{await reviewDecision(item,yes);await reload();}catch(_){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('Check active task limits and retry.')));}
 },child:Text(!yes?'Dismiss':item['task']==null?'Track task':'Confirm done'))])
 ])))]);
}
Future<void> calendarDraft(BuildContext c,Entry row)async{
 final ok=await showDialog<bool>(context:c,builder:(d)=>AlertDialog(title:const Text('Open your calendar?'),content:const Text('This sends the task title and due time to your calendar app. Choose a local calendar to keep it offline. Review the draft before saving.'),actions:[TextButton(onPressed:()=>Navigator.pop(d),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(d,true),child:const Text('Open draft'))]));
 if(ok!=true)return;
 try{await bridge14.invokeMethod('calendar',{'title':row['title'],'at':row['due']});}
 catch(_){if(c.mounted)ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content:Text('No compatible calendar app found.')));}
}
