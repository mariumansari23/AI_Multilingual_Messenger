import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/chat_translation_preferences.dart';

void main() {
  final testTime = DateTime(2026, 11, 14, 13, 0);

  group('ChatTranslationPreferences creation and serialization', () {
    test('createDefault initializes with user preferred language and enabled auto-translate', () {
      final prefs = ChatTranslationPreferences.createDefault(
        chatId: 'chat_123',
        userPreferredLanguage: 'ur',
      );

      expect(prefs.chatId, equals('chat_123'));
      expect(prefs.myTypingLanguage, equals('ur'));
      expect(prefs.incomingTargetLanguage, equals('ur'));
      expect(prefs.autoTranslateIncoming, isTrue);
      expect(prefs.showOriginalMessage, isTrue);
    });

    test('toMap and fromMap roundtrip preserves all preferences', () {
      final original = ChatTranslationPreferences(
        chatId: 'conv_abc',
        myTypingLanguage: 'en',
        incomingTargetLanguage: 'ar',
        autoTranslateIncoming: false,
        showOriginalMessage: false,
        updatedAt: testTime,
      );

      final map = original.toMap();
      expect(map['chatId'], equals('conv_abc'));
      expect(map['myTypingLanguage'], equals('en'));
      expect(map['incomingTargetLanguage'], equals('ar'));
      expect(map['autoTranslateIncoming'], isFalse);
      expect(map['showOriginalMessage'], isFalse);

      final reconstructed = ChatTranslationPreferences.fromMap(map, chatId: 'conv_abc');
      expect(reconstructed.chatId, equals(original.chatId));
      expect(reconstructed.myTypingLanguage, equals(original.myTypingLanguage));
      expect(reconstructed.incomingTargetLanguage, equals(original.incomingTargetLanguage));
      expect(reconstructed.autoTranslateIncoming, isFalse);
      expect(reconstructed.showOriginalMessage, isFalse);
    });

    test('copyWith updates specified settings only', () {
      final prefs = ChatTranslationPreferences.createDefault(
        chatId: 'conv_1',
        userPreferredLanguage: 'en',
      );

      final updated = prefs.copyWith(
        incomingTargetLanguage: 'es',
        autoTranslateIncoming: false,
      );

      expect(updated.chatId, equals('conv_1'));
      expect(updated.myTypingLanguage, equals('en'));
      expect(updated.incomingTargetLanguage, equals('es'));
      expect(updated.autoTranslateIncoming, isFalse);
      expect(updated.showOriginalMessage, isTrue);
    });

    test('equality and hashCode support structural value comparison', () {
      final p1 = ChatTranslationPreferences(
        chatId: 'c1',
        myTypingLanguage: 'en',
        incomingTargetLanguage: 'ur',
        updatedAt: testTime,
      );
      final p2 = ChatTranslationPreferences(
        chatId: 'c1',
        myTypingLanguage: 'en',
        incomingTargetLanguage: 'ur',
        updatedAt: testTime,
      );

      expect(p1, equals(p2));
      expect(p1.hashCode, equals(p2.hashCode));
    });

    test('fromMap handles missing and malformed field types safely', () {
      final malformed = <String, dynamic>{
        'chatId': '',
        'myTypingLanguage': 123,
        'incomingTargetLanguage': {'lang': 'ur'},
        'autoTranslateIncoming': 'not_bool',
        'showOriginalMessage': 0,
        'updatedAt': 'invalid-date',
      };

      final prefs = ChatTranslationPreferences.fromMap(
        malformed,
        chatId: 'chat_fallback',
      );
      expect(prefs.chatId, equals('chat_fallback'));
      expect(prefs.myTypingLanguage, equals('en'));
      expect(prefs.incomingTargetLanguage, equals('en'));
      expect(prefs.autoTranslateIncoming, isTrue);
      expect(prefs.showOriginalMessage, isTrue);
      expect(prefs.updatedAt, isA<DateTime>());
    });
  });
}
