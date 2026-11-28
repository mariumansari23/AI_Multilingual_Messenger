import 'dart:async';

import 'package:ai_multilingual_messenger/data/models/chat_translation_preferences.dart';
import 'package:ai_multilingual_messenger/data/models/conversation_model.dart';
import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/data/repositories/chat_repository.dart';

/// In-memory mock implementation of [IChatRepository] for fast, reliable unit & widget testing.
class MockChatRepository implements IChatRepository {
  final Map<String, ConversationModel> _conversations = {};
  final Map<String, List<MessageModel>> _messagesByChatId = {};
  final Map<String, ChatTranslationPreferences> _preferencesByUserChat = {};

  final StreamController<List<ConversationModel>> _conversationsController =
      StreamController<List<ConversationModel>>.broadcast();

  final Map<String, StreamController<List<MessageModel>>> _messageControllers = {};

  bool shouldFailNextSendMessage = false;
  bool shouldFailNextUpdateTranslation = false;
  bool shouldFailNextGetOrCreateConversation = false;
  bool shouldFailNextUpdateStatus = false;

  /// When set, [getOrCreateConversation] awaits this completer before
  /// returning, enabling deterministic async interleaving tests.
  Completer<void>? nextGetOrCreateGate;

  /// When set, [sendMessage] awaits this completer before executing,
  /// enabling deterministic mid-flight disposal/switch tests.
  Completer<void>? nextSendMessageGate;

  /// When set, [updateMessagesStatus] awaits this completer before executing,
  /// enabling deterministic status transition interleaving tests.
  Completer<void>? nextUpdateStatusGate;

  /// Records calls to [updateMessagesStatus] for verifying batching and no-op avoidance.
  final List<({String conversationId, List<String> messageIds, MessageStatus status})>
      statusUpdateCalls = [];

  void emitConversations(List<ConversationModel> list) {
    _conversationsController.add(list);
  }

  void emitMessages(String conversationId, List<MessageModel> list) {
    _getOrCreateMessageController(conversationId).add(list);
  }

  StreamController<List<MessageModel>> _getOrCreateMessageController(
    String conversationId,
  ) {
    return _messageControllers.putIfAbsent(
      conversationId,
      () => StreamController<List<MessageModel>>.broadcast(),
    );
  }

  @override
  Stream<List<ConversationModel>> getConversationsStream(String userId) {
    // Deliver initial state immediately on listen
    final stream = _conversationsController.stream;
    final initialList = _conversations.values
        .where((c) => c.participantIds.contains(userId))
        .toList()
      ..sort((a, b) => b.lastMessageTimestamp.compareTo(a.lastMessageTimestamp));
    scheduleMicrotask(() {
      if (!_conversationsController.isClosed) {
        _conversationsController.add(initialList);
      }
    });
    return stream;
  }

  @override
  Stream<List<MessageModel>> getMessagesStream(String conversationId) {
    final controller = _getOrCreateMessageController(conversationId);
    final initialList = List<MessageModel>.from(_messagesByChatId[conversationId] ?? []);
    scheduleMicrotask(() {
      if (!controller.isClosed) {
        controller.add(initialList);
      }
    });
    return controller.stream;
  }

  @override
  Future<ConversationModel> getOrCreateConversation({
    required String currentUserId,
    required String peerUserId,
    required Map<String, dynamic> currentUserDetails,
    required Map<String, dynamic> peerUserDetails,
  }) async {
    if (nextGetOrCreateGate != null) {
      final gate = nextGetOrCreateGate!;
      nextGetOrCreateGate = null;
      await gate.future;
    }

    if (shouldFailNextGetOrCreateConversation) {
      shouldFailNextGetOrCreateConversation = false;
      throw Exception('Mock getOrCreateConversation failure');
    }

    final canonicalId = ConversationModel.getCanonicalId(
      currentUserId,
      peerUserId,
    );
    if (_conversations.containsKey(canonicalId)) {
      return _conversations[canonicalId]!;
    }

    final newConv = ConversationModel.create(
      currentUserId: currentUserId,
      peerUserId: peerUserId,
      currentUserDetails: currentUserDetails,
      peerUserDetails: peerUserDetails,
    );
    _conversations[canonicalId] = newConv;
    _conversationsController.add(_conversations.values.toList());
    return newConv;
  }

