import '../lib/features/chat/data/quick_answer.dart';
import '../lib/features/thinkly/help_tools.dart';
import '../lib/features/thinkly/token_buffer.dart';

void main() {
  void check(bool value, String name) {
    if (!value) throw StateError(name);
    print('PASS $name');
  }

  final pages = {3: 'Due date: 12 May\nAmount due: 50\nPolicy number: ABC123'};
  check(
      QuickAnswer.find('When is payment due?', pages)?.evidence[3] ==
          'Due date: 12 May',
      'Due date with page');
  check(
      QuickAnswer.find('How much do I owe?', pages)
              ?.text
              .contains('50 [Page 3]') ==
          true,
      'Balance with citation');
  check(
      QuickAnswer.find('Policy number?', pages)?.text.contains('ABC123') ==
          true,
      'Exact field');
  check(QuickAnswer.find('When does this expire?', pages) == null,
      'Missing evidence');
  final rows = [
    'Open · Taxi receipt',
    'Open · Tax return',
    'Done · Tax payment'
  ];
  check(rankContext(rows, 'tax').first == rows[1], 'Whole word priority');
  check(rankContext(rows, 'completed tax tasks').first == rows.last,
      'Completed priority');
  check(
      savedActions.length == 4 &&
          savedActions.values.every((s) => s.length <= 350),
      'Action lengths');
  var text = '';
  final buffer = TokenBuffer((s) => text += s);
  buffer.add('first');
  buffer.add(' second');
  check(text + buffer.pending == 'first second', 'Interrupted text');
  buffer.reset();
  check(buffer.pending.isEmpty, 'No carryover');
}
