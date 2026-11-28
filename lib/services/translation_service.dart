import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../core/localization/supported_languages.dart';

/// Exception thrown when a translation operation or model download fails.
class TranslationException implements Exception {
  final String message;
  final dynamic cause;

  const TranslationException(this.message, [this.cause]);

  @override
  String toString() => 'TranslationException: $message${cause != null ? ' (Cause: $cause)' : ''}';
}

/// Abstract contract for the underlying translation execution engine.
///
/// Enables seamless swapping between production Google ML Kit on-device services
/// and deterministic test doubles for unit and widget testing without native platform channels.
abstract class TranslationEngine {
  /// Checks whether the offline language pack for [language] is downloaded on the device.
  Future<bool> isModelDownloaded(TranslateLanguage language);

  /// Downloads the offline language pack for [language] (~30 MB).
  Future<bool> downloadModel(TranslateLanguage language, {bool isWifiRequired = false});

  /// Deletes the offline language pack for [language] to free device storage.
  Future<bool> deleteModel(TranslateLanguage language);

  /// Translates [text] from [sourceLanguage] into [targetLanguage] on-device.
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  });
}

/// Production implementation of [TranslationEngine] backed by native Google ML Kit.
class MlKitTranslationEngine implements TranslationEngine {
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  @override
  Future<bool> isModelDownloaded(TranslateLanguage language) async {
    return _modelManager.isModelDownloaded(language.bcpCode);
  }

  @override
  Future<bool> downloadModel(
    TranslateLanguage language, {
    bool isWifiRequired = false,
  }) async {
    return _modelManager.downloadModel(
      language.bcpCode,
      isWifiRequired: isWifiRequired,
    );
  }

  @override
  Future<bool> deleteModel(TranslateLanguage language) async {
    return _modelManager.deleteModel(language.bcpCode);
  }

  @override
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  }) async {
    final translator = OnDeviceTranslator(
      sourceLanguage: sourceLanguage,
      targetLanguage: targetLanguage,
    );
    try {
      return await translator.translateText(text);
    } finally {
      // Always close translator to release native C++ memory on Android
      await translator.close();
    }
  }
}

/// Central translation service managing on-device translation, model pack
/// availability, English-pivot verification, and bounded in-memory LRU
/// translation caching.
class TranslationService {
  /// Default maximum number of translation entries held in memory.
  static const int defaultMaxCacheSize = 500;

  final TranslationEngine _engine;
  final int maxCacheSize;
  final Map<String, String> _cache = {};
  final Map<String, Future<bool>> _inFlightDownloads = {};
  int _cacheGeneration = 0;

  TranslationService({
    TranslationEngine? engine,
    this.maxCacheSize = defaultMaxCacheSize,
  }) : _engine = engine ?? MlKitTranslationEngine();

  /// Generates a unique cache key for memoization.
  String _cacheKey(String text, String source, String target) =>
      '$source->$target:${text.trim()}';

  /// Number of cached translations currently in memory.
  int get cacheSize => _cache.length;

  /// Clears the in-memory translation cache and invalidates any in-flight
  /// translation writes from before this clear.
  void clearCache() {
    _cacheGeneration++;
    _cache.clear();
  }

  /// Inserts [value] for [key] using LRU eviction when [maxCacheSize] is reached.
  void _putInCache(String key, String value) {
    if (maxCacheSize <= 0) return;
    _cache.remove(key);
    while (_cache.length >= maxCacheSize) {
      _cache.remove(_cache.keys.first);
    }
    _cache[key] = value;
  }

  /// Checks if the language pack for [languageCode] is downloaded on the device.
  Future<bool> isModelDownloaded(String languageCode) async {
    final lang = SupportedLanguages.findByCode(languageCode);
    if (lang == null) {
      throw TranslationException('Unsupported language code: $languageCode');
    }
    return _engine.isModelDownloaded(lang.mlKitLanguage);
  }

