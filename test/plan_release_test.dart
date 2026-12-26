import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citecoach/features/thinkly/plan.dart';

void main() {
  setUp(() {
    Plan.waiting = false;
    Plan.price = null;
    Plan.pending = false;
    Plan.status.value = '';
  });
  testWidgets('Play purchase and restore remain discoverable offline',
      (tester) async {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Plan.play, (call) async {
      expect(call.method, 'refresh');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(Plan.play, null));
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

  testWidgets('Only a confirmed Play price can start checkout', (tester) async {
    final calls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(Plan.play, (call) async {
      calls.add(call.method);
      if (call.method == 'buy') expect(call.arguments, r'S$29.99');
      return null;
    });
    addTearDown(() {
      Plan.price = null;
      Plan.pending = false;
      messenger.setMockMethodCallHandler(Plan.play, null);
    });
    SharedPreferences.setMockInitialValues({});
    Plan.init(await SharedPreferences.getInstance());
    Plan.price = null;
    await Plan.request('buy');
    expect(calls, isEmpty);
    Plan.price = r'S$29.99';
    Plan.pending = true;
    await Plan.request('buy');
    expect(calls, isEmpty);
    Plan.pending = false;
    await Plan.request('buy');
    await Plan.request('restore');
    expect(calls, ['buy', 'restore']);
    expect(Plan.pro, isFalse);
  });
}
