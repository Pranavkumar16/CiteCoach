import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:citecoach/core/theme/app_theme_data.dart';

void main() {
  group('Thinkly theme', () {
    test('midnight theme uses the approved brand palette', () {
      final theme = AppThemeData.midnight();

      expect(theme.background, const Color(0xFF071B29));
      expect(theme.surface, const Color(0xFF0B2A3B));
      expect(theme.accentSolid, const Color(0xFF81EDDA));
      expect(theme.citation, const Color(0xFFFF796C));
      expect(theme.textPrimary, const Color(0xFFF1FAFA));
      expect(theme.isDark, isTrue);
    });

    test('daylight theme keeps porcelain surfaces and navy ink', () {
      final theme = AppThemeData.daylight();

      expect(theme.background, const Color(0xFFF7F8FC));
      expect(theme.textPrimary, const Color(0xFF142840));
      expect(theme.isDark, isFalse);
    });

    test('AMOLED theme keeps a true-black background and brand accents', () {
      final theme = AppThemeData.amoled();

      expect(theme.background, Colors.black);
      expect(theme.accentSolid, const Color(0xFF81EDDA));
      expect(theme.citation, const Color(0xFFFF796C));
      expect(theme.isDark, isTrue);
    });
  });
}
