import 'plan.dart';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Rect;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'practice.dart';

List<int> paperPdf(List<Problem> items, int level, bool key) {
  final pdf = PdfDocument();
  try {
    final font = PdfStandardFont(PdfFontFamily.helvetica, 15);
    final heading = PdfStandardFont(
      PdfFontFamily.helvetica,
      22,
      style: PdfFontStyle.bold,
    );
    for (int start = 0; start < items.length; start += 10) {
      final g = pdf.pages.add().graphics;
      g.drawString(
        'Thinkly   /   Primary $level maths',
        font,
        bounds: const Rect.fromLTWH(10, 4, 470, 25),
      );
      g.drawString(
        key ? 'Answer key' : 'Practice test',
        heading,
        bounds: const Rect.fromLTWH(10, 37, 470, 34),
      );
      g.drawString(
        key ? 'For parents' : 'Name: ____________________     Date: __________',
        font,
        bounds: const Rect.fromLTWH(10, 85, 470, 30),
      );
      for (int j = start; j < min(start + 10, items.length); j++) {
        final p = items[j];
        g.drawString(
          '${j + 1}.     ${p.question}    =    ${key ? p.answer : "__________"}',
          font,
          bounds: Rect.fromLTWH(10, 134.0 + (j - start) * 56, 470, 36),
        );
      }
      g.drawString(
        'Page ${start ~/ 10 + 1} of ${(items.length / 10).ceil()}',
        font,
        bounds: const Rect.fromLTWH(10, 710, 460, 25),
      );
    }
    return pdf.saveSync();
  } finally {
    pdf.dispose();
  }
}

class PaperScreen extends StatefulWidget {
  const PaperScreen({super.key});
  @override
  State<PaperScreen> createState() => _PaperState();
}

class _PaperState extends State<PaperScreen> {
  int grade = 2, count = 10;
  Topic topic = Topic.mixed;
  List<Problem> items = [];
  bool showing = false;
  void reset() {
    items = [];
    showing = false;
  }

  Future<void> export(bool answers) async {
    try {
      final root = await getTemporaryDirectory();
      final dir = await root.createTemp('practice_');
      final file = File(
        '${dir.path}/Primary-$grade-${answers ? "Answer-key" : "Maths-test"}.pdf',
      );
      await file.writeAsBytes(paperPdf(items, grade, answers), flush: true);
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox;
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'application/pdf'),
      ], sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not export this PDF. Try again.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Maths practice')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Choose a primary level',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        SegmentedButton<int>(
          segments: [
            for (int i = 1; i <= 3; i++)
              ButtonSegment(value: i, label: Text('P$i')),
          ],
          selected: {grade},
          onSelectionChanged: (v) => setState(() {
            grade = v.first;
            reset();
          }),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<Topic>(
          isExpanded: true,
          initialValue: topic,
          decoration: const InputDecoration(labelText: 'Topic'),
          items: [
            for (final t in Topic.values)
              DropdownMenuItem(
                value: t,
                child: Text(t.name[0].toUpperCase() + t.name.substring(1), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            topic = v!;
            reset();
          }),
        ),
        const SizedBox(height: 12),
        Text(
          'Number of questions',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final n in [5, 10, 20, 30])
              ChoiceChip(
                label: Semantics(
                  label: '$n questions',
                  excludeSemantics: true,
                  child: Text('$n'),
                ),
                selected: count == n,
                onSelected: (_) => setState(() {
                  count = n;
                  reset();
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            if (!await Plan.allow(context, 'papers', 3) || !mounted) return;
            await Plan.count('papers');
            if (!mounted) return;
            setState(() {
              items = makePaper(grade, topic, count, Random());
              showing = false;
            });
          },
          icon: const Icon(Icons.auto_awesome),
          label: Text(items.isEmpty ? 'Generate test' : 'Generate a new test'),
        ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => export(false),
            icon: const Icon(Icons.picture_as_pdf),
            label: const Text('Save or share test PDF'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => export(true),
            icon: const Icon(Icons.key),
            label: const Text('Save or share answer key PDF'),
          ),
          SwitchListTile(
            title: const Text('Show answers'),
            value: showing,
            onChanged: (v) => setState(() => showing = v),
          ),
          for (int i = 0; i < items.length; i++)
            Card(
              child: ListTile(
                leading: Text('${i + 1}.'),
                title: Text(
                  '${items[i].question}  =  ${showing ? items[i].answer : "_____"}',
                ),
              ),
            ),
        ],
      ],
    ),
  );
}
