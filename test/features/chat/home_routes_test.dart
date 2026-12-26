import 'package:citecoach/features/thinkly/study.dart';
import 'package:citecoach/features/thinkly/agents_home.dart';
import 'package:citecoach/features/thinkly/dashboard.dart';
import 'package:citecoach/features/thinkly/ask.dart';
import 'package:citecoach/features/thinkly/scan.dart';
import 'package:citecoach/features/thinkly/plan.dart';
import 'package:citecoach/features/setup/data/setup_repository.dart';
import 'package:citecoach/features/setup/domain/setup_state.dart';
import 'package:citecoach/features/chat/data/llm_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Setup implements SetupRepository {
  @override
  SetupState loadSetupState() => SetupState.completed();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Model extends LlmService {
  @override
  Future<bool> initialize() async => true;
}

void main() {
  for (final width in [320, 390]) {
    testWidgets('Choose a task on Home at $width', (t) async {
      t.view.physicalSize = Size(width.toDouble(), 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      Plan.init(await SharedPreferences.getInstance());
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        bridge14,
        (call) async =>
            call.method == 'list' ? {'items': <String>[]} : <String>[],
      );
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, __) => const Dashboard()),
          GoRoute(path:'/study',builder:(_,__)=>const StudyHub()),
          GoRoute(path:'/agents',builder:(_,__)=>const AgentsHome()),
          GoRoute(path: '/ask', builder: (_, __) => const AskScreen()),
          GoRoute(
            path: '/scan',
            builder: (_, s) =>
                ScanScreen(summary: s.uri.queryParameters['goal'] == 'summary'),
          ),
        ],
      );
      addTearDown(router.dispose);
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            setupRepositoryProvider.overrideWithValue(_Setup()),
            llmServiceProvider.overrideWithValue(_Model()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(String label) async {
        if(find.text(label).evaluate().isEmpty){await t.scrollUntilVisible(find.text(label),180,scrollable:find.byType(Scrollable).first);await t.pumpAndSettle();}
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      expect(tabs16,contains('/agents'));
      await tap('Ask a question');
      expect(find.byTooltip('Send question'), findsOneWidget);
      expect(find.text('Quick reply'), findsNothing);
      await t.tap(find.byTooltip('Chat options'));
      await t.pumpAndSettle();
      expect(find.text('Quick reply'), findsOneWidget);
      router.go('/');
      await t.pumpAndSettle();
      await tap('Summarise a document');
      expect(find.text('Extract action items'), findsNothing);
      await tap('Paste text');
      expect(t.widget<ReviewScreen>(find.byType(ReviewScreen)).action, 1);
      router.go('/');
      await t.pumpAndSettle();
      await tap('Turn a meeting into tasks');
      expect(find.text('Everyone agrees to transcription'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap('Study & Practise');
      await tap('Primary maths worksheets');
      expect(find.text('Generate test'), findsOneWidget);
      router.go('/agents');await t.pumpAndSettle();await tap('Tutor');expect(find.byTooltip('Send question'),findsOneWidget);
    });
  }
}
