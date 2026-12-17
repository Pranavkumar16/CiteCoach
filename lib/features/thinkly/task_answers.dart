import 'package:intl/intl.dart';

/// Narrow allow-list. Questions about a particular person, document or topic
/// must not be replaced by an unrelated list of all the user's tasks.
class TaskLookup {
  final String scope;
  final bool count;
  const TaskLookup(this.scope,this.count);

  static TaskLookup? parse(String raw) {
    final q=raw.trim().toLowerCase().replaceAll(RegExp(r'[?.!]+$'),'')
        .replaceAll(RegExp(r'\s+'),' ').replaceFirst(RegExp(r'^please '),'');
    if(q.length>110)return null;
    const short={
      "what's pending":"open","what is pending":"open","what do i need to do":"open",
      "what's left":"open","what's on my plate":"open","what's overdue":"overdue",
      "what is overdue":"overdue","what have i completed":"completed",
      "what did i finish":"completed","what's next":"next","what is my next task":"next",
      "what should i do next":"next","what tasks are pending":"open","what tasks are overdue":"overdue",
      "what tasks are completed":"completed","my to-do list":"open","my todo list":"open",
    };
    if(short.containsKey(q))return TaskLookup(short[q]!,false);
    final day=RegExp(r"^(?:what is|what's|what tasks are|what do i have|what do i need to do) (?:due |on my list |for )?(today|tomorrow)$").firstMatch(q);
    if(day!=null)return TaskLookup(day[1]!,false);
    final m=RegExp(r"^(?:(show me|show|list|give me|what are|what's|how many|do i have) )?(?:all )?(?:my |the |any )?(?:(pending|unfinished|open|overdue|completed|done|next|upcoming|today's|tomorrow's) )?(?:tasks?|to-dos|todos|action items|commitments)(?: do i have| are there| are pending| are open)?(?: (?:due |for )?(today|tomorrow))?$").firstMatch(q);
    if(m==null || (m[2]!=null&&m[3]!=null))return null;
    final scope=m[3]??m[2]??'open';
    return TaskLookup(switch(scope){
      'done'=>'completed',"today's"=>'today',"tomorrow's"=>'tomorrow',
      'unfinished'||'pending'=>'open',_=>scope
    },m[1]=='how many');
  }

  String answer(List<Map<String,dynamic>> rows,DateTime now) {
    final day=DateTime(now.year,now.month,now.day+(scope=='tomorrow'?1:0));
    int due(Map<String,dynamic> t)=>(t['due'] as int?)??0;
    int order(Map<String,dynamic> t)=>due(t)==0?9007199254740991:due(t);
    final list=rows.where((t){
      if(scope=='completed')return t['done']==true;
      if(t['done']==true)return false;
      final at=due(t);
      if(scope=='overdue')return at>0&&at<now.millisecondsSinceEpoch;
      if(scope=='upcoming')return at>=now.millisecondsSinceEpoch;
      if(scope=='today'||scope=='tomorrow'){
        final date=DateTime.fromMillisecondsSinceEpoch(at);
        return at>0&&date.year==day.year&&date.month==day.month&&date.day==day.day;
      }
      return true;
    }).toList()..sort((a,b)=>order(a).compareTo(order(b)));
    final label=const {'today':'Due today','tomorrow':'Due tomorrow','completed':'Completed','overdue':'Overdue','upcoming':'Upcoming','next':'Next task'}[scope]??'Open tasks';
    if(list.isEmpty)return '$label · 0';
    final n=scope=='next'?1:list.length;
    if(count)return '$label · $n';
    final fmt=DateFormat('EEE d MMM · h:mm a');
    final out=['$label · $n'];
    for(final row in list.take(n>12?12:n)){
      final at=due(row);
      final stamp=at==0||scope=='completed'?'':' — ${fmt.format(DateTime.fromMillisecondsSinceEpoch(at))}';
      out.add('• ${row["title"]}$stamp');
    }
    if(n>12)out.add('${n-12} more in Today');
    return out.join('\n');
  }
}
