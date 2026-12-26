import 'package:citecoach/features/thinkly/token_buffer.dart';
import 'package:citecoach/features/thinkly/pulse.dart';
import 'package:citecoach/features/thinkly/dashboard.dart';
import 'package:citecoach/core/theme/task_tone.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('First text appears immediately and bursts are combined', (
    t,
  ) async {
    final chunks = <String>[];
    final buffer = TokenBuffer(chunks.add);
    buffer.add(' ');
    buffer.add('Hi');
    buffer.add(' there');
    buffer.add('!');
    expect(chunks, [' Hi']);
    await t.pump(const Duration(milliseconds: 65));
    expect(chunks, [' Hi', ' there!']);
    buffer.add('stale');
    buffer.reset();
    buffer.add('new');
    await t.pump(const Duration(milliseconds: 80));
    expect(chunks, [' Hi', ' there!', 'new']);
  });
  testWidgets(
    'Reduced motion and stopping recording leave no animation running',
    (t) async {
      Future<void> show(bool live, bool reduced) async {
        await t.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: VoiceOrb(live: live),
            ),
          ),
        );
      }

      await show(true, true);
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.graphic_eq), findsOneWidget);
      await show(true, false);
      await t.pump(const Duration(milliseconds: 100));
      await show(false, false);
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.mic_none), findsOneWidget);
    },
  );
  testWidgets(
    'Home action wraps at large text sizes and the full row responds',
    (t) async {
      var taps = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: SizedBox(
                width: 280,
                child: HomeAction(
                  Icons.subject,
                  'Summarise a document',
                  TaskTone.document,
                  () {
                    taps++;
                  },
                ),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Summarise a document'));
      expect(taps, 1);
      expect(t.takeException(), isNull);
    },
  );
}
