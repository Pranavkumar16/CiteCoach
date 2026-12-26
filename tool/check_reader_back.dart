// Run with the Flutter test engine. Exercises real GoRouter and PopScope.
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:citecoach/features/reader/presentation/reader_navigation.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final router = GoRouter(initialLocation: '/library', routes: [
    for (final path in ['/library', '/chat', '/ready', '/pdf'])
      GoRoute(
          path: path,
          builder: (context, state) => path != '/pdf'
              ? Scaffold(body: Text(path))
              : ReaderNavigation(
                  fallback: '/library', child: Scaffold(body: Text(path)))),
  ]);
  runApp(MaterialApp.router(routerConfig: router));
  Future<void> settle() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    await binding.endOfFrame;
  }

  try {
    await settle();
    for (final origin in ['/library', '/chat', '/ready', '/pdf']) {
      for (final system in [true, false]) {
        router.go(origin);
        await settle();
        if (origin != '/pdf') {
          router.push('/pdf');
          await settle();
        }
        final ctx =
            router.routerDelegate.navigatorKey.currentState!.overlay!.context;
        if (system) {
          if (!await binding.handlePopRoute())
            throw StateError('Unhandled Back');
        } else {
          ReaderNavigation.leave(ctx, '/library');
        }
        await settle();
        final target = origin == '/pdf' ? '/library' : origin;
        if (router.canPop() || router.state.uri.path != target)
          throw StateError('Expected $target, got ${router.state.uri}');
        print('PASS $origin system=$system');
      }
    }
    exit(0);
  } catch (e, st) {
    print('$e $st');
    exit(1);
  }
}
