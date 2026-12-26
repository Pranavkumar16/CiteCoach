import 'package:citecoach/core/services/storage_service.dart';
import 'package:citecoach/features/setup/presentation/splash_screen.dart';
import 'package:citecoach/features/setup/presentation/tour.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('New tour plays once on upgrade and Skip opens privacy',
      (tester) async {
    SharedPreferences.setMockInitialValues({'intro.welcome.seen': true});
    final storage = StorageService(await SharedPreferences.getInstance());
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
      GoRoute(
          path: '/setup/privacy', builder: (_, __) => const Text('Privacy')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
        child: MaterialApp.router(routerConfig: router)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(storage.hasSeenIntro, isTrue);
    expect(find.text('Privacy'), findsOneWidget);
    router.go('/');
    await tester.pumpAndSettle();
    expect(find.text('Privacy'), findsOneWidget);
  });
  testWidgets('Settings replay can pause, seek and finish', (tester) async {
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(navigatorKey: nav, home: const Text('Settings'))));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const SplashScreen(replay: true)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump();
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(.75);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:36'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    await tester.pump(ThinklyTour.duration);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
