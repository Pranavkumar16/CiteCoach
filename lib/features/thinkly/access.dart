import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../processing/data/document_text_extractor.dart';
import 'scan.dart';
import 'plan.dart';
import 'today.dart';

const device=MethodChannel('thinkly/device');
final rootNav=GlobalKey<NavigatorState>();
class ShareListener extends StatefulWidget {
 final Widget child;
 final GoRouter router;
 const ShareListener({super.key,required this.child,required this.router});
 @override State<ShareListener> createState()=>_ShareListener();
}
class _ShareListener extends State<ShareListener>{
 bool busy=false,again=false;
 @override void initState(){
 super.initState();
 device.setMethodCallHandler((call)async{if(call.method=='ready')check();});
 widget.router.routerDelegate.addListener(check);
 check();
 }
 void check(){
 WidgetsBinding.instance.addPostFrameCallback((_)=>consume());
 WidgetsBinding.instance.scheduleFrame();
 }
 Future<void> consume()async{
 if(!mounted)return;
 final nav=rootNav.currentState;
 final path=widget.router.routerDelegate.currentConfiguration.uri.path;
 if(nav==null||path=='/'||path.startsWith('/setup'))return;
 if(busy){again=true;return;}
 busy=true;
 String? file;
 try{
 final share=await device.invokeMapMethod<String,String>('share');
 if(share==null||!nav.mounted)return;
 file=share['path'];
 await nav.push(MaterialPageRoute(builder:(_)=>ShareReview(share)));
 }on MissingPluginException{return;}catch(_){
 if(nav.mounted)ScaffoldMessenger.maybeOf(nav.context)?.showSnackBar(const SnackBar(content:Text('Share one screenshot or PDF up to 25 MB, or plain text.')));
 }finally{
 if(file!=null){try{await File(file).delete();}catch(_){}}
 busy=false;if(again){again=false;check();}
 }
 }
 @override void dispose(){widget.router.routerDelegate.removeListener(check);device.setMethodCallHandler(null);super.dispose();}
 @override Widget build(BuildContext c)=>widget.child;
}

class ShareReview extends ConsumerStatefulWidget {
 final Map<String,String> data;
 const ShareReview(this.data,{super.key});
 @override ConsumerState<ShareReview> createState()=>_ShareReview();
}
class _ShareReview extends ConsumerState<ShareReview>{
 final notes=TextEditingController();
 bool busy=false;
 String status='';
 @override void initState(){super.initState();notes.text=widget.data['text']??'';if(widget.data['path']!=null)WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)readFile();});}
 @override void dispose(){notes.dispose();super.dispose();}
 Future<void> readFile()async{
 if(busy)return;
 setState(()=>busy=true);
 try{
 if(!await Plan.allow(context,'documents',5)||!mounted)return;
 final doc=await ref.read(documentTextExtractorProvider).extractText(widget.data['path']!);
 if(!mounted)return;
 final text=doc.pages.values.join('\n').trim();
 if(text.isEmpty)throw StateError('empty');
 notes.text=text;
 status='Text extracted on this phone. Check dates and names.';
 await Plan.count('documents');
 }catch(_){status='No readable text found. Share a clearer screenshot or paste your notes.';}
 finally{if(mounted)setState(()=>busy=false);}
 }
 @override Widget build(BuildContext c)=>Scaffold(appBar:AppBar(title:const Text('Shared with Thinkly')),body:ListView(padding:const EdgeInsets.all(20),children:[
 const Text('Review the text before adding tasks or saving a copy.'),
 if(busy)const LinearProgressIndicator(),
 if(status.isNotEmpty)Text(status),
 const SizedBox(height:14),
 TextField(controller:notes,enabled:!busy,minLines:6,maxLines:12,onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Shared text',border:OutlineInputBorder())),
 if(!busy&&notes.text.trim().isEmpty&&widget.data['path']!=null)TextButton(onPressed:readFile,child:const Text('Read attachment again')),
 FilledButton.icon(icon:const Icon(Icons.task_alt),label:const Text('Track action items'),onPressed:busy||notes.text.trim().isEmpty?null:()async{
 setState(()=>busy=true);
 try{
 final n=await captureTasks(notes.text,source:'Shares');
 if(!mounted)return;
 if(n==-2){status='Review suggestions in Today.';await today(context);}
 else if(n<0){await Plan.show(context,'Your five slots are full. Complete a task or unlock more with Pro.');}
 else if(n==0){status='No new tasks found. Check for a clear action or a duplicate.';}
 else{status='Added $n to Today.';await today(context);}
 }catch(_){status='Could not add tasks. Check Today.';}finally{if(mounted)setState(()=>busy=false);}
 }),
 OutlinedButton(onPressed:busy||notes.text.trim().isEmpty?null:()=>Navigator.push(c,MaterialPageRoute(builder:(_)=>ReviewScreen(text:notes.text,action:2,alreadyCounted:widget.data['path']!=null))),child:const Text('Review for library')),
 TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Close'))
 ]));
}

