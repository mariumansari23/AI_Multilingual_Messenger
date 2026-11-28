import 'dart:ui';

import 'supported_languages.dart';

/// Helper utility for determining text directionality (RTL vs LTR)
/// based on the centralized [SupportedLanguages] registry.
class TextDirectionHelper {
  TextDirectionHelper._();

  /// Returns [TextDirection.rtl] if the given [languageCode] corresponds to an
  /// RTL language in [SupportedLanguages]; otherwise returns [TextDirection.ltr].
  ///
  /// Safe against null, empty, or unlisted language codes (defaults to LTR).
  static TextDirection getDirection(String? languageCode) {
    if (languageCode == null || languageCode.trim().isEmpty) {
      return TextDirection.ltr;
    }
    return SupportedLanguages.isRTL(languageCode)
        ? TextDirection.rtl
        : TextDirection.ltr;
  }

  /// Returns `true` if the given [languageCode] represents a Right-To-Left script.
  static bool isRTL(String? languageCode) {
    if (languageCode == null || languageCode.trim().isEmpty) {
      return false;
    }
    return SupportedLanguages.isRTL(languageCode);
  }
}
