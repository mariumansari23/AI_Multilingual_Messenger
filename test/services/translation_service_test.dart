import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'package:ai_multilingual_messenger/core/localization/text_direction_helper.dart';
import 'package:ai_multilingual_messenger/services/translation_service.dart';

/// Test double simulating Google ML Kit on-device translation without native platform channels.
class MockTranslationEngine implements TranslationEngine {
  final Set<TranslateLanguage> downloadedModels = {TranslateLanguage.english};
  int translationCallCount = 0;
  int downloadCallCount = 0;
  bool shouldFailDownload = false;
  bool shouldReturnFalseOnDownload = false;
  final Set<TranslateLanguage> languagesReturningFalseOnDownload = {};
  bool shouldFailTranslation = false;
  Completer<bool>? nextDownloadGate;
  Completer<String>? nextTranslationGate;

  final Map<String, String> dictionary = {
    'en->ur:Hello': 'ہیلو',
    'en->ar:Good morning': 'صباح الخير',
    'ur->en:آپ کیسے ہیں؟': 'How are you?',
    'ar->en:مرحباً': 'Hello',
    'ar->ur:مرحباً': 'ہیلو', // English pivot pair
  };

  @override
  Future<bool> isModelDownloaded(TranslateLanguage language) async {
    return downloadedModels.contains(language);
  }

  @override
  Future<bool> downloadModel(
    TranslateLanguage language, {
    bool isWifiRequired = false,
  }) async {
    downloadCallCount++;
    if (nextDownloadGate != null) {
      final gate = nextDownloadGate!;
      nextDownloadGate = null;
      return await gate.future;
    }
    if (shouldFailDownload) {
      throw Exception('Network timeout downloading model');
    }
    if (shouldReturnFalseOnDownload ||
        languagesReturningFalseOnDownload.contains(language)) {
      return false;
    }
    downloadedModels.add(language);
    return true;
  }

  @override
  Future<bool> deleteModel(TranslateLanguage language) async {
    downloadedModels.remove(language);
    return true;
  }

  @override
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  }) async {
    translationCallCount++;
    if (nextTranslationGate != null) {
      final gate = nextTranslationGate!;
      nextTranslationGate = null;
      return await gate.future;
    }
    if (shouldFailTranslation) {
      throw Exception('Translation inference error');
    }

    final key = '${sourceLanguage.bcpCode}->${targetLanguage.bcpCode}:$text';
    if (dictionary.containsKey(key)) {
      return dictionary[key]!;
    }
    // Default fallback echo for unmapped test inputs
    return '[Translated ($key)]';
  }
}

