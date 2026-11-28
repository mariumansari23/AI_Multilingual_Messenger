import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/message_model.dart';

void main() {
  final testDate = DateTime(2026, 11, 13, 12, 0, 0);

  group('MessageModel creation and helpers', () {
    test('creates standard English LTR message', () {
      final message = MessageModel.create(
        id: 'msg_1',
        chatId: 'chat_123',
        senderId: 'user_1',
        senderName: 'Alice',
        receiverId: 'user_2',
        originalContent: 'Hello world',
        originalLanguage: 'en',
        timestamp: testDate,
      );

      expect(message.id, equals('msg_1'));
      expect(message.originalContent, equals('Hello world'));
      expect(message.originalLanguage, equals('en'));
      expect(message.originalDirection, equals('ltr'));
      expect(message.originalTextDirection, equals(TextDirection.ltr));
      expect(message.type, equals(MessageType.text));
      expect(message.status, equals(MessageStatus.sent));
      expect(message.hasTranslation, isFalse);
    });

    test('creates Arabic RTL message with proper direction', () {
      final message = MessageModel.create(
        id: 'msg_2',
        chatId: 'chat_123',
        senderId: 'user_2',
        senderName: 'Fatima',
        receiverId: 'user_1',
        originalContent: 'مرحباً بك',
        originalLanguage: 'ar',
        timestamp: testDate,
      );

      expect(message.originalDirection, equals('rtl'));
      expect(message.originalTextDirection, equals(TextDirection.rtl));
      expect(message.isMe('user_1'), isFalse);
      expect(message.isMe('user_2'), isTrue);
    });

    test('creates Urdu RTL message with proper direction', () {
      final message = MessageModel.create(
        id: 'msg_3',
        chatId: 'chat_123',
        senderId: 'user_3',
        senderName: 'Tariq',
        receiverId: 'user_1',
        originalContent: 'آپ کیسے ہیں؟',
        originalLanguage: 'ur',
        timestamp: testDate,
      );

      expect(message.originalDirection, equals('rtl'));
      expect(message.originalTextDirection, equals(TextDirection.rtl));
    });

    test('handles optional translation fields', () {
      final message = MessageModel.create(
        id: 'msg_4',
        chatId: 'chat_123',
        senderId: 'user_1',
        senderName: 'Alice',
        receiverId: 'user_2',
        originalContent: 'Good morning',
        originalLanguage: 'en',
        translatedContent: 'صباح الخير',
        targetLanguage: 'ar',
        timestamp: testDate,
      );

      expect(message.hasTranslation, isTrue);
      expect(message.translatedContent, equals('صباح الخير'));
      expect(message.targetLanguage, equals('ar'));
      expect(message.targetDirection, equals('rtl'));
      expect(message.targetTextDirection, equals(TextDirection.rtl));
    });

    test('copyWith updates specified fields only', () {
      final original = MessageModel.create(
        id: 'msg_5',
        chatId: 'chat_123',
        senderId: 'user_1',
        senderName: 'Alice',
        receiverId: 'user_2',
        originalContent: 'Testing copyWith',
        originalLanguage: 'en',
        status: MessageStatus.sending,
        timestamp: testDate,
      );

      final updated = original.copyWith(status: MessageStatus.sent);
      expect(updated.status, equals(MessageStatus.sent));
      expect(updated.originalContent, equals('Testing copyWith'));
      expect(updated.id, equals('msg_5'));
    });
  });

  group('MessageModel Serialization', () {
    test('toMap and fromMap roundtrip preserves all fields', () {
      final original = MessageModel(
        id: 'msg_6',
        chatId: 'chat_abc',
        senderId: 'user_alice',
        senderName: 'Alice',
        receiverId: 'user_bob',
        type: MessageType.text,
        originalContent: 'How are you?',
        originalLanguage: 'en',
        originalDirection: 'ltr',
        translatedContent: 'آپ کیسے ہیں؟',
        targetLanguage: 'ur',
        targetDirection: 'rtl',
        status: MessageStatus.seen,
        timestamp: testDate,
      );

      final map = original.toMap();
      expect(map['messageId'], equals('msg_6'));
      expect(map['originalContent'], equals('How are you?'));
      expect(map['originalLanguage'], equals('en'));
      expect(map['translatedContent'], equals('آپ کیسے ہیں؟'));
      expect(map['targetLanguage'], equals('ur'));
      expect(map['status'], equals('seen'));

      final restored = MessageModel.fromMap(map);
      expect(restored.id, equals(original.id));
      expect(restored.chatId, equals(original.chatId));
      expect(restored.senderId, equals(original.senderId));
      expect(restored.senderName, equals(original.senderName));
      expect(restored.receiverId, equals(original.receiverId));
      expect(restored.type, equals(original.type));
      expect(restored.originalContent, equals(original.originalContent));
      expect(restored.originalLanguage, equals(original.originalLanguage));
      expect(restored.originalDirection, equals(original.originalDirection));
      expect(restored.translatedContent, equals(original.translatedContent));
      expect(restored.targetLanguage, equals(original.targetLanguage));
      expect(restored.targetDirection, equals(original.targetDirection));
      expect(restored.status, equals(original.status));
      expect(restored.timestamp, equals(original.timestamp));
    });

    test('fromMap provides safe fallbacks for missing fields', () {
      final map = <String, dynamic>{
        'originalContent': 'Fallback test',
      };

      final restored = MessageModel.fromMap(map, documentId: 'doc_123');
      expect(restored.id, equals('doc_123'));
      expect(restored.originalContent, equals('Fallback test'));
      expect(restored.originalLanguage, equals('en'));
      expect(restored.originalDirection, equals('ltr'));
      expect(restored.status, equals(MessageStatus.sent));
      expect(restored.type, equals(MessageType.text));
    });

    test('fromMap handles unknown enums, invalid timestamps, and unexpected field types safely', () {
      final malformed = <String, dynamic>{
        'messageId': 123,
        'chatId': true,
        'senderId': ['u1'],
        'senderName': 456,
        'receiverId': {'id': 'u2'},
        'type': 'video_hologram',
        'originalContent': 789,
        'originalLanguage': 101,
        'originalDirection': 'diagonal',
        'translatedContent': ['bad'],
        'targetLanguage': 202,
        'targetDirection': 'upwards',
        'status': 'archived_unknown',
        'timestamp': 'not-a-valid-timestamp',
      };

      final restored = MessageModel.fromMap(malformed, documentId: '  ');
      expect(restored.id, equals(''));
      expect(restored.chatId, equals(''));
      expect(restored.senderId, equals(''));
      expect(restored.senderName, equals(''));
      expect(restored.receiverId, equals(''));
      expect(restored.type, equals(MessageType.text));
      expect(restored.originalContent, equals(''));
      expect(restored.originalLanguage, equals('en'));
      expect(restored.originalDirection, equals('ltr'));
      expect(restored.translatedContent, isNull);
      expect(restored.targetLanguage, isNull);
      expect(restored.targetDirection, isNull);
      expect(restored.status, equals(MessageStatus.sent));
      expect(restored.timestamp, isA<DateTime>());
    });

    test('fromMap normalizes RTL direction when originalDirection is invalid and derives targetDirection', () {
      final map = <String, dynamic>{
        'originalContent': 'سلام',
        'originalLanguage': 'UR',
        'originalDirection': 'invalid',
        'translatedContent': 'Hello',
        'targetLanguage': 'EN',
        'targetDirection': 123,
        'status': ' DELIVERED ',
        'type': ' AUDIO ',
      };

      final restored = MessageModel.fromMap(map, documentId: 'doc_rtl');
      expect(restored.id, equals('doc_rtl'));
      expect(restored.originalLanguage, equals('ur'));
      expect(restored.originalDirection, equals('rtl'));
      expect(restored.targetLanguage, equals('en'));
      expect(restored.targetDirection, equals('ltr'));
      expect(restored.status, equals(MessageStatus.delivered));
      expect(restored.type, equals(MessageType.audio));
    });
  });
}
