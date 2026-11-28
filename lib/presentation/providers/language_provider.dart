import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../core/localization/language_service.dart';
import '../../core/localization/supported_languages.dart';
import '../../core/localization/text_direction_helper.dart';

/// Manages all reactive language state for the AI Multilingual Messenger.
///
/// Holds three independent language selections:
/// - [preferredLanguage] — the user's chosen app UI language.
/// - [sourceLanguage]   — the language the user writes messages in.
/// - [targetLanguage]   — the language messages are translated into.
///
/// Text directionality ([textDirection]) is derived automatically from
/// [preferredLanguage] via [TextDirectionHelper] — no manual RTL tracking needed.
///
/// All safe-from-code setters delegate validation to [LanguageService.validateOrFallback],
/// so invalid, null, or empty language codes silently fall back to English.
///
/// Usage (read):
/// ```dart
/// final lang = context.watch<LanguageProvider>();
/// print(lang.preferredLanguage.englishName);
/// print(lang.textDirection);
/// ```
///
/// Usage (write):
/// ```dart
/// context.read<LanguageProvider>().setSourceLanguage(selectedLanguage);
/// context.read<LanguageProvider>().swapTranslationLanguages();
/// ```
class LanguageProvider extends ChangeNotifier {
  // ── Private service (stateless — safe to keep as a field) ─────────────────
  final _languageService = const LanguageService();

  // ── Private state ──────────────────────────────────────────────────────────
  AppLanguage _preferredLanguage = SupportedLanguages.defaultLanguage;
  AppLanguage _sourceLanguage = SupportedLanguages.defaultLanguage;
  AppLanguage _targetLanguage = SupportedLanguages.defaultLanguage;
  bool _autoTranslateIncoming = true;

  // ── Public read-only getters ───────────────────────────────────────────────

  /// The user's selected app UI language (e.g. for future localized strings).
  AppLanguage get preferredLanguage => _preferredLanguage;

  /// The language the user writes/speaks messages in.
  AppLanguage get sourceLanguage => _sourceLanguage;

  /// The language incoming messages are translated into for reading.
  AppLanguage get targetLanguage => _targetLanguage;

  /// Whether incoming foreign-language messages should be automatically translated.
  bool get autoTranslateIncoming => _autoTranslateIncoming;

  /// The text direction (LTR or RTL) derived from [preferredLanguage].
  ///
  /// Automatically returns [TextDirection.rtl] for Arabic, Urdu, Persian, and
  /// Hebrew; [TextDirection.ltr] for all other languages.
  TextDirection get textDirection =>
      TextDirectionHelper.getDirection(_preferredLanguage.code);

  // ── Direct setters (accept an [AppLanguage] object) ───────────────────────

  /// Sets the preferred app UI language and notifies listeners.
  void setPreferredLanguage(AppLanguage language) {
    _preferredLanguage = language;
    notifyListeners();
  }

  /// Sets the message source language and notifies listeners.
  void setSourceLanguage(AppLanguage language) {
    _sourceLanguage = language;
    notifyListeners();
  }

  /// Sets the message target (translation) language and notifies listeners.
  void setTargetLanguage(AppLanguage language) {
    _targetLanguage = language;
    notifyListeners();
  }

  // ── Code-based setters (safe entry points for external/persisted codes) ────

  /// Sets the preferred language from a raw language [code] string.
  ///
  /// Uses [LanguageService.validateOrFallback] internally, so null, empty,
  /// whitespace, or unsupported codes fall back silently to English.
  void setPreferredLanguageFromCode(String? code) {
    _preferredLanguage = _languageService.validateOrFallback(code);
    notifyListeners();
  }

  /// Sets the source language from a raw language [code] string.
  ///
  /// Falls back to English for null, empty, or unsupported codes.
  void setSourceLanguageFromCode(String? code) {
    _sourceLanguage = _languageService.validateOrFallback(code);
    notifyListeners();
  }

  /// Sets the target language from a raw language [code] string.
  ///
  /// Falls back to English for null, empty, or unsupported codes.
  void setTargetLanguageFromCode(String? code) {
    _targetLanguage = _languageService.validateOrFallback(code);
    notifyListeners();
  }

  // ── Swap helper ────────────────────────────────────────────────────────────

  /// Swaps [sourceLanguage] and [targetLanguage] in a single update.
  ///
  /// [preferredLanguage] is not affected.
  void swapTranslationLanguages() {
    final temp = _sourceLanguage;
    _sourceLanguage = _targetLanguage;
    _targetLanguage = temp;
    notifyListeners();
  }

  /// Sets whether incoming messages are automatically translated and notifies listeners.
  void setAutoTranslateIncoming(bool enabled) {
    if (_autoTranslateIncoming == enabled) return;
    _autoTranslateIncoming = enabled;
    notifyListeners();
  }

  /// Atomically applies per-conversation typing, incoming target, and
  /// auto-translation preferences.
  void applyConversationPreferences({
    required String typingLanguageCode,
    required String incomingTargetLanguageCode,
    required bool autoTranslateIncoming,
  }) {
    _sourceLanguage = _languageService.validateOrFallback(typingLanguageCode);
    _targetLanguage =
        _languageService.validateOrFallback(incomingTargetLanguageCode);
    _autoTranslateIncoming = autoTranslateIncoming;
    notifyListeners();
  }
}
