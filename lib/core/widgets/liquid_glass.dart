import 'dart:ui' as ui;
import 'package:flutter/material.dart';

const ocean = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B375F), Color(0xFF075E76), Color(0xFF007868)]);

class LiquidGlass extends StatelessWidget {
  const LiquidGlass(
      {super.key, required this.child, this.bar = false, this.radius = 28});
  final Widget child;
  final bool bar;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final high = MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    final dark = theme.brightness == Brightness.dark;
    final round = BorderRadius.circular(radius);
    final base = dark ? const Color(0xff102D3C) : Colors.white;
    return DecoratedBox(
        decoration: BoxDecoration(borderRadius: round, boxShadow: const [
          BoxShadow(
              color: Color(0x1805394A), offset: Offset(0, 7), blurRadius: 22)
        ]),
        child: ClipRRect(
            borderRadius: round,
            child: Stack(children: [
              if (!bar)
                Positioned.fill(
                    child: DecoratedBox(
                        decoration: const BoxDecoration(gradient: ocean))),
              if (!bar && !high) ...[
                Positioned(
                    top: -106,
                    right: -30,
                    child: _orb(218, const Color(0x604BEACD))),
                Positioned(
                    bottom: -155,
                    left: -55,
                    child: _orb(245, const Color(0x7054ABFF))),
                Positioned(
                    top: -170,
                    left: 50,
                    child: Transform.rotate(
                        angle: -.44,
                        child: Container(
                            width: 74, height: 470, color: Colors.white12)))
              ],
              BackdropFilter(
                  filter: ui.ImageFilter.blur(
                      sigmaX: high ? 0 : 14, sigmaY: high ? 0 : 14),
                  child: Container(
                      decoration: BoxDecoration(
                          borderRadius: round,
                          gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: bar
                                  ? [
                                      base.withValues(alpha: high ? 1 : .92),
                                      base.withValues(alpha: high ? 1 : .84)
                                    ]
                                  : [
                                      Colors.white
                                          .withValues(alpha: high ? 0 : .08),
                                      Colors.transparent,
                                      Colors.white
                                          .withValues(alpha: high ? 0 : .04)
                                    ]),
                          border: Border.all(
                              color:
                                  dark && bar ? Colors.white24 : Colors.white60,
                              width: 1.2)),
                      child: Material(color: Colors.transparent, child: child)))
            ])));
  }

  Widget _orb(double size, Color color) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: Border.all(color: Colors.white38, width: 5)));
}
