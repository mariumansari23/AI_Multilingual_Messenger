import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/core/localization/supported_languages.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';

void main() {
  // Helper: grab a known non-English language for testing.
  final arabic = SupportedLanguages.findByCode('ar')!;
  final urdu = SupportedLanguages.findByCode('ur')!;
  final french = SupportedLanguages.findByCode('fr')!;
  final english = SupportedLanguages.defaultLanguage;

  // Factory so each test group gets a fresh provider instance.
  LanguageProvider makeProvider() => LanguageProvider();

  // ─────────────────────────────────────────────────────────────────────────
  // Initial state
  // ─────────────────────────────────────────────────────────────────────────
  group('Initial state', () {
    test('preferredLanguage defaults to English', () {
      expect(makeProvider().preferredLanguage.code, equals('en'));
    });

    test('sourceLanguage defaults to English', () {
      expect(makeProvider().sourceLanguage.code, equals('en'));
    });

    test('targetLanguage defaults to English', () {
      expect(makeProvider().targetLanguage.code, equals('en'));
    });

    test('textDirection defaults to LTR', () {
      expect(makeProvider().textDirection, equals(TextDirection.ltr));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setPreferredLanguage
  // ─────────────────────────────────────────────────────────────────────────
  group('setPreferredLanguage', () {
    test('updates preferredLanguage', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(arabic);
      expect(provider.preferredLanguage.code, equals('ar'));
    });

    test('textDirection becomes RTL when preferred language is Arabic', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(arabic);
      expect(provider.textDirection, equals(TextDirection.rtl));
    });

    test('textDirection returns to LTR when preferred language is set back to English', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(arabic);
      provider.setPreferredLanguage(english);
      expect(provider.textDirection, equals(TextDirection.ltr));
    });

    test('does not affect sourceLanguage or targetLanguage', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(arabic);
      expect(provider.sourceLanguage.code, equals('en'));
      expect(provider.targetLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setPreferredLanguage(french);
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setSourceLanguage
  // ─────────────────────────────────────────────────────────────────────────
  group('setSourceLanguage', () {
    test('updates sourceLanguage', () {
      final provider = makeProvider();
      provider.setSourceLanguage(french);
      expect(provider.sourceLanguage.code, equals('fr'));
    });

    test('does not affect preferredLanguage or targetLanguage', () {
      final provider = makeProvider();
      provider.setSourceLanguage(french);
      expect(provider.preferredLanguage.code, equals('en'));
      expect(provider.targetLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setSourceLanguage(urdu);
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setTargetLanguage
  // ─────────────────────────────────────────────────────────────────────────
  group('setTargetLanguage', () {
    test('updates targetLanguage', () {
      final provider = makeProvider();
      provider.setTargetLanguage(urdu);
      expect(provider.targetLanguage.code, equals('ur'));
    });

    test('does not affect preferredLanguage or sourceLanguage', () {
      final provider = makeProvider();
      provider.setTargetLanguage(urdu);
      expect(provider.preferredLanguage.code, equals('en'));
      expect(provider.sourceLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setTargetLanguage(arabic);
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // swapTranslationLanguages
  // ─────────────────────────────────────────────────────────────────────────
  group('swapTranslationLanguages', () {
    test('swaps source and target languages', () {
      final provider = makeProvider();
      provider.setSourceLanguage(french);
      provider.setTargetLanguage(urdu);
      provider.swapTranslationLanguages();
      expect(provider.sourceLanguage.code, equals('ur'));
      expect(provider.targetLanguage.code, equals('fr'));
    });

    test('swap is symmetric — swapping twice restores original order', () {
      final provider = makeProvider();
      provider.setSourceLanguage(french);
      provider.setTargetLanguage(urdu);
      provider.swapTranslationLanguages();
      provider.swapTranslationLanguages();
      expect(provider.sourceLanguage.code, equals('fr'));
      expect(provider.targetLanguage.code, equals('ur'));
    });

    test('does not affect preferredLanguage', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(arabic);
      provider.setSourceLanguage(french);
      provider.setTargetLanguage(urdu);
      provider.swapTranslationLanguages();
      expect(provider.preferredLanguage.code, equals('ar'));
    });

    test('fires notifyListeners exactly once', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.swapTranslationLanguages();
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setPreferredLanguageFromCode
  // ─────────────────────────────────────────────────────────────────────────
  group('setPreferredLanguageFromCode', () {
    test('valid code sets the correct language', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('ar');
      expect(provider.preferredLanguage.code, equals('ar'));
    });

    test('is case-insensitive', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('FR');
      expect(provider.preferredLanguage.code, equals('fr'));
    });

    test('null falls back to English', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('ar'); // change away from default
      provider.setPreferredLanguageFromCode(null);
      expect(provider.preferredLanguage.code, equals('en'));
    });

    test('empty string falls back to English', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('ar');
      provider.setPreferredLanguageFromCode('');
      expect(provider.preferredLanguage.code, equals('en'));
    });

    test('whitespace falls back to English', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('ar');
      provider.setPreferredLanguageFromCode('   ');
      expect(provider.preferredLanguage.code, equals('en'));
    });

    test('unsupported code falls back to English', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('ar');
      provider.setPreferredLanguageFromCode('klingon');
      expect(provider.preferredLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setPreferredLanguageFromCode('ur');
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setSourceLanguageFromCode
  // ─────────────────────────────────────────────────────────────────────────
  group('setSourceLanguageFromCode', () {
    test('valid code sets sourceLanguage', () {
      final provider = makeProvider();
      provider.setSourceLanguageFromCode('ur');
      expect(provider.sourceLanguage.code, equals('ur'));
    });

    test('null falls back to English', () {
      final provider = makeProvider();
      provider.setSourceLanguageFromCode('ur');
      provider.setSourceLanguageFromCode(null);
      expect(provider.sourceLanguage.code, equals('en'));
    });

    test('invalid code falls back to English', () {
      final provider = makeProvider();
      provider.setSourceLanguageFromCode('xyz99');
      expect(provider.sourceLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setSourceLanguageFromCode('fr');
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // setTargetLanguageFromCode
  // ─────────────────────────────────────────────────────────────────────────
  group('setTargetLanguageFromCode', () {
    test('valid code sets targetLanguage', () {
      final provider = makeProvider();
      provider.setTargetLanguageFromCode('fa');
      expect(provider.targetLanguage.code, equals('fa'));
    });

    test('null falls back to English', () {
      final provider = makeProvider();
      provider.setTargetLanguageFromCode('fa');
      provider.setTargetLanguageFromCode(null);
      expect(provider.targetLanguage.code, equals('en'));
    });

    test('invalid code falls back to English', () {
      final provider = makeProvider();
      provider.setTargetLanguageFromCode('nope');
      expect(provider.targetLanguage.code, equals('en'));
    });

    test('fires notifyListeners', () {
      final provider = makeProvider();
      var callCount = 0;
      provider.addListener(() => callCount++);
      provider.setTargetLanguageFromCode('ar');
      expect(callCount, equals(1));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // textDirection derived state
  // ─────────────────────────────────────────────────────────────────────────
  group('textDirection derived from preferredLanguage', () {
    test('LTR for French', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(french);
      expect(provider.textDirection, equals(TextDirection.ltr));
    });

    test('RTL for Urdu', () {
      final provider = makeProvider();
      provider.setPreferredLanguage(urdu);
      expect(provider.textDirection, equals(TextDirection.rtl));
    });

    test('RTL for Persian (fa)', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('fa');
      expect(provider.textDirection, equals(TextDirection.rtl));
    });

    test('RTL for Hebrew (he)', () {
      final provider = makeProvider();
      provider.setPreferredLanguageFromCode('he');
      expect(provider.textDirection, equals(TextDirection.rtl));
    });

    test('sourceLanguage being RTL does NOT change textDirection', () {
      // textDirection only tracks preferredLanguage, not source/target.
      final provider = makeProvider();
      provider.setSourceLanguage(arabic);
      expect(provider.textDirection, equals(TextDirection.ltr));
    });
  });
}
