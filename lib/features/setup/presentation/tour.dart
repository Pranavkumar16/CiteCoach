import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The app and portrait video export use this same timeline.
class ThinklyTour extends CustomPainter {
  ThinklyTour(this.seconds);
  final double seconds;
  static const duration = Duration(seconds: 48);
  static const titles = [
    'Your AI, right\non your phone.',
    'Ask a question.\nStay offline.',
    'Find the detail\nin a long PDF.',
    'Turn a lesson\ninto practice.',
    'Give your agent\na routine.',
    'Read a website\ninside Thinkly.',
    'Make room\nfor more.',
    'What can I\nhelp with?',
  ];
  static const notes = [
    'Download the AI model once. Then you\ncan chat without an internet connection.',
    'Open Ask a question from Home.\nTry something you’ve always wondered.',
    'Select a document, then ask about it.\nOpen the original to check the answer.',
    'Open Study & Practise to create a paper.\nCheck your work with the answer key.',
    'Give an agent instructions, then check\nthe tasks it finds in your notes.',
    'Enable website reading in Settings.\nPaste a public link in Ask and tap Read.',
    'Planned Singapore price for Google Play.\nOne purchase, no subscription.',
    'Choose a starting point on Home.\nReplay this introduction in Settings.',
  ];
  static const labels = [
    'WELCOME',
    'OFFLINE CHAT',
    'DOCUMENTS',
    'STUDY',
    'AGENTS',
    'OPTIONAL INTERNET',
    'THINKLY PRO',
    'GET STARTED'
  ];
  static const ink = Color(0xff092e48),
      sea = Color(0xff006c65),
      mint = Color(0xff71efd0),
      coral = Color(0xffff987e),
      white = Colors.white,
      ice = Color(0xffe2f7f2);
  late Canvas c;
  late double t;
  double step(double start, [double span = .65]) => Curves.easeOutCubic
      .transform(((t - start) / span).clamp(0, 1).toDouble());
  void layer(double start, VoidCallback draw, {double rise = 24}) {
    final a = step(start);
    if (a == 0) return;
    c.save();
    c.translate(0, rise * (1 - a));
    if (a < 1) c.saveLayer(null, Paint()..color = white.withValues(alpha: a));
    draw();
    if (a < 1) c.restore();
    c.restore();
  }

