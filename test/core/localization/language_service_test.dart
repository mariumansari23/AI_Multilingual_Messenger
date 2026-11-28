import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/core/localization/language_service.dart';
import 'package:ai_multilingual_messenger/core/localization/supported_languages.dart';

void main() {
  // A single const instance is sufficient — LanguageService has no mutable state.
  const service = LanguageService();

  // ─────────────────────────────────────────────────────────────────────────
  // isValidLanguageCode
  // ─────────────────────────────────────────────────────────────────────────
  group('isValidLanguageCode', () {
    test('returns true for a known lowercase code', () {
      expect(service.isValidLanguageCode('en'), isTrue);
    });

    test('returns true for another known code (Urdu)', () {
      expect(service.isValidLanguageCode('ur'), isTrue);
    });

    test('returns true for Arabic RTL code', () {
      expect(service.isValidLanguageCode('ar'), isTrue);
    });

    test('is case-insensitive — uppercase "EN" is valid', () {
      expect(service.isValidLanguageCode('EN'), isTrue);
    });

    test('is case-insensitive — mixed-case "Ar" is valid', () {
      expect(service.isValidLanguageCode('Ar'), isTrue);
    });

    test('returns false for null', () {
      expect(service.isValidLanguageCode(null), isFalse);
    });

    test('returns false for empty string', () {
      expect(service.isValidLanguageCode(''), isFalse);
    });

    test('returns false for whitespace-only string', () {
      expect(service.isValidLanguageCode('   '), isFalse);
    });

    test('returns false for an unsupported code', () {
      expect(service.isValidLanguageCode('invalid_code'), isFalse);
    });

    test('returns false for a fictional language code', () {
      expect(service.isValidLanguageCode('klingon'), isFalse);
    });

    test('returns false for a numeric string', () {
      expect(service.isValidLanguageCode('123'), isFalse);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // validateOrFallback
  // ─────────────────────────────────────────────────────────────────────────
  group('validateOrFallback', () {
    test('returns the correct language for a valid code', () {
      final result = service.validateOrFallback('ur');
      expect(result.code, equals('ur'));
      expect(result.englishName, equals('Urdu'));
    });

    test('is case-insensitive — "AR" returns Arabic', () {
      final result = service.validateOrFallback('AR');
      expect(result.code, equals('ar'));
    });

    test('Arabic result is marked RTL', () {
      final result = service.validateOrFallback('ar');
      expect(result.isRTL, isTrue);
    });

    test('falls back to English default for null', () {
      final result = service.validateOrFallback(null);
      expect(result.code, equals('en'));
    });

    test('falls back to English default for empty string', () {
      final result = service.validateOrFallback('');
      expect(result.code, equals('en'));
    });

    test('falls back to English default for whitespace-only string', () {
      final result = service.validateOrFallback('   ');
      expect(result.code, equals('en'));
    });

    test('falls back to English default for unsupported code', () {
      final result = service.validateOrFallback('klingon');
      expect(result.code, equals('en'));
    });

    test('fallback result is the same object as getDefaultLanguage()', () {
      // Both should reference the same English entry in SupportedLanguages.all.
      expect(
        service.validateOrFallback(null),
        same(service.getDefaultLanguage()),
      );
    });

    test('valid code returns the same object as found in SupportedLanguages.all', () {
      final fromService = service.validateOrFallback('fr');
      final fromRegistry = SupportedLanguages.findByCode('fr');
      expect(fromService, same(fromRegistry));
    });

    test('English result is marked LTR (not RTL)', () {
      final result = service.validateOrFallback('en');
      expect(result.isRTL, isFalse);
    });

    test('Persian fallback check — "fa" returns Persian, not default', () {
      final result = service.validateOrFallback('fa');
      expect(result.code, equals('fa'));
      expect(result.isRTL, isTrue);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // getDefaultLanguage
  // ─────────────────────────────────────────────────────────────────────────
  group('getDefaultLanguage', () {
    test('returns English', () {
      expect(service.getDefaultLanguage().code, equals('en'));
    });

    test('default language is the same instance as SupportedLanguages.defaultLanguage', () {
      expect(service.getDefaultLanguage(), same(SupportedLanguages.defaultLanguage));
    });

    test('default language is LTR', () {
      expect(service.getDefaultLanguage().isRTL, isFalse);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // getAllLanguages
  // ─────────────────────────────────────────────────────────────────────────
  group('getAllLanguages', () {
    test('returns exactly 59 languages', () {
      expect(service.getAllLanguages().length, equals(59));
    });

    test('list contains English', () {
      final codes = service.getAllLanguages().map((l) => l.code).toList();
      expect(codes, contains('en'));
    });

    test('list contains all 4 RTL languages', () {
      final rtlCodes = service
          .getAllLanguages()
          .where((l) => l.isRTL)
          .map((l) => l.code)
          .toSet();
      expect(rtlCodes, containsAll({'ar', 'ur', 'fa', 'he'}));
      expect(rtlCodes.length, equals(4));
    });

    test('all language codes are unique (no duplicates)', () {
      final codes = service.getAllLanguages().map((l) => l.code).toList();
      expect(codes.toSet().length, equals(codes.length));
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // getLanguageByCode
  // ─────────────────────────────────────────────────────────────────────────
  group('getLanguageByCode', () {
    test('returns null for null input', () {
      expect(service.getLanguageByCode(null), isNull);
    });

    test('returns null for empty string', () {
      expect(service.getLanguageByCode(''), isNull);
    });

    test('returns null for whitespace', () {
      expect(service.getLanguageByCode('  '), isNull);
    });

    test('returns null for unsupported code', () {
      expect(service.getLanguageByCode('xyz99'), isNull);
    });

    test('returns correct language for valid code', () {
      final lang = service.getLanguageByCode('fr');
      expect(lang, isNotNull);
      expect(lang!.code, equals('fr'));
      expect(lang.englishName, equals('French'));
    });

    test('is case-insensitive', () {
      final langLower = service.getLanguageByCode('zh');
      final langUpper = service.getLanguageByCode('ZH');
      expect(langLower, same(langUpper));
    });
  });
}
