import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/services/storage_service.dart';
import '../domain/setup_state.dart';
import '../providers/setup_provider.dart';
import 'tour.dart';

class SplashScreen extends ConsumerStatefulWidget {
  final bool replay;
  const SplashScreen({super.key, this.replay = false});
  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final clock = AnimationController(
      vsync: this,
      duration: ThinklyTour.duration,
      animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });
  bool finished = false, resume = false, scrubbing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || finished) return;
      if (!widget.replay && ref.read(storageServiceProvider).hasSeenIntro) {
        _finish();
      } else if (!MediaQuery.disableAnimationsOf(context)) {
        clock.forward();
      } else {
        clock.value = 4 / 48;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (resume && !finished) clock.forward();
      resume = false;
    } else if (clock.isAnimating) {
      resume = true;
      clock.stop();
    }
  }

  void _finish() {
    if (!mounted || finished) return;
    finished = true;
    clock.stop();
    if (widget.replay) {
      Navigator.pop(context);
      return;
    }
    final store = ref.read(storageServiceProvider);
    if (!store.hasSeenIntro)
      unawaited(store.markIntroSeen().catchError((Object _) {}));
    final step = ref.read(setupProvider).currentStep;
    if (step == SetupStep.splash) {
      ref.read(setupProvider.notifier).completeSplash();
      context.go(SetupStep.privacy.routePath);
    } else {
      context.go(step == SetupStep.done ? '/home' : step.routePath);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: ThinklyTour.ink,
      body: SafeArea(
          child: Column(children: [
        Expanded(
            child: Center(
                child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: AnimatedBuilder(
                        animation: clock,
                        builder: (_, __) {
                          final time = clock.value * 48;
                          final i = (time ~/ 6).clamp(0, 7);
                          return Semantics(
                              label:
                                  '${ThinklyTour.titles[i]} ${ThinklyTour.notes[i]}',
                              child: CustomPaint(painter: ThinklyTour(time)));
                        })))),
        AnimatedBuilder(
            animation: clock,
            builder: (_, __) => Row(children: [
                  IconButton(
                      color: Colors.white,
                      tooltip: clock.isAnimating ? 'Pause' : 'Play',
                      onPressed: () => setState(() {
                            if (clock.isAnimating) {
                              clock.stop();
                            } else {
                              clock.forward();
                            }
                          }),
                      icon: Icon(
                          clock.isAnimating ? Icons.pause : Icons.play_arrow)),
                  Expanded(
                      child: Slider(
                          activeColor: ThinklyTour.mint,
                          inactiveColor: Colors.white24,
                          value: clock.value,
                          onChangeStart: (_) {
                            scrubbing = clock.isAnimating;
                            clock.stop();
                          },
                          onChanged: (v) =>
                              clock.value = v.clamp(0, .99999).toDouble(),
                          onChangeEnd: (v) {
                            if (v == 1) {
                              _finish();
                            } else if (scrubbing && !finished) {
                              clock.forward();
                            }
                          })),
                  Text(
                      '0:${(clock.value * 48).floor().toString().padLeft(2, '0')}',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12)),
                  TextButton(
                      onPressed: _finish,
                      style: TextButton.styleFrom(
                          foregroundColor: ThinklyTour.mint),
                      child: Text(widget.replay ? 'Close' : 'Skip'))
                ]))
      ])));
}
