import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/theme_provider.dart';
import '../domain/setup_state.dart';
import '../providers/setup_provider.dart';

/// The locally bundled introduction runs once per installation.
class SplashScreen extends ConsumerStatefulWidget {
  final bool replay;
  const SplashScreen({super.key, this.replay = false});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  static const _seen = 'thinkly_intro_seen_v1';
  VideoPlayerController? _player;
  Timer? _timeout;
  bool _finished = false;
  bool _ready = false;
  bool _muted = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  Future<void> _start() async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (!widget.replay &&
        (ref.read(setupProvider).currentStep != SetupStep.splash ||
            prefs.getBool(_seen) == true ||
            MediaQuery.disableAnimationsOf(context))) {
      _finish();
      return;
    }
    try {
      // Record the first attempt, including skip and interrupted playback.
      if (!widget.replay) await prefs.setBool(_seen, true);
      if (!mounted || _finished) return;
      final video = VideoPlayerController.asset('assets/video/welcome.mp4');
      _player = video;
      await video.initialize().timeout(const Duration(seconds: 5));
      if (!mounted || _finished) return;
      await video.setVolume(0);
      if (!mounted || _finished) return;
      video.addListener(_checkPlayback);
      setState(() => _ready = true);
      if (!widget.replay)
        _timeout =
            Timer(video.value.duration + const Duration(seconds: 5), _finish);
      await video.play();
    } catch (_) {
      _finish();
    }
  }

  void _checkPlayback() {
    final state = _player?.value;
    if (state != null && (state.hasError || state.isCompleted)) _finish();
  }

  void _finish() {
    if (!mounted || _finished) return;
    _finished = true;
    _timeout?.cancel();
    _player?.removeListener(_checkPlayback);
    if (widget.replay) {
      Navigator.pop(context);
      return;
    }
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
    _timeout?.cancel();
    _player?.removeListener(_checkPlayback);
    _player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF3FCFC),
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: _ready
                  ? Semantics(
                      label:
                          'Scan documents, ask questions, and study offline.',
                      child: AspectRatio(
                        aspectRatio: _player!.value.aspectRatio,
                        child: VideoPlayer(_player!),
                      ),
                    )
                  : const Text('Thinkly',
                      style: TextStyle(
                          color: Color(0xff073959),
                          fontSize: 34,
                          fontWeight: FontWeight.bold)),
            ),
            if (widget.replay && _ready)
              Positioned(
                  bottom: 5,
                  left: 12,
                  right: 12,
                  child: Row(children: [
                    IconButton.filledTonal(
                        tooltip: 'Play or pause',
                        icon: Icon(_player!.value.isPlaying
                            ? Icons.pause
                            : Icons.play_arrow),
                        onPressed: () async {
                          if (_player!.value.isPlaying) {
                            await _player!.pause();
                          } else {
                            await _player!.play();
                          }
                          if (mounted) setState(() {});
                        }),
                    Expanded(
                        child: VideoProgressIndicator(_player!,
                            allowScrubbing: true))
                  ])),
            if (_ready)
              Positioned(
                top: 8,
                left: 12,
                child: IconButton.filledTonal(
                  tooltip: _muted ? 'Play music' : 'Mute music',
                  icon: Icon(_muted ? Icons.volume_off : Icons.volume_up),
                  onPressed: () {
                    setState(() => _muted = !_muted);
                    _player?.setVolume(_muted ? 0 : 1);
                  },
                ),
              ),
            Positioned(
              top: 8,
              right: 12,
              child: TextButton(
                style: TextButton.styleFrom(
                    backgroundColor: const Color(0xffE6F8F5),
                    foregroundColor: const Color(0xff085975)),
                onPressed: _finish,
                child: Text(widget.replay ? 'Close' : 'Skip'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