  Future<bool> _downloadModelInternal(
    AppLanguage lang, {
    bool isWifiRequired = false,
  }) async {
    final existing = _inFlightDownloads[lang.code];
    if (existing != null) {
      return await existing;
    }

    final future = _engine.downloadModel(
      lang.mlKitLanguage,
      isWifiRequired: isWifiRequired,
    );
    _inFlightDownloads[lang.code] = future;

    try {
      return await future;
    } finally {
      if (identical(_inFlightDownloads[lang.code], future)) {
        _inFlightDownloads.remove(lang.code);
      }
    }
  }

  Future<void> _ensureModelAvailable(AppLanguage lang) async {
    final isDownloaded = await _engine.isModelDownloaded(lang.mlKitLanguage);
    if (isDownloaded) return;

    final downloaded = await _downloadModelInternal(lang);
    if (!downloaded) {
      throw TranslationException(
        'Failed to download translation model for ${lang.englishName}',
      );
    }
  }

  /// Downloads the language pack for [languageCode] (~30 MB).
  Future<bool> downloadModel(
    String languageCode, {
    bool isWifiRequired = false,
  }) async {
    final lang = SupportedLanguages.findByCode(languageCode);
    if (lang == null) {
      throw TranslationException('Unsupported language code: $languageCode');
    }
    try {
      return await _downloadModelInternal(
        lang,
        isWifiRequired: isWifiRequired,
      );
    } catch (e) {
      if (e is TranslationException) rethrow;
      throw TranslationException(
        'Failed to download model for language: ${lang.englishName}',
        e,
      );
    }
  }

  /// Deletes the language pack for [languageCode] to reclaim device storage.
  Future<bool> deleteModel(String languageCode) async {
    final lang = SupportedLanguages.findByCode(languageCode);
    if (lang == null) {
      throw TranslationException('Unsupported language code: $languageCode');
    }
    return _engine.deleteModel(lang.mlKitLanguage);
  }

  /// Translates [text] from [sourceLanguageCode] into [targetLanguageCode].
  ///
  /// - Returns [text] unchanged if empty, whitespace, or if source equals target.
  /// - Reuses cached translation if available.
  /// - Automatically ensures target (and source for non-English pivot) models are downloaded.
  /// - Throws [TranslationException] on invalid languages or translation failure.
  Future<String> translateText({
    required String text,
    required String sourceLanguageCode,
    required String targetLanguageCode,
  }) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      return text;
    }

    final cleanSource = sourceLanguageCode.trim().toLowerCase();
    final cleanTarget = targetLanguageCode.trim().toLowerCase();

    // No-op if source and target are the same language
    if (cleanSource == cleanTarget) {
      return text;
    }

    // Lookup languages in existing registry
    final sourceLang = SupportedLanguages.findByCode(cleanSource);
    if (sourceLang == null) {
      throw TranslationException('Unsupported source language code: $sourceLanguageCode');
    }

    final targetLang = SupportedLanguages.findByCode(cleanTarget);
    if (targetLang == null) {
      throw TranslationException('Unsupported target language code: $targetLanguageCode');
    }

    // Check memoization cache (promote entry to most-recently-used on hit)
    final key = _cacheKey(trimmedText, cleanSource, cleanTarget);
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return cached;
    }

    final generationAtStart = _cacheGeneration;

    try {
      // Ensure target model is downloaded and confirmed available
      await _ensureModelAvailable(targetLang);

      // If source language is non-English, ML Kit uses an English pivot,
      // so source model must also be confirmed downloaded
      if (cleanSource != 'en') {
        await _ensureModelAvailable(sourceLang);
      }

      // Execute on-device translation
      final result = await _engine.translateText(
        text: trimmedText,
        sourceLanguage: sourceLang.mlKitLanguage,
        targetLanguage: targetLang.mlKitLanguage,
      );

      // Store in bounded LRU cache only if cache was not cleared mid-flight
      if (_cacheGeneration == generationAtStart) {
        _putInCache(key, result);
      }
      return result;
    } catch (e) {
      if (e is TranslationException) rethrow;
      throw TranslationException(
        'Translation failed from ${sourceLang.englishName} to ${targetLang.englishName}',
        e,
      );
    }
  }
}
