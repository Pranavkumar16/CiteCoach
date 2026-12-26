import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:citecoach/core/theme/app_theme.dart';
import 'package:citecoach/core/theme/app_theme_data.dart';
import 'package:citecoach/core/theme/task_tone.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (max(x, y) + .05) / (min(x, y) + .05);
}

void main() {
  for (final theme in [
    AppThemeData.daylight(),
    AppThemeData.midnight(),
    AppThemeData.amoled()
  ]) {
    test('Readable navigation, task cards and labels in ${theme.variant}', () {
      final data = AppTheme.fromExtension(theme);
      final nav = data.navigationBarTheme;
      for (final tone in TaskTone.values) {
        final bg = tone.fill(data.brightness);
        expect(contrast(theme.textPrimary, bg), greaterThanOrEqualTo(4.5));
        expect(
            contrast(tone.ink(data.brightness), bg), greaterThanOrEqualTo(4.5));
      }
      for (final states in [
        <WidgetState>{},
        {WidgetState.selected}
      ]) {
        final selected = states.contains(WidgetState.selected);
        final bg = selected ? nav.indicatorColor! : theme.surface;
        expect(contrast(nav.iconTheme!.resolve(states)!.color!, bg),
            greaterThanOrEqualTo(3));
        expect(
            contrast(
                nav.labelTextStyle!.resolve(states)!.color!, theme.surface),
            greaterThanOrEqualTo(4.5));
      }
      expect(contrast(theme.textSecondary, theme.surfaceElevated),
          greaterThanOrEqualTo(4.5));
      expect(
          contrast(data.colorScheme.onPrimaryContainer,
              data.colorScheme.primaryContainer),
          greaterThanOrEqualTo(4.5));
    });
  }
}