class DevicePanel extends StatefulWidget{
 const DevicePanel({super.key});
 @override State<DevicePanel> createState()=>_DevicePanel();
}
class _DevicePanel extends State<DevicePanel> with WidgetsBindingObserver{
 Map<String,dynamic> data={};
 String message='';
 @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);refresh();}
 @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
 @override void didChangeAppLifecycleState(AppLifecycleState state){if(state==AppLifecycleState.resumed)refresh();}
 Future<void> refresh()async{try{final d=await device.invokeMapMethod<String,dynamic>('status');if(mounted)setState(()=>data=d??{});}catch(_){if(mounted)setState(()=>message='Device settings unavailable.');}}
 Future<void> act(String op)async{
 try{
 if(op=='toggle'){
 final ok=await device.invokeMethod<bool>('toggle');
 message=ok==true?'App lock updated.':'Authentication cancelled or unavailable. Check your screen lock.';
 }else if(op=='ping'){
 final allowed=await bridge14.invokeMethod<bool>('permission')==true;
 final sent=allowed&&await bridge14.invokeMethod<bool>('ping')==true;
 message=sent?'Test posted. Check your notification shade.':'Allow reminders in Android settings.';
 }else{await bridge14.invokeMethod('settings');}
 }catch(_){message='Check your phone settings and try again.';}
 await refresh();
 }
 @override Widget build(BuildContext c){
 final last=data['last'] as int? ?? 0;
 return Card(child:Column(children:[
 SwitchListTile(title:const Text('App lock'),subtitle:const Text('Use biometrics or screen lock. Hide details in new alerts.'),value:data['lock']==true,onChanged:data.isEmpty?null:(_)=>act('toggle')),
 const Divider(),
 if(data.isNotEmpty)for(final pair in [('notifications','Notifications allowed',true),('channel','Reminders channel enabled',true),('battery','Battery saver off',false),('restricted','Background activity allowed',false),('quiet','Do Not Disturb off',false)])
 ListTile(dense:true,leading:Icon(data[pair.$1]==pair.$3?Icons.check_circle_outline:Icons.info_outline),title:Text(pair.$2),trailing:Text(data[pair.$1]==pair.$3?'Yes':'Check')),
 if(last>0)Text('Last posted ${DateFormat("d MMM, h:mm a").format(DateTime.fromMillisecondsSinceEpoch(last))}'),
 if(message.isNotEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(message)),
 Wrap(children:[TextButton(onPressed:()=>act('ping'),child:const Text('Test now')),TextButton(onPressed:()=>act('settings'),child:const Text('Android settings'))])
 ]));
 }
}
Future<void> deviceSettings(BuildContext c)async{await Navigator.push(c,MaterialPageRoute(builder:(_)=>Scaffold(appBar:AppBar(title:const Text('Privacy and alerts')),body:ListView(padding:const EdgeInsets.all(14),children:const [DevicePanel(),Text('Test now checks notification permission. Use the timed test in Reminders to check background delivery. Android may delay alerts.')]))));}
