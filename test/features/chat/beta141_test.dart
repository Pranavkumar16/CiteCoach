import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/chat/data/quick_answer.dart';
import 'package:citecoach/features/thinkly/insights.dart';
void main(){
 test('label matches cite the original page and avoid unrelated labels',(){
 final answer=QuickAnswer.find('What is the due date?',{2:'Invoice date: 3 May\nDue date: 6 May'});
 expect(answer?.text,contains('Due date: 6 May [Page 2]'));
 expect(QuickAnswer.find('What is the due date?',{2:'Prior due date: 12 May'}),isNull);
 });
 test('minutes separate actions, decisions and questions',(){
 final report=minutesFor('We agreed to ship Friday. Alex will send the quote tomorrow. Can Sam review?',DateTime(2026,12,17));
 expect(report,contains('Alex · send the quote'));
 expect(report,contains('We agreed to ship Friday'));
 expect(report,contains('Can Sam review?'));
 expect(templates.length,4);
 });
 test('weekly activity counts completion without double counting active items',(){
 final d=DateTime(2026,12,17,12);
 expect(weekText([{'createdAt':d.millisecondsSinceEpoch,'due':0,'completedAt':d.millisecondsSinceEpoch,'done':true},{'due':1}],d),'1 added · 1 completed\n1 still open · 1 overdue');
 });
}
