import 'dart:io';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'package:citecoach/features/thinkly/practice.dart';
import 'package:citecoach/features/thinkly/paper_screen.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void check(bool value, String reason) {
  if (!value) throw StateError(reason);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    int count = 0;
    for (int i = 1; i <= 3; i++) {
      for (final t in Topic.values) {
        for (int seed = 0; seed < 30; seed++) {
          final sheet = makePaper(i, t, 30, Random(seed));
          check(sheet.map((e) => e.question).toSet().length == 30, 'Duplicate');
          for (final q in sheet) {
            final double expected = switch (q.sign) {
              '+' => (q.a + q.b).toDouble(),
              '-' => (q.a - q.b).toDouble(),
              'x' => (q.a * q.b).toDouble(),
              _ => q.a / q.b
            };
            check(q.answer == expected && q.answer >= 0, 'Wrong key');
            count++;
          }
        }
      }
    }
    final sheet = makePaper(2, Topic.mixed, 20, Random(34));
    for (final answers in [false, true]) {
      final bytes = paperPdf(sheet, 2, answers);
      final doc = PdfDocument(inputBytes: bytes);
      check(doc.pages.count == 2, 'Pagination');
      final text =
          PdfTextExtractor(doc).extractText().replaceAll(RegExp(r'\s+'), '');
      check(text.contains(answers ? 'Answerkey' : 'Practicetest'), 'Heading');
      for (final p in sheet) {
        final lhs = p.question.replaceAll(' ', '');
        check(text.contains('$lhs=${answers ? p.answer : "__________"}'),
            'Incorrect PDF entry for $lhs');
        if (!answers)
          check(!text.contains('$lhs=${p.answer}'), 'Answer leaked');
      }
      doc.dispose();
      File(answers ? 'Primary2-Key.pdf' : 'Primary2-Test.pdf')
          .writeAsBytesSync(bytes);
    }
    check(
        extractActions(
                    'Alex – Draft brief\nPriya – Design screens\nSam – Test app')
                .split('\n')
                .length ==
            3,
        'Missing tasks');
    print(
        'PASS: $count answers, 450 unique-question sets, both PDF variants and whiteboard tasks.');
    exit(0);
  } catch (e, trace) {
    print('FAIL: $e\n$trace');
    exit(1);
  }
}
