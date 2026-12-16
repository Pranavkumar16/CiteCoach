import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/features/thinkly/actions.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final now = DateTime(2026, 12, 16, 14);
  test('meeting owners, deadlines, no duplicate or cancelled actions', () {
    final rows = commitments(
      'Pranav will submit the project report by Friday. Ravi will complete testing by Wednesday. We need to follow up with the client next week. Ravi will complete testing by Wednesday. Do not send the email. Check task done. Can we prepare a paper?',
      now,
    );
    expect(rows.length, 3);
    expect(rows.first['owner'], 'Pranav');
    expect(rows[1]['owner'], 'Ravi');
    expect(rows.last['owner'], 'Unassigned');
    expect(rows.first['due'], DateTime(2026, 12, 18, 9).millisecondsSinceEpoch);
    expect(rows.last['due'], DateTime(2026, 12, 21, 9).millisecondsSinceEpoch);
  });
  test('no invented deadline and short test', () {
    final rows = commitments(
      'Send quote. Maya will review notes in two minutes.',
      now,
    );
    expect(rows.first['due'], 0);
    expect(
      rows.last['due'],
      now.add(const Duration(minutes: 2)).millisecondsSinceEpoch,
    );
  });
  test(
    'monthly counts stay separate and Pro does not spend free scans',
    () async {
      SharedPreferences.setMockInitialValues({'documents-2020-01': 50});
      Plan.init(await SharedPreferences.getInstance());
      expect(Plan.used('documents'), 0);
      for (var i = 0; i < 5; i++) {
        await Plan.count('documents');
      }
      expect(Plan.used('documents'), 5);
      expect(Plan.used('papers'), 0);
      await Plan.prefs.setBool(
        Plan.preview ? 'previewAccess' : 'playAccess',
        true,
      );
      await Plan.count('documents');
      expect(Plan.used('documents'), 5);
    },
  );
}
