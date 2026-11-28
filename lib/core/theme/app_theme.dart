import 'package:material_ui/material_ui.dart';

/// WhatsApp-inspired design system color palette and theme definitions
/// for the AI Multilingual Messenger.
class AppTheme {
  AppTheme._();

  // ── Primary & Accent Colors ───────────────────────────────────────────────
  /// Classic WhatsApp dark teal header color used for AppBars and top bars.
  static const Color darkTeal = Color(0xFF075E54);

  /// Vibrant emerald green for primary buttons, highlights, and icons.
  static const Color emeraldGreen = Color(0xFF128C7E);

  /// WhatsApp signature bright light green for floating action buttons and active badges.
  static const Color brightGreen = Color(0xFF25D366);

  /// Soft light green tint used for outgoing (sent) message bubbles.
  static const Color outgoingBubbleGreen = Color(0xFFDCF8C6);

  /// Pure white for incoming (received) message bubbles and card surfaces.
  static const Color incomingBubbleWhite = Color(0xFFFFFFFF);

  /// Classic WhatsApp warm chat wallpaper neutral background.
  static const Color chatBackground = Color(0xFFECE5DD);

  /// Clean, light-grey background for app scaffolding and list views.
  static const Color scaffoldBackground = Color(0xFFF7F8FA);

  // ── Neutral & Text Colors ─────────────────────────────────────────────────
  /// High-contrast primary text color for message bodies and titles.
  static const Color textPrimary = Color(0xFF111B21);

  /// Secondary muted text color for timestamps, status subtitles, and snippets.
  static const Color textSecondary = Color(0xFF667781);

  /// Subtle light-grey divider line color between list items.
  static const Color dividerColor = Color(0xFFE9EDEF);

  /// Checkmark status blue for seen / read receipts.
  static const Color seenBlue = Color(0xFF53BDEB);

  // ── ThemeData ─────────────────────────────────────────────────────────────
  /// Production Light ThemeData configured with WhatsApp-style visual hierarchy.
  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.light(
      primary: emeraldGreen,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFD0F2E8),
      onPrimaryContainer: const Color(0xFF00382E),
      secondary: brightGreen,
      onSecondary: Colors.white,
      surface: Colors.white,
      onSurface: textPrimary,
      surfaceContainerHighest: const Color(0xFFF0F2F5),
      onSurfaceVariant: textSecondary,
      outline: const Color(0xFF8696A0),
      outlineVariant: dividerColor,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: darkTeal,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: Colors.white),
        actionsIconTheme: IconThemeData(color: Colors.white),
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: brightGreen,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: CircleBorder(),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: emeraldGreen,
          foregroundColor: Colors.white,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: dividerColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: dividerColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: const BorderSide(color: emeraldGreen, width: 1.5),
        ),
        hintStyle: const TextStyle(
          color: textSecondary,
          fontSize: 14,
        ),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0.5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: dividerColor, width: 0.5),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: dividerColor,
        thickness: 0.8,
        space: 1,
      ),
    );
  }
}
