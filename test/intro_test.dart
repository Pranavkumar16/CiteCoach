import 'package:citecoach/core/services/storage_service.dart';
import 'package:citecoach/features/setup/presentation/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

class IntroPlayer extends VideoPlayerController {
  IntroPlayer({this.fail = false}) : super.asset('welcome.mp4');
  final bool fail;
  bool started = false;

  @override
  Future<void> initialize() async {
    if (fail) throw StateError('Decoder unavailable');
    value = const VideoPlayerValue(
      duration: Duration(seconds: 50),
      size: Size(720, 1280),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double volume) async {}
  @override
  Future<void> play() async {
    started = true;
    value = value.copyWith(isPlaying: true);
  }
}

void main() {
  testWidgets('First launch plays once and Skip opens privacy', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService(await SharedPreferences.getInstance());
    var starts = 0;
    final player = IntroPlayer();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const SplashScreen()),
      GoRoute(
          path: '/setup/privacy', builder: (_, __) => const Text('Privacy')),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(overrides: [
      storageServiceProvider.overrideWithValue(storage),
      introControllerProvider.overrideWithValue(() {
        starts++;
        return player;
      }),
    ], child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    expect(player.started, isTrue);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy'), findsOneWidget);
    expect(storage.hasSeenIntro, isTrue);
    router.go('/');
    await tester.pumpAndSettle();
    expect(starts, 1);
    expect(find.text('Privacy'), findsOneWidget);
  });

  testWidgets('Replay recovers from failure and returns to Settings',
      (tester) async {
    final player = IntroPlayer();
    var attempts = 0;
    final nav = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(overrides: [
      introControllerProvider.overrideWithValue(
          () => attempts++ == 0 ? IntroPlayer(fail: true) : player),
    ], child: MaterialApp(navigatorKey: nav, home: const Text('Settings'))));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const SplashScreen(replay: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(player.started, isTrue);
    player.value = player.value.copyWith(isCompleted: true);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });
}