void main() {
  late MockTranslationEngine mockEngine;
  late TranslationService service;

  setUp(() {
    mockEngine = MockTranslationEngine();
    service = TranslationService(engine: mockEngine);
  });

  group('Core Translation Functionality', () {
    test('translates English to Urdu and checks RTL direction', () async {
      const original = 'Hello';
      final translated = await service.translateText(
        text: original,
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );

      // Verifies translation result
      expect(translated, equals('ہیلو'));
      // Verifies original text is unchanged
      expect(original, equals('Hello'));
      // Verifies target script direction is RTL
      expect(TextDirectionHelper.isRTL('ur'), isTrue);
      // Verifies Urdu model was auto-downloaded
      expect(mockEngine.downloadedModels.contains(TranslateLanguage.urdu), isTrue);
      expect(mockEngine.translationCallCount, equals(1));
    });

    test('translates English to Arabic and checks RTL direction', () async {
      const original = 'Good morning';
      final translated = await service.translateText(
        text: original,
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ar',
      );

      expect(translated, equals('صباح الخير'));
      expect(original, equals('Good morning'));
      expect(TextDirectionHelper.isRTL('ar'), isTrue);
      expect(mockEngine.downloadedModels.contains(TranslateLanguage.arabic), isTrue);
    });

    test('translates non-English to non-English with English pivot (Arabic to Urdu)', () async {
      final translated = await service.translateText(
        text: 'مرحباً',
        sourceLanguageCode: 'ar',
        targetLanguageCode: 'ur',
      );

      expect(translated, equals('ہیلو'));
      // Both source and target models must be verified/downloaded
      expect(mockEngine.downloadedModels.contains(TranslateLanguage.arabic), isTrue);
      expect(mockEngine.downloadedModels.contains(TranslateLanguage.urdu), isTrue);
    });
  });

  group('Optimization, Caching, and No-Op Guards', () {
    test('avoids repeated translation via memoization cache', () async {
      // First translation invocation
      final first = await service.translateText(
        text: 'Hello',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(first, equals('ہیلو'));
      expect(mockEngine.translationCallCount, equals(1));
      expect(service.cacheSize, equals(1));

      // Second identical translation invocation
      final second = await service.translateText(
        text: 'Hello',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(second, equals('ہیلو'));
      // Call count should STILL be 1 because it was served from cache
      expect(mockEngine.translationCallCount, equals(1));
    });

    test('returns original text on same source and target language (no-op)', () async {
      final result = await service.translateText(
        text: 'Same language test',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'en',
      );

      expect(result, equals('Same language test'));
      expect(mockEngine.translationCallCount, equals(0));
    });

    test('returns empty string when input text is empty or whitespace', () async {
      final emptyResult = await service.translateText(
        text: '',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(emptyResult, equals(''));

      final whitespaceResult = await service.translateText(
        text: '   ',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(whitespaceResult, equals('   '));

      expect(mockEngine.translationCallCount, equals(0));
    });
  });

  group('Error and Edge Case Handling', () {
    test('throws TranslationException for unsupported language codes', () async {
      expect(
        () => service.translateText(
          text: 'Test',
          sourceLanguageCode: 'klingon',
          targetLanguageCode: 'en',
        ),
        throwsA(isA<TranslationException>()),
      );

      expect(
        () => service.translateText(
          text: 'Test',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'invalid_code',
        ),
        throwsA(isA<TranslationException>()),
      );
    });

    test('handles model download failures safely without attempting translation', () async {
      mockEngine.shouldFailDownload = true;

      await expectLater(
        () => service.translateText(
          text: 'Hello',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'ur',
        ),
        throwsA(isA<TranslationException>()),
      );
      expect(mockEngine.translationCallCount, equals(0));
      expect(service.cacheSize, equals(0));
    });

    test('throws TranslationException and aborts translation when target downloadModel returns false', () async {
      mockEngine.shouldReturnFalseOnDownload = true;

      await expectLater(
        () => service.translateText(
          text: 'Hello',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'ur',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.message,
            'message',
            contains('Urdu'),
          ),
        ),
      );

      expect(mockEngine.downloadCallCount, equals(1));
      expect(mockEngine.translationCallCount, equals(0));
      expect(mockEngine.downloadedModels.contains(TranslateLanguage.urdu), isFalse);
      expect(service.cacheSize, equals(0));

      // Subsequent retry succeeds when downloadModel returns true
      mockEngine.shouldReturnFalseOnDownload = false;
      final translated = await service.translateText(
        text: 'Hello',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(translated, equals('ہیلو'));
      expect(mockEngine.translationCallCount, equals(1));
      expect(service.cacheSize, equals(1));
    });

    test('throws TranslationException and aborts translation when non-English source downloadModel returns false', () async {
      mockEngine.languagesReturningFalseOnDownload.add(TranslateLanguage.arabic);

      await expectLater(
        () => service.translateText(
          text: 'مرحباً',
          sourceLanguageCode: 'ar',
          targetLanguageCode: 'ur',
        ),
        throwsA(
          isA<TranslationException>().having(
            (e) => e.message,
            'message',
            contains('Arabic'),
          ),
        ),
      );

      expect(mockEngine.translationCallCount, equals(0));
      expect(service.cacheSize, equals(0));
    });

    test('deduplicates concurrent model downloads for the same language and handles false return safely', () async {
      final gate = Completer<bool>();
      mockEngine.nextDownloadGate = gate;

      final first = service.translateText(
        text: 'Hello',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      final second = service.translateText(
        text: 'Good morning',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );

      await Future<void>.delayed(Duration.zero);
      expect(mockEngine.downloadCallCount, equals(1));

      gate.complete(false);

      await expectLater(first, throwsA(isA<TranslationException>()));
      await expectLater(second, throwsA(isA<TranslationException>()));
      expect(mockEngine.translationCallCount, equals(0));
      expect(service.cacheSize, equals(0));

      // Subsequent concurrent calls succeed with a single download
      final gateSuccess = Completer<bool>();
      mockEngine.nextDownloadGate = gateSuccess;

      final retry1 = service.translateText(
        text: 'Hello',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      final retry2 = service.translateText(
        text: 'Good morning',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );

      await Future<void>.delayed(Duration.zero);
      expect(mockEngine.downloadCallCount, equals(2));

      gateSuccess.complete(true);
      expect(await retry1, equals('ہیلو'));
      expect(await retry2, equals('[Translated (en->ur:Good morning)]'));
      expect(mockEngine.translationCallCount, equals(2));
    });

    test('handles translation engine runtime failures safely', () async {
      mockEngine.shouldFailTranslation = true;

      expect(
        () => service.translateText(
          text: 'Hello',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'ur',
        ),
        throwsA(isA<TranslationException>()),
      );
    });
  });

  group('Model Management Operations', () {
    test('checks model download status', () async {
      expect(await service.isModelDownloaded('en'), isTrue);
      expect(await service.isModelDownloaded('ur'), isFalse);
    });

    test('downloads and deletes model pack', () async {
      expect(await service.isModelDownloaded('ur'), isFalse);

      await service.downloadModel('ur');
      expect(await service.isModelDownloaded('ur'), isTrue);

      await service.deleteModel('ur');
      expect(await service.isModelDownloaded('ur'), isFalse);
    });
  });

  group('Bounded LRU Cache & Session Cleanup (Low #12)', () {
    test('defaultMaxCacheSize is bounded to 500 entries', () {
      expect(service.maxCacheSize, equals(500));
      expect(TranslationService.defaultMaxCacheSize, equals(500));
    });

    test('enforces maxCacheSize capacity limit', () async {
      final bounded = TranslationService(engine: mockEngine, maxCacheSize: 3);

      await bounded.translateText(
          text: 'One', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      await bounded.translateText(
          text: 'Two', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      await bounded.translateText(
          text: 'Three', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(bounded.cacheSize, equals(3));

      await bounded.translateText(
          text: 'Four', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(bounded.cacheSize, equals(3));
      expect(mockEngine.translationCallCount, equals(4));
    });

    test('evicts least-recently-used entry and promotes cache hits', () async {
      final bounded = TranslationService(engine: mockEngine, maxCacheSize: 2);

      await bounded.translateText(
          text: 'First', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      await bounded.translateText(
          text: 'Second', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(mockEngine.translationCallCount, equals(2));

      // Access 'First' again -> cache hit, promotes 'First' to MRU; 'Second' becomes LRU
      await bounded.translateText(
          text: 'First', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(mockEngine.translationCallCount, equals(2));

      // Insert 'Third' -> must evict 'Second' (LRU), keeping 'First'
      await bounded.translateText(
          text: 'Third', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(bounded.cacheSize, equals(2));
      expect(mockEngine.translationCallCount, equals(3));

      // 'First' is still cached (no new engine call)
      await bounded.translateText(
          text: 'First', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(mockEngine.translationCallCount, equals(3));

      // 'Second' was evicted, so translating it again invokes the engine
      await bounded.translateText(
          text: 'Second', sourceLanguageCode: 'en', targetLanguageCode: 'ur');
      expect(mockEngine.translationCallCount, equals(4));
      expect(bounded.cacheSize, equals(2));
    });

    test('clearCache empties cache and prevents stale in-flight cache writes',
        () async {
      final gate = Completer<String>();
      mockEngine.nextTranslationGate = gate;

      // Start an in-flight translation before clearCache()
      final inFlightFuture = service.translateText(
        text: 'Stale message',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      await Future<void>.delayed(Duration.zero);

      // Clear cache (simulating logout) while translation is in-flight
      service.clearCache();
      expect(service.cacheSize, equals(0));

      // Complete the in-flight translation
      gate.complete('پرانا پیغام');
      final result = await inFlightFuture;

      // In-flight caller still receives the result safely without error,
      // but it must NOT be written into the new session's cache.
      expect(result, equals('پرانا پیغام'));
      expect(service.cacheSize, equals(0));

      // Subsequent translation in the new session must call the engine fresh
      await service.translateText(
        text: 'Stale message',
        sourceLanguageCode: 'en',
        targetLanguageCode: 'ur',
      );
      expect(mockEngine.translationCallCount, equals(2));
      expect(service.cacheSize, equals(1));
    });
  });
}
