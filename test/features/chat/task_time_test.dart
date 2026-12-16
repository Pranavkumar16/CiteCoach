import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/thinkly/task_time.dart';

void main() {
  final now = DateTime(2026, 12, 16, 15, 0);
  test('Meeting notes suggest separate actions with times', () {
    final tasks = TaskTime.suggestions(
        'Remind me tomorrow at 9 AM to submit my project report. Schedule a meeting with Ravi at 3 PM on Friday.');
    expect(tasks.length, 2);
    expect(TaskTime.parse(tasks.first, now).at, DateTime(2026, 12, 17, 9));
    expect(TaskTime.parse(tasks.last, now).at, DateTime(2026, 12, 18, 15));
  });
  test('Relative, spoken and repeating instructions', () {
    expect(TaskTime.parse('remind me in ten minutes', now).at,
        now.add(const Duration(minutes: 10)));
    expect(TaskTime.parse('Review daily at seven p m', now).at,
        DateTime(2026, 12, 16, 19));
    expect(TaskTime.parse('Review daily at seven p m', now).daily, isTrue);
    expect(TaskTime.parse('Check quote by Friday', now).at,
        DateTime(2026, 12, 18, 9));
    expect(TaskTime.parse('Due today at 12 pm', now).at,
        DateTime(2026, 12, 16, 12));
    expect(TaskTime.parse('Pay on 2026-12-24 at 15:45', now).at,
        DateTime(2026, 12, 24, 15, 45));
    expect(TaskTime.parse('Review report', now).at, isNull);
    expect(TaskTime.suggestions('Hello world'), isEmpty);
  });
}
