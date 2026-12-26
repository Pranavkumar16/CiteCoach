import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Indicates recording state, not measured microphone volume.
class VoiceOrb extends StatefulWidget {
  const VoiceOrb({super.key, required this.live, this.working = false});
  final bool live, working;
  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1650),
  );
  bool reduced = false;

  void sync() {
    if (!reduced && (widget.live || widget.working)) {
      if (!beat.isAnimating) beat.repeat();
    } else {
      beat.reset();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    sync();
  }

  @override
  void didUpdateWidget(VoiceOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _Signal(beat, widget.live, widget.working),
        child: SizedBox.square(
          dimension: 104,
          child: Icon(
            widget.live
                ? Icons.graphic_eq
                : widget.working
                ? Icons.more_horiz
                : Icons.mic_none,
            color: Colors.white,
            size: 32,
          ),
        ),
      ),
    ),
  );
}

class _Signal extends CustomPainter {
  _Signal(this.beat, this.live, this.working) : super(repaint: beat);
  final Animation<double> beat;
  final bool live, working;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final tone = live ? const Color(0xffb03358) : const Color(0xff006b74);
    final pulse = (1 - math.cos(beat.value * 2 * math.pi)) / 2;
    final paint = Paint();
    for (var i = 1; i <= 2; i++) {
      canvas.drawCircle(
        c,
        33 + i * (5 + 4 * pulse),
        paint..color = tone.withValues(alpha: .13),
      );
    }
    canvas.drawCircle(
      c,
      32,
      paint
        ..shader = RadialGradient(
          center: const Alignment(-.45, -.6),
          radius: 1.1,
          colors: [
            live ? const Color(0xffdf5470) : const Color(0xff15998e),
            tone,
            const Color(0xff112e50),
          ],
        ).createShader(Offset.zero & size),
    );
    if (working) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: 38),
        beat.value * 2 * math.pi,
        2,
        false,
        Paint()
          ..color = tone
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_Signal old) =>
      old.live != live || old.working != working || old.beat != beat;
}

class ReplyStatus extends StatelessWidget {
  const ReplyStatus(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 16,
            child: MediaQuery.disableAnimationsOf(context)
                ? const Icon(Icons.more_horiz, size: 16)
                : const CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              child: Align(
                key: ValueKey(label),
                alignment: Alignment.centerLeft,
                child: Text(label),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
