import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:citecoach/features/thinkly/automation.dart';
import 'package:citecoach/features/thinkly/agent_page.dart';
void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 final alex=<String,dynamic>{'id':11,'key':'quote','owner':'Alex','title':'Alex · send the quote by Friday','agentId':1};
 test('only unambiguous affirmative evidence is suggested',(){
   expect(completionMatches('Alex sent the quote.',[alex]).single['task'],11);
   expect(completionMatches('Alex has sent the quote.',[alex]).length,1);
   for(final s in ['Alex has not sent the quote.','Sam sent the quote.','Alex sent the quote?','Alex will send the quote.','Alex sent the invoice.','Alex sent the quote but it failed.']){
     expect(completionMatches(s,[alex]),isEmpty,reason:s);
   }
   expect(completionMatches('Alex sent the quote.',[alex,{...alex,'id':12}]),isEmpty);
 });
 late Entry a;
 late List<Entry> items;
 late List<Entry> agents;
 setUp(()async{
   SharedPreferences.setMockInitialValues({'keep_agent':1,'askedTasks':true});
   Plan.init(await SharedPreferences.getInstance());
   a={'id':1,'name':'Assistant','mode':'Autonomous','space':'Work','enabled':true,'events':['Notes','Shares'],'memory':true};
   agents=[a];
   items=[];
   TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(bridge14,(call)async{
     switch(call.method){
      case 'configs':return agents.map((s)=>jsonEncode(s)).toList();
      case 'list':return {'items':items.map((s)=>jsonEncode(s)).toList()};
      case 'track':
        final lines=(call.arguments['lines'] as List);
        for(final l in lines){items.add({...Entry.from(l),'id':items.length+1});}
        return lines.length;
      case 'done':items.firstWhere((e)=>e['id']==call.arguments['id'])['done']=true;return true;
      case 'tier':return true;
      default:throw MissingPluginException();
     }
   });
 });
 test('automatic tracking, decision memory and confirmation',()async{
  expect(await dispatchNotes('Decision: use blue. Alex will send the quote by Friday.','Notes'),1);
  expect(agentContext(1,items,true),contains('use blue'));
  expect(agentContext(1,items,false),isNot(contains('use blue')));
  expect(await dispatchNotes('Alex sent the quote.','Shares'),-2);
  expect(items.first['done'],isNull);
  await reviewDecision(reviews().first,true);
  expect(items.first['done'],true);
  expect(reviews(),isEmpty);
 });
 test('proactive requires approval and respects enabled triggers',()async{
  a['mode']='Proactive';
  a['filter']='quote, proposal';
  expect(await dispatchNotes('Alex will send a quote.','Documents'),0);
  expect(await dispatchNotes('Sam will test a new screen.','Meetings'),0);
  expect(await dispatchNotes('Alex will send a quote.','Notes'),-2);
  expect(items,isEmpty);
  await reviewDecision(reviews().single,true);
  expect(items.single['agentId'],1);
 });
 test('manual assistant, memory off and paused automation',()async{
  a['mode']='Assistant';a['memory']=false;
  expect(await dispatchNotes('Alex will submit the draft.','Meetings'),0);
  expect(await dispatchNotes('Decision: retain. Alex will submit the draft.','Manual',selected:1,manual:true),1);
  expect(memory(1),isEmpty);
  a['enabled']=false;
  expect(await dispatchNotes('Alex will file the report.','Manual',selected:1,manual:true),0);
 });
 test('partner receives a shared task once and only inside same space',()async{
  await Plan.grant(true);
  a['partner']=2;
  agents.add({...a,'id':2,'events':['Documents']});
  await dispatchNotes('Sam will review the report.','Notes');
  expect(items.single['partner'],2);
  agents.last['space']='Education';
  await dispatchNotes('Alex will finish the assignment.','Notes');
  expect(items.last['partner'],0);
 });
}
