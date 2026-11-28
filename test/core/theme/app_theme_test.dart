import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';

void main() {
  group('AppTheme color tokens and ThemeData', () {
    test('defines signature WhatsApp-inspired palette constants', () {
      expect(AppTheme.darkTeal, equals(const Color(0xFF075E54)));
      expect(AppTheme.emeraldGreen, equals(const Color(0xFF128C7E)));
      expect(AppTheme.brightGreen, equals(const Color(0xFF25D366)));
      expect(AppTheme.outgoingBubbleGreen, equals(const Color(0xFFDCF8C6)));
      expect(AppTheme.incomingBubbleWhite, equals(const Color(0xFFFFFFFF)));
      expect(AppTheme.chatBackground, equals(const Color(0xFFECE5DD)));
      expect(AppTheme.scaffoldBackground, equals(const Color(0xFFF7F8FA)));
      expect(AppTheme.seenBlue, equals(const Color(0xFF53BDEB)));
    });

    test('lightTheme configures Material 3 with WhatsApp styling', () {
      final theme = AppTheme.lightTheme;

      expect(theme.useMaterial3, isTrue);
      expect(theme.colorScheme.primary, equals(AppTheme.emeraldGreen));
      expect(theme.scaffoldBackgroundColor, equals(AppTheme.scaffoldBackground));
      expect(theme.appBarTheme.backgroundColor, equals(AppTheme.darkTeal));
      expect(theme.appBarTheme.foregroundColor, equals(Colors.white));
      expect(theme.floatingActionButtonTheme.backgroundColor, equals(AppTheme.brightGreen));
    });
  });
}
