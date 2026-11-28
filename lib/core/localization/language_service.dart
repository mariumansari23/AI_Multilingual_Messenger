import 'supported_languages.dart';

/// Service providing access to language metadata and search operations,
/// delegating directly to the centralized [SupportedLanguages] registry.
class LanguageService {
  const LanguageService();

  /// Retrieves an [AppLanguage] by its language [code] (e.g. 'en', 'ur', 'ar').
  ///
  /// Returns `null` if [code] is null, empty, or not found in the registry.
  AppLanguage? getLanguageByCode(String? code) {
    if (code == null || code.trim().isEmpty) {
      return null;
    }
    return SupportedLanguages.findByCode(code);
  }

  /// Searches supported languages by matching [query] against English names,
  /// native script names, or language codes.
  List<AppLanguage> searchLanguages(String query) {
    return SupportedLanguages.search(query);
  }

  /// Returns the default fallback language (English) from [SupportedLanguages].
  AppLanguage getDefaultLanguage() {
    return SupportedLanguages.defaultLanguage;
  }

  /// Returns all supported languages from the [SupportedLanguages] registry.
  List<AppLanguage> getAllLanguages() {
    return SupportedLanguages.all;
  }

  /// Checks whether the given language [code] exists in the [SupportedLanguages] registry.
  ///
  /// Returns `false` if [code] is null, empty, whitespace, or unsupported.
  bool isValidLanguageCode(String? code) {
    return getLanguageByCode(code) != null;
  }

  /// Validates the given language [code] and returns the matching [AppLanguage].
  ///
  /// If [code] is null, empty, whitespace, or unsupported, safely falls back
  /// to [getDefaultLanguage] (English).
  AppLanguage validateOrFallback(String? code) {
    return getLanguageByCode(code) ?? getDefaultLanguage();
  }

  /// Returns a human-readable language name (e.g. 'Urdu', 'Chinese', 'Albanian')
  /// for [code], falling back to the uppercase code or 'Unknown' if unrecognized.
  String getReadableName(String? code) {
    final lang = getLanguageByCode(code);
    if (lang != null) return lang.englishName;
    final clean = code?.trim() ?? '';
    return clean.isEmpty ? 'Unknown' : clean.toUpperCase();
  }
}
