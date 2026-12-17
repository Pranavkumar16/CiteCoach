import 'package:citecoach/features/thinkly/listen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  testWidgets(
      'Meeting permission precedes listening and typed notes can be reviewed',
      (tester) async {
    tester.view.physicalSize = const Size(414, 1120);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: ListenPage(agent: 'Meeting assistant'))));
    final button = find.ancestor(
        of: find.text('Start listening'),
        matching: find.byWidgetPredicate((w) => w is FilledButton));
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    await tester.enterText(
        find.byType(TextField), 'Alex will send the quote by Friday');
    await tester.pump();
    await tester.ensureVisible(find.text('Find tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Read aloud'), findsOneWidget);
    expect(find.text('Review and save notes'), findsOneWidget);
  });
}
