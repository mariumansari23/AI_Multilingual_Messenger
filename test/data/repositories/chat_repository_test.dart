import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/conversation_model.dart';
import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import '../../helpers/mock_chat_repository.dart';

void main() {
  late MockChatRepository repository;

  setUp(() {
    repository = MockChatRepository();
  });

  tearDown(() {
    repository.dispose();
  });

  group('MockChatRepository unit tests', () {
    test('getOrCreateConversation creates a new conversation with canonical ID', () async {
      final conv = await repository.getOrCreateConversation(
        currentUserId: 'user_b',
        peerUserId: 'user_a',
        currentUserDetails: {'displayName': 'User B', 'preferredLanguage': 'en'},
        peerUserDetails: {'displayName': 'User A', 'preferredLanguage': 'ur'},
      );

      // Canonical ID sorts lexicographically: user_a before user_b
      expect(conv.id, equals('user_a_user_b'));
      expect(conv.participantIds, containsAll(['user_a', 'user_b']));
      expect(conv.getPeerDisplayName('user_b'), equals('User A'));

      // Calling again returns the existing conversation instance
      final again = await repository.getOrCreateConversation(
        currentUserId: 'user_a',
        peerUserId: 'user_b',
        currentUserDetails: {'displayName': 'User A'},
        peerUserDetails: {'displayName': 'User B'},
      );
      expect(again.id, equals(conv.id));
    });

    test('sendMessage persists message and updates parent conversation', () async {
      final conv = await repository.getOrCreateConversation(
        currentUserId: 'user_1',
        peerUserId: 'user_2',
        currentUserDetails: {'displayName': 'User One'},
        peerUserDetails: {'displayName': 'User Two'},
      );

      final msg = MessageModel.create(
        id: 'msg_101',
        chatId: conv.id,
        senderId: 'user_1',
        senderName: 'User One',
        receiverId: 'user_2',
        originalContent: 'Hello from User 1',
        originalLanguage: 'en',
      );

      await repository.sendMessage(message: msg);

      final stored = repository.storedMessages(conv.id);
      expect(stored.length, equals(1));
      expect(stored.first.id, equals('msg_101'));
      expect(stored.first.originalContent, equals('Hello from User 1'));

      final updatedConv = repository.storedConversation(conv.id);
      expect(updatedConv, isNotNull);
      expect(updatedConv!.lastMessageContent, equals('Hello from User 1'));
      expect(updatedConv.lastMessageSenderId, equals('user_1'));
      expect(updatedConv.getUnreadCount('user_2'), equals(1));
    });

    test('updateMessageTranslation modifies translation fields in stored message', () async {
      final conv = await repository.getOrCreateConversation(
        currentUserId: 'user_1',
        peerUserId: 'user_2',
        currentUserDetails: {},
        peerUserDetails: {},
      );

      final msg = MessageModel.create(
        id: 'msg_201',
        chatId: conv.id,
        senderId: 'user_1',
        senderName: 'User One',
        receiverId: 'user_2',
        originalContent: 'Thank you',
        originalLanguage: 'en',
      );

      await repository.sendMessage(message: msg);

      await repository.updateMessageTranslation(
        conversationId: conv.id,
        messageId: 'msg_201',
        translatedContent: 'شکریہ',
        targetLanguage: 'ur',
        targetDirection: 'rtl',
      );

      final stored = repository.storedMessages(conv.id);
      expect(stored.first.hasTranslation, isTrue);
      expect(stored.first.translatedContent, equals('شکریہ'));
      expect(stored.first.targetLanguage, equals('ur'));
      expect(stored.first.targetDirection, equals('rtl'));
    });

    test('markConversationAsRead resets unread count for current user only', () async {
      final conv = await repository.getOrCreateConversation(
        currentUserId: 'user_1',
        peerUserId: 'user_2',
        currentUserDetails: {},
        peerUserDetails: {},
      );

      // user_1 sends message to user_2
      await repository.sendMessage(
        message: MessageModel.create(
          id: 'msg_301',
          chatId: conv.id,
          senderId: 'user_1',
          senderName: 'User 1',
          receiverId: 'user_2',
          originalContent: 'Unread message',
          originalLanguage: 'en',
        ),
      );

      expect(repository.storedConversation(conv.id)!.getUnreadCount('user_2'), equals(1));

      // user_2 marks as read
      await repository.markConversationAsRead(
        conversationId: conv.id,
        currentUserId: 'user_2',
      );

      expect(repository.storedConversation(conv.id)!.getUnreadCount('user_2'), equals(0));
    });

    test('getConversationsStream emits conversations for matching participant', () async {
      await repository.getOrCreateConversation(
        currentUserId: 'user_x',
        peerUserId: 'user_y',
        currentUserDetails: {'displayName': 'X'},
        peerUserDetails: {'displayName': 'Y'},
      );

      final stream = repository.getConversationsStream('user_x');
      final firstEmission = await stream.first;

      expect(firstEmission.length, equals(1));
      expect(firstEmission.first.participantIds, contains('user_x'));
    });

    test('getMessagesStream emits messages for conversation', () async {
      const chatId = 'conv_stream_test';
      final msg = MessageModel.create(
        id: 'm1',
        chatId: chatId,
        senderId: 'u1',
        senderName: 'U1',
        receiverId: 'u2',
        originalContent: 'First',
        originalLanguage: 'en',
      );
      await repository.sendMessage(message: msg);

      final stream = repository.getMessagesStream(chatId);
      final firstEmission = await stream.first;
      expect(firstEmission.length, equals(1));
      expect(firstEmission.first.originalContent, equals('First'));
    });

    test('sendMessage creates conversation atomically when none exists', () async {
      final canonicalId = ConversationModel.getCanonicalId('user_b', 'user_a');
      expect(repository.storedConversation(canonicalId), isNull);

      final firstMsg = MessageModel.create(
        id: 'msg_first_1',
        chatId: canonicalId,
        senderId: 'user_a',
        senderName: 'Alice',
        receiverId: 'user_b',
        originalContent: 'First hello',
        originalLanguage: 'en',
      );

      await repository.sendMessage(message: firstMsg);

      final conv = repository.storedConversation(canonicalId);
      expect(conv, isNotNull);
      expect(conv!.id, equals(canonicalId));
      expect(conv.participantIds, equals(['user_a', 'user_b']));
      expect(conv.lastMessageId, equals('msg_first_1'));
      expect(conv.lastMessageContent, equals('First hello'));
      expect(conv.lastMessageSenderId, equals('user_a'));
      expect(conv.getUnreadCount('user_b'), equals(1));
      expect(conv.getUnreadCount('user_a'), equals(0));
      expect(repository.storedMessages(canonicalId).length, equals(1));
    });

    test('concurrent first-message sends for same canonical conversation preserve both messages and unread counts', () async {
      final canonicalId = ConversationModel.getCanonicalId('user_a', 'user_b');
      final gate1 = Completer<void>();

      final msgFromA = MessageModel.create(
        id: 'msg_race_a',
        chatId: canonicalId,
        senderId: 'user_a',
        senderName: 'Alice',
        receiverId: 'user_b',
        originalContent: 'Hi from A',
        originalLanguage: 'en',
      );
      final msgFromB = MessageModel.create(
        id: 'msg_race_b',
        chatId: canonicalId,
        senderId: 'user_b',
        senderName: 'Bob',
        receiverId: 'user_a',
        originalContent: 'Hi from B',
        originalLanguage: 'en',
      );

      repository.nextSendMessageGate = gate1;
      final sendA = repository.sendMessage(message: msgFromA);
      final sendB = repository.sendMessage(message: msgFromB);

      gate1.complete();
      await Future.wait([sendA, sendB]);

      final storedMessages = repository.storedMessages(canonicalId);
      expect(storedMessages.length, equals(2));
      expect(
        storedMessages.map((m) => m.id),
        containsAll(['msg_race_a', 'msg_race_b']),
      );

      final conv = repository.storedConversation(canonicalId)!;
      expect(conv.participantIds, equals(['user_a', 'user_b']));
      expect(conv.getUnreadCount('user_a'), equals(1));
      expect(conv.getUnreadCount('user_b'), equals(1));
    });

    test('failed sendMessage does not persist partial state and retry succeeds', () async {
      final canonicalId = ConversationModel.getCanonicalId('user_a', 'user_b');
      final msg = MessageModel.create(
        id: 'msg_retry_1',
        chatId: canonicalId,
        senderId: 'user_a',
        senderName: 'Alice',
        receiverId: 'user_b',
        originalContent: 'Retry me',
        originalLanguage: 'en',
      );

      repository.shouldFailNextSendMessage = true;
      await expectLater(
        repository.sendMessage(message: msg),
        throwsException,
      );

      expect(repository.storedMessages(canonicalId), isEmpty);
      expect(repository.storedConversation(canonicalId), isNull);

      // Retry succeeds cleanly
      await repository.sendMessage(message: msg);
      expect(repository.storedMessages(canonicalId).length, equals(1));
      expect(repository.storedConversation(canonicalId)?.lastMessageId, equals('msg_retry_1'));
      expect(repository.storedConversation(canonicalId)?.getUnreadCount('user_b'), equals(1));
    });

    test('sendMessage normalizes sending status to sent before persisting', () async {
      final canonicalId = ConversationModel.getCanonicalId('user_a', 'user_b');
      final msg = MessageModel.create(
        id: 'msg_norm_1',
        chatId: canonicalId,
        senderId: 'user_a',
        senderName: 'Alice',
        receiverId: 'user_b',
        originalContent: 'Optimistic message',
        originalLanguage: 'en',
        status: MessageStatus.sending,
      );

      await repository.sendMessage(message: msg);

      final stored = repository.storedMessages(canonicalId);
      expect(stored.length, equals(1));
      expect(stored.first.status, equals(MessageStatus.sent));
    });

    test('updateMessagesStatus advances sent -> delivered -> seen sequentially and rejects invalid targets', () async {
      final canonicalId = ConversationModel.getCanonicalId('user_a', 'user_b');
      final msg = MessageModel.create(
        id: 'msg_lifecycle_1',
        chatId: canonicalId,
        senderId: 'user_a',
        senderName: 'Alice',
        receiverId: 'user_b',
        originalContent: 'Lifecycle test',
        originalLanguage: 'en',
        status: MessageStatus.sent,
      );
      await repository.sendMessage(message: msg);

      // Cannot persist sending or sent via updateMessagesStatus
      await expectLater(
        repository.updateMessagesStatus(
          conversationId: canonicalId,
          messageIds: ['msg_lifecycle_1'],
          status: MessageStatus.sending,
        ),
        throwsArgumentError,
      );
      await expectLater(
        repository.updateMessagesStatus(
          conversationId: canonicalId,
          messageIds: ['msg_lifecycle_1'],
          status: MessageStatus.sent,
        ),
        throwsArgumentError,
      );

      // Cannot skip sent -> seen directly
      await repository.updateMessagesStatus(
        conversationId: canonicalId,
        messageIds: ['msg_lifecycle_1'],
        status: MessageStatus.seen,
      );
      expect(
        repository.storedMessages(canonicalId).first.status,
        equals(MessageStatus.sent),
      );

      // Sequential sent -> delivered -> seen
      await repository.updateMessagesStatus(
        conversationId: canonicalId,
        messageIds: ['msg_lifecycle_1'],
        status: MessageStatus.delivered,
      );
      expect(
        repository.storedMessages(canonicalId).first.status,
        equals(MessageStatus.delivered),
      );

      await repository.updateMessagesStatus(
        conversationId: canonicalId,
        messageIds: ['msg_lifecycle_1'],
        status: MessageStatus.seen,
      );
      expect(
        repository.storedMessages(canonicalId).first.status,
        equals(MessageStatus.seen),
      );

      // Regression seen -> delivered is ignored
      await repository.updateMessagesStatus(
        conversationId: canonicalId,
        messageIds: ['msg_lifecycle_1'],
        status: MessageStatus.delivered,
      );
      expect(
        repository.storedMessages(canonicalId).first.status,
        equals(MessageStatus.seen),
      );
    });
  });
}
