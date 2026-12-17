import 'package:citecoach/features/thinkly/task_answers.dart';
import 'package:citecoach/features/thinkly/agent_page.dart';
import 'package:citecoach/features/setup/data/model_downloader.dart';
import 'package:flutter_test/flutter_test.dart';

void main(){
 final now=DateTime(2026,12,31,19);
 Map<String,dynamic> task(String title,int hours,{bool done=false})=>{'title':title,'done':done,'due':now.add(Duration(hours:hours)).millisecondsSinceEpoch};
 final rows=[task('Send proposal',-1),task('Call Alex',7),task('Review report',1,done:true),{'title':'No deadline','due':0,'done':false}];
 String answer(String q)=>TaskLookup.parse(q)!.answer(rows,now);
 test('task lookups without AI and fresh on change',(){
  expect(answer('What are my pending tasks?'),contains('No deadline'));
  expect(answer('How many tasks do I have?'),'Open tasks · 3');
  expect(answer('What is overdue?'),contains('Send proposal'));
  expect(answer('What is overdue?'),isNot(contains('Call Alex')));
  expect(answer('What is due tomorrow?'),contains('Call Alex'));
  expect(answer('Completed tasks'),contains('Review report'));
  expect(answer('What is due today?'),isNot(contains('Review report')));
  expect(answer('What is my next task?'),contains('Send proposal'));
  expect(TaskLookup.parse('What is overdue?')!.answer([],now),'Overdue · 0');
 });
 test('avoid false positives for generation and documents',(){
  for(final q in ['Explain my tasks','List tasks for Alex','Summarise the report','What tasks did Sam finish?','Find tasks in the PDF']){expect(TaskLookup.parse(q),isNull);}
 });
 test('compact selection at RAM boundary',(){
  expect(ModelDownloader.choose(0),ModelVariant.qwen317b);
  for(final gb in [3,4,6,8]){
   expect(ModelDownloader.choose(gb*1024*1024*1024),gb<=6?ModelVariant.compact:ModelVariant.qwen317b);
  }
 });
 test('rank matching records before trimming and limit prompt',(){
  final tasks=[for(int i=0;i<40;i++)task('Generic task $i',4),task('Sam will send the invoice',6)];
  final context=agentContext(1,tasks,false,query:'Where is the invoice?');
  expect(context,startsWith('Open · Sam'));
  expect(context.length,lessThanOrEqualTo(900));
 });
}
