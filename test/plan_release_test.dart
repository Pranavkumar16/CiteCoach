import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citecoach/features/thinkly/plan.dart';

void main() {
  testWidgets('Play purchase and restore remain discoverable offline',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    Plan.init(await SharedPreferences.getInstance());
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => Plan.show(context),
                    child: const Text('Plans'))))));
    await tester.tap(find.text('Plans'));
    await tester.pumpAndSettle();
    expect(find.text('Buy Pro · Check price'), findsOneWidget);
    expect(find.text('One-time purchase'), findsOneWidget);
    expect(find.text('Restore purchase'), findsOneWidget);
    expect(find.text('Documents   0 of 5'), findsOneWidget);
    expect(Plan.pro, isFalse);
    expect(tester.takeException(), isNull);
  });
}