  @override
  Future<void> sendMessage({required MessageModel message}) async {
    if (nextSendMessageGate != null) {
      final gate = nextSendMessageGate!;
      nextSendMessageGate = null;
      await gate.future;
    }

    if (shouldFailNextSendMessage) {
      shouldFailNextSendMessage = false;
      throw Exception('Mock send message failure');
    }

    final persistedMessage = message.status == MessageStatus.sending
        ? message.copyWith(status: MessageStatus.sent)
        : message;

    final list =
        _messagesByChatId.putIfAbsent(persistedMessage.chatId, () => []);
    list.add(persistedMessage);
    _getOrCreateMessageController(persistedMessage.chatId)
        .add(List.unmodifiable(list));

    if (_conversations.containsKey(persistedMessage.chatId)) {
      final existing = _conversations[persistedMessage.chatId]!;
      final updatedUnread = Map<String, int>.from(existing.unreadCounts);
      updatedUnread[persistedMessage.receiverId] =
          (updatedUnread[persistedMessage.receiverId] ?? 0) + 1;
      final updated = existing.copyWith(
        lastMessageContent: persistedMessage.originalContent,
        lastMessageSenderId: persistedMessage.senderId,
        lastMessageId: persistedMessage.id,
        lastMessageTimestamp: persistedMessage.timestamp,
        updatedAt: DateTime.now(),
        unreadCounts: updatedUnread,
      );
      _conversations[persistedMessage.chatId] = updated;
      _conversationsController.add(_conversations.values.toList());
    } else {
      final newConv = ConversationModel.create(
        currentUserId: persistedMessage.senderId,
        peerUserId: persistedMessage.receiverId,
        currentUserDetails: {
          'displayName': persistedMessage.senderName,
        },
        peerUserDetails: const {},
        lastMessageContent: persistedMessage.originalContent,
        lastMessageSenderId: persistedMessage.senderId,
        lastMessageId: persistedMessage.id,
        timestamp: persistedMessage.timestamp,
      ).copyWith(
        id: persistedMessage.chatId,
        unreadCounts: {
          persistedMessage.receiverId: 1,
          persistedMessage.senderId: 0,
        },
      );
      _conversations[persistedMessage.chatId] = newConv;
      _conversationsController.add(_conversations.values.toList());
    }
  }

  @override
  Future<void> updateMessageTranslation({
    required String conversationId,
    required String messageId,
    required String translatedContent,
    required String targetLanguage,
    required String targetDirection,
  }) async {
    if (shouldFailNextUpdateTranslation) {
      shouldFailNextUpdateTranslation = false;
      throw Exception('Mock update translation persistence failure');
    }

    final list = _messagesByChatId[conversationId];
    if (list != null) {
      final idx = list.indexWhere((m) => m.id == messageId);
      if (idx != -1) {
        list[idx] = list[idx].copyWith(
          translatedContent: translatedContent,
          targetLanguage: targetLanguage,
          targetDirection: targetDirection,
        );
        _getOrCreateMessageController(conversationId).add(List.unmodifiable(list));
      }
    }
  }

  @override
  Future<void> markConversationAsRead({
    required String conversationId,
    required String currentUserId,
  }) async {
    if (_conversations.containsKey(conversationId)) {
      final existing = _conversations[conversationId]!;
      final updatedUnread = Map<String, int>.from(existing.unreadCounts);
      updatedUnread[currentUserId] = 0;
      final updated = existing.copyWith(unreadCounts: updatedUnread);
      _conversations[conversationId] = updated;
      _conversationsController.add(_conversations.values.toList());
    }
  }

  @override
  Future<void> updateMessagesStatus({
    required String conversationId,
    required List<String> messageIds,
    required MessageStatus status,
  }) async {
    if (status != MessageStatus.delivered && status != MessageStatus.seen) {
      throw ArgumentError.value(
        status,
        'status',
        'Only delivered and seen statuses can be persisted via updateMessagesStatus.',
      );
    }
    if (messageIds.isEmpty) return;

    if (nextUpdateStatusGate != null) {
      final gate = nextUpdateStatusGate!;
      nextUpdateStatusGate = null;
      await gate.future;
    }

    if (shouldFailNextUpdateStatus) {
      shouldFailNextUpdateStatus = false;
      throw Exception('Mock updateMessagesStatus failure');
    }

    final uniqueIds = messageIds.toSet().toList();
    statusUpdateCalls.add((
      conversationId: conversationId,
      messageIds: uniqueIds,
      status: status,
    ));

    final list = _messagesByChatId[conversationId];
    if (list == null) return;

    var changed = false;
    for (var i = 0; i < list.length; i++) {
      final msg = list[i];
      if (!uniqueIds.contains(msg.id)) continue;

      final canAdvance =
          (msg.status == MessageStatus.sent &&
              status == MessageStatus.delivered) ||
          (msg.status == MessageStatus.delivered &&
              status == MessageStatus.seen);
      if (canAdvance) {
        list[i] = msg.copyWith(status: status);
        changed = true;
      }
    }

    if (changed) {
      _getOrCreateMessageController(conversationId)
          .add(List.unmodifiable(list));
    }
  }

  @override
  Future<void> updateMessageTranscript({
    required String conversationId,
    required String messageId,
    required String transcript,
  }) async {
    final list = _messagesByChatId[conversationId];
    if (list == null) return;
    final idx = list.indexWhere((m) => m.id == messageId);
    if (idx != -1) {
      list[idx] = list[idx].copyWith(transcript: transcript);
      _getOrCreateMessageController(conversationId)
          .add(List.unmodifiable(list));
    }
  }

  @override
  Future<ChatTranslationPreferences?> getChatTranslationPreferences({
    required String userId,
    required String conversationId,
  }) async {
    return _preferencesByUserChat['$userId::$conversationId'];
  }

  @override
  Future<void> saveChatTranslationPreferences({
    required String userId,
    required ChatTranslationPreferences preferences,
  }) async {
    _preferencesByUserChat['$userId::${preferences.chatId}'] = preferences;
  }

  List<MessageModel> storedMessages(String chatId) =>
      List.unmodifiable(_messagesByChatId[chatId] ?? []);

  ConversationModel? storedConversation(String chatId) => _conversations[chatId];

  void dispose() {
    _conversationsController.close();
    for (final c in _messageControllers.values) {
      c.close();
    }
  }
}
