import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/services/translation_service.dart';

class _TestTranslationEngine implements TranslationEngine {
  int callCount = 0;

  @override
  Future<bool> isModelDownloaded(TranslateLanguage language) async => true;

  @override
  Future<bool> downloadModel(TranslateLanguage language, {bool isWifiRequired = false}) async => true;

  @override
  Future<bool> deleteModel(TranslateLanguage language) async => true;

  @override
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  }) async {
    callCount++;
    if (sourceLanguage == TranslateLanguage.english && targetLanguage == TranslateLanguage.urdu) {
      return 'ہیلو';
    }
    if (sourceLanguage == TranslateLanguage.urdu && targetLanguage == TranslateLanguage.english) {
      return 'How are you?';
    }
    if (sourceLanguage == TranslateLanguage.arabic && targetLanguage == TranslateLanguage.english) {
      return 'Welcome';
    }
    return '[Translated $text]';
  }
}

void main() {
  group('ChatProvider initialization and samples', () {
    test('initializes with 3 sample multilingual received messages', () {
      final provider = ChatProvider(populateSamples: true);
      expect(provider.messageCount, equals(3));
      expect(provider.isEmpty, isFalse);

      final msg1 = provider.messages[0];
      expect(msg1.originalLanguage, equals('en'));
      expect(msg1.originalTextDirection, equals(TextDirection.ltr));
      expect(msg1.isMe(provider.currentUserId), isFalse);

      final msg2 = provider.messages[1];
      expect(msg2.originalLanguage, equals('ur'));
      expect(msg2.originalTextDirection, equals(TextDirection.rtl));
      expect(msg2.isMe(provider.currentUserId), isFalse);

      final msg3 = provider.messages[2];
      expect(msg3.originalLanguage, equals('ar'));
      expect(msg3.originalTextDirection, equals(TextDirection.rtl));
      expect(msg3.isMe(provider.currentUserId), isFalse);
    });

    test('initializes empty when populateSamples is false', () {
      final provider = ChatProvider(populateSamples: false);
      expect(provider.messageCount, equals(0));
      expect(provider.isEmpty, isTrue);
    });
  });

  group('ChatProvider message operations', () {
    test('sendMessage creates an outgoing message with proper attribution', () {
      final provider = ChatProvider(populateSamples: false);
      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.sendMessage('Testing send message', languageCode: 'en');

      expect(notifications, equals(1));
      expect(provider.messageCount, equals(1));

      final sent = provider.messages.first;
      expect(sent.originalContent, equals('Testing send message'));
      expect(sent.originalLanguage, equals('en'));
      expect(sent.originalTextDirection, equals(TextDirection.ltr));
      expect(sent.senderId, equals(provider.currentUserId));
      expect(sent.isMe(provider.currentUserId), isTrue);
      expect(sent.status, equals(MessageStatus.sent));
    });

    test('sendMessage with Urdu code derives RTL direction', () {
      final provider = ChatProvider(populateSamples: false);
      provider.sendMessage('شکریہ', languageCode: 'ur');

      final sent = provider.messages.first;
      expect(sent.originalLanguage, equals('ur'));
      expect(sent.originalTextDirection, equals(TextDirection.rtl));
      expect(sent.isMe(provider.currentUserId), isTrue);
    });

    test('sendMessage ignores whitespace-only or empty content', () {
      final provider = ChatProvider(populateSamples: false);
      provider.sendMessage('', languageCode: 'en');
      provider.sendMessage('   ', languageCode: 'en');
      expect(provider.isEmpty, isTrue);
    });

    test('receiveMessage adds an incoming message from peer', () {
      final provider = ChatProvider(populateSamples: false);
      provider.receiveMessage(content: 'اهلا وسهلا', languageCode: 'ar');

      expect(provider.messageCount, equals(1));
      final received = provider.messages.first;
      expect(received.originalContent, equals('اهلا وسهلا'));
      expect(received.originalLanguage, equals('ar'));
      expect(received.originalTextDirection, equals(TextDirection.rtl));
      expect(received.isMe(provider.currentUserId), isFalse);
    });

    test('clearMessages empties the conversation', () {
      final provider = ChatProvider(populateSamples: true);
      expect(provider.messageCount, equals(3));

      var notifications = 0;
      provider.addListener(() => notifications++);

      provider.clearMessages();
      expect(provider.isEmpty, isTrue);
      expect(notifications, equals(1));
    });

    test('loadSampleMessages resets and reloads 3 samples', () {
      final provider = ChatProvider(populateSamples: false);
      expect(provider.isEmpty, isTrue);

      provider.loadSampleMessages();
      expect(provider.messageCount, equals(3));
    });
  });

  group('ChatProvider on-device translation operations', () {
    late _TestTranslationEngine testEngine;
    late TranslationService translationService;
    late ChatProvider provider;

    setUp(() {
      testEngine = _TestTranslationEngine();
      translationService = TranslationService(engine: testEngine);
      provider = ChatProvider(
        translationService: translationService,
        populateSamples: true,
      );
    });

    test('translateMessage translates a message to Urdu while preserving original content', () async {
      final targetMsg = provider.messages.first; // sample_en_1
      expect(targetMsg.originalContent, equals('Hello! Welcome to the AI Multilingual Messenger.'));
      expect(targetMsg.hasTranslation, isFalse);

      final success = await provider.translateMessage(
        targetMsg.id,
        targetLanguageCode: 'ur',
      );

      expect(success, isTrue);
      final updated = provider.messages.first;
      expect(updated.originalContent, equals('Hello! Welcome to the AI Multilingual Messenger.'));
      expect(updated.hasTranslation, isTrue);
      expect(updated.translatedContent, equals('ہیلو'));
      expect(updated.targetLanguage, equals('ur'));
      expect(updated.targetDirection, equals('rtl'));
      expect(updated.targetTextDirection, equals(TextDirection.rtl));
    });

    test('translateMessage avoids redundant repeated translations for same target language', () async {
      final targetMsg = provider.messages.first;

      await provider.translateMessage(targetMsg.id, targetLanguageCode: 'ur');
      expect(testEngine.callCount, equals(1));

      // Call again with same target language
      final again = await provider.translateMessage(targetMsg.id, targetLanguageCode: 'ur');
      expect(again, isTrue);
      expect(testEngine.callCount, equals(1)); // Did not call engine again!
    });

    test('translateConversation translates all non-target messages', () async {
      // sample messages: 1 English, 1 Urdu, 1 Arabic
      // Translating conversation to English should translate the Urdu and Arabic ones (2 messages)
      final count = await provider.translateConversation(targetLanguageCode: 'en');
      expect(count, equals(2));

      final urduMsg = provider.messages[1];
      expect(urduMsg.hasTranslation, isTrue);
      expect(urduMsg.translatedContent, equals('How are you?'));
      expect(urduMsg.targetLanguage, equals('en'));

      final arabicMsg = provider.messages[2];
      expect(arabicMsg.hasTranslation, isTrue);
      expect(arabicMsg.translatedContent, equals('Welcome'));
      expect(arabicMsg.targetLanguage, equals('en'));
    });
  });
}