  void box(double x, double y, double w, double h, Color color,
      [double r = 16, bool shade = false]) {
    final rect =
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    if (shade)
      c.drawRRect(
          rect.shift(const Offset(0, 7)),
          Paint()
            ..color = const Color(0x16002947)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    c.drawRRect(rect, Paint()..color = color);
  }

  void txt(String text, double x, double y, double size, Color color,
      {bool bold = false, bool mid = false, double spacing = 0}) {
    final p = TextPainter(
        text: TextSpan(
            text: text,
            style: TextStyle(
                fontFamily: 'Lexend',
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                fontSize: size,
                height: 1.2,
                letterSpacing: spacing,
                color: color)),
        textAlign: mid ? TextAlign.center : TextAlign.left,
        textDirection: TextDirection.ltr)
      ..layout();
    p.paint(c, Offset(mid ? x - p.width / 2 : x, y));
    p.dispose();
  }

  void icon(IconData data, double x, double y, double size, Color color) {
    final p = TextPainter(
        text: TextSpan(
            text: String.fromCharCode(data.codePoint),
            style: TextStyle(
                fontFamily: data.fontFamily, fontSize: size, color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
    p.paint(c, Offset(x - p.width / 2, y - p.height / 2));
    p.dispose();
  }

  void star(double x, double y, double r, Color color) {
    c.save();
    c.translate(x, y);
    c.scale(r);
    c.drawPath(
        Path()
          ..moveTo(0, -1)
          ..quadraticBezierTo(.1, -.1, 1, 0)
          ..quadraticBezierTo(.1, .1, 0, 1)
          ..quadraticBezierTo(-.1, .1, -1, 0)
          ..quadraticBezierTo(-.1, -.1, 0, -1),
        Paint()..color = color);
    c.restore();
  }

  void logo(double x, double y, double size) {
    c.save();
    c.translate(x - size / 2, y - size / 2);
    c.scale(size / 100);
    box(0, 0, 100, 100, ink, 24);
    c.drawPath(
        Path()
          ..moveTo(45, 30)
          ..lineTo(66, 30)
          ..lineTo(55, 65)
          ..quadraticBezierTo(52, 76, 39, 78)
          ..lineTo(31, 79)
          ..close(),
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [sea, mint])
              .createShader(const Rect.fromLTWH(30, 34, 40, 44)));
    c.drawPath(
        Path()
          ..moveTo(17, 42)
          ..quadraticBezierTo(20, 22, 40, 22)
          ..lineTo(83, 22)
          ..quadraticBezierTo(80, 42, 61, 42)
          ..close(),
        Paint()..color = white);
    star(72, 59, 10, coral);
    c.restore();
  }

  void row(double y, IconData glyph, String title, String sub,
      {Color bg = white}) {
    box(38, y, 284, 76, bg, 19, true);
    box(51, y + 16, 44, 44, ice, 14);
    icon(glyph, 73, y + 38, 24, sea);
    txt(title, 107, y + 16, 14, ink, bold: true);
    txt(sub, 107, y + 40, 12, sea);
  }

  @override
  void paint(Canvas canvas, Size size) {
    c = canvas;
    c.save();
    c.scale(size.width / 360, size.height / 640);
    c.clipRect(const Rect.fromLTWH(0, 0, 360, 640));
    final s = seconds.clamp(0.0, 47.999).toDouble();
    final i = s ~/ 6;
    t = s - i * 6;
    final dark = i == 0 || i == 4 || i == 6;
    final fg = dark ? white : ink, accent = dark ? mint : sea;
    const bounds = Rect.fromLTWH(0, 0, 360, 640);
    c.drawRect(
        bounds,
        Paint()
          ..shader = RadialGradient(
                  center: Alignment(.35 * math.sin(t), .02),
                  radius: 1.14,
                  colors: dark
                      ? const [Color(0xff0b676c), Color(0xff071e39)]
                      : const [Color(0xffb5f0de), Color(0xfff7fbfa)])
              .createShader(bounds));
    for (int j = 0; j < 3; j++) {
      c.drawCircle(
          Offset(180 + 10 * math.sin(t + j), 337),
          137 + j * 34 + 6 * math.sin(t + j),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = .9
            ..color = accent.withValues(alpha: .12));
    }
    for (int j = 0; j < 12; j++) {
      final a = j * math.pi / 6 + t * .08;
      star(
          180 + 158 * math.cos(a),
          333 + 134 * math.sin(a),
          4 + 2 * math.sin(t * 3 + j),
          j % 3 == 0 ? coral : accent.withValues(alpha: .45));
    }
    logo(38, 38, 30);
    txt('Thinkly', 60, 26, 19, fg, bold: true, spacing: -.5);
    txt('0${i + 1}   /   08', 332 - 57, 31, 11, fg, bold: true);
    layer(0, () {
      txt(labels[i], 180, 86, 11, accent, bold: true, mid: true, spacing: 2);
      txt(titles[i], 180, 108, 30, fg, bold: true, mid: true, spacing: -1.1);
    });
    layer(.28, () {
      switch (i) {
        case 0:
          for (int j = 0; j < 3; j++) {
            final a = t * .65 + j * 2.094;
            c.drawCircle(
                Offset(180 + 111 * math.cos(a), 330 + 100 * math.sin(a)),
                6,
                Paint()..color = j == 1 ? coral : mint);
          }
          logo(180, 313 + 4 * math.sin(2 * t), 112 + 18 * step(.3));
          txt('Thinkly', 180, 393, 29, white,
              mid: true, bold: true, spacing: -1);
        case 1:
          box(88, 230, 242, 57, sea, 20, true);
          txt('Why do leaves look green?', 209, 249, 14, white, mid: true);
          layer(1.55, () {
            box(30, 304, 268, 134, white, 20, true);
            logo(58, 332, 28);
            txt('Thinkly', 81, 322, 15, ink, bold: true);
            txt('Chlorophyll absorbs mostly red\nand blue light. More green light\nreaches your eyes.',
                48, 359, 14, ink);
          });
        case 2:
          row(218, Icons.picture_as_pdf_outlined, 'Field trip.pdf',
              'School newsletter  /  Page 2');
          layer(1.2, () {
            box(95, 312, 230, 48, sea);
            txt('When does the bus leave?', 210, 327, 14, white, mid: true);
          });
          layer(2.25, () {
            box(34, 378, 242, 66, white, 17, true);
            txt('The bus leaves at 8 am.', 50, 398, 16, ink, bold: true);
            box(211, 421, 46 * step(2.65), 3, coral);
          });
        case 3:
          c.save();
          c.translate(180, 332);
          c.rotate(-.08);
          box(-121, -108, 242, 216, sea, 19, true);
          c.restore();
          box(59, 220, 242, 226, white, 18, true);
          txt('Primary 2   /   Maths', 79, 241, 15, sea, bold: true);
          for (int n = 0; n < 3; n++) {
            final y = 289.0 + n * 46;
            txt(['24 + 15 =', '53 − 21 =', '16 + 27 ='][n], 81, y, 19, ink);
            box(213, y - 4, 65, 33, ice, 9);
            layer(1.6 + n * .62, () {
              txt(['39', '32', '43'][n], 245, y, 19, sea,
                  bold: true, mid: true);
            }, rise: 9);
          }
        case 4:
          row(217, Icons.hub_outlined, 'Meeting assistant',
              'Find tasks and due dates');
          layer(1.2, () {
            box(56, 310, 248, 51, ink);
            txt('“Send the quote by Friday.”', 180, 326, 14, white, mid: true);
          });
          layer(2.35, () {
            row(378, Icons.check_circle_outline, 'Send the quote',
                'Due Friday  /  Review task',
                bg: ice);
          });
        case 5:
          row(217, Icons.language, 'Website reading', 'Off by default');
          final on = step(1.15, .45);
          box(262, 243, 46, 25, Color.lerp(const Color(0xff9aaeb7), sea, on)!);
          box(265 + 21 * on, 246, 19, 19, white);
          layer(1.6, () {
            box(38, 311, 284, 135, white, 19, true);
            txt('https://example.org/guide', 56, 330, 14, ink);
            box(55, 366, 250, 3, ice);
            box(55, 366, 250 * step(2.7, 1.1), 3, sea);
            box(55, 383, 250, 45, sea);
            txt(t < 3.8 ? 'Read' : 'Ask about this page', 180, 396, 15, white,
                bold: true, mid: true);
          });
        case 6:
          box(34, 211, 292, 250, white, 24, true);
          txt('Thinkly Pro', 59, 233, 19, ink, bold: true);
          star(290, 245, 16, coral);
          txt(r'S$29.99', 57, 264, 34, sea, bold: true, spacing: -1);
          txt('Lifetime', 222, 280, 14, ink, bold: true);
          for (int n = 0; n < 3; n++) {
            layer(1 + n * .55, () {
              final y = 331.0 + n * 38;
              icon(Icons.check_circle_rounded, 68, y, 21, sea);
              txt(
                  [
                    'Unlimited practice papers',
                    'Multiple custom assistants',
                    'Work and personal spaces'
                  ][n],
                  88,
                  y - 9,
                  14,
                  ink);
            }, rise: 12);
          }
        case 7:
          box(26, 208, 308, 266, white, 24, true);
          box(41, 225, 278, 52, ink, 16);
          icon(Icons.auto_awesome_rounded, 65, 251, 21, mint);
          txt('Ask a question', 86, 241, 16, white, bold: true);
          icon(Icons.arrow_forward, 295, 251, 19, white);
          for (int n = 0; n < 4; n++) {
            layer(.65 + n * .22, () {
              final x = 41.0 + 144 * (n % 2), y = 288.0 + 87 * (n ~/ 2);
              box(
                  x,
                  y,
                  134,
                  78,
                  [
                    ice,
                    const Color(0xffeeeaff),
                    const Color(0xffffefe4),
                    const Color(0xffe4f3ff)
                  ][n],
                  14);
              icon(
                  [
                    Icons.subject_rounded,
                    Icons.graphic_eq_rounded,
                    Icons.school_outlined,
                    Icons.document_scanner_outlined
                  ][n],
                  x + 21,
                  y + 18,
                  21,
                  ink);
              txt(
                  [
                    'Summarise a\ndocument',
                    'Turn a meeting\ninto tasks',
                    'Study & Practise',
                    'Scan notes'
                  ][n],
                  x + 11,
                  y + 36,
                  12,
                  ink,
                  bold: true);
            });
          }
      }
    });
    layer(.7, () {
      txt(notes[i], 180, 506, 14, fg, mid: true);
    });
    for (int j = 0; j < 8; j++) {
      box(26 + j * 39, 590, 34, 4, fg.withValues(alpha: .17));
      if (j <= i) box(26 + j * 39, 590, j < i ? 34 : 34 * t / 6, 4, accent);
    }
    if (i < 7 && t > 5.54 || i > 0 && t < .38) {
      final x = t > 5.54 ? step(5.54, .46) : step(0, .38);
      c.drawRect(
          Rect.fromLTWH(t > 5.54 ? 360 * (1 - x) : -360 * x, 0, 360, 640),
          Paint()..color = mint);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(ThinklyTour old) => old.seconds != seconds;
}
