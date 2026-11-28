import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/chat_translation_preferences.dart';
import '../models/conversation_model.dart';
import '../models/message_model.dart';

/// Contract for real-time one-to-one conversation and message persistence.
abstract class IChatRepository {
  /// Stream of active conversations for [userId], ordered by lastMessageTimestamp descending.
  Stream<List<ConversationModel>> getConversationsStream(String userId);

  /// Stream of messages in [conversationId], ordered chronologically (oldest to newest).
  Stream<List<MessageModel>> getMessagesStream(String conversationId);

  /// Fetches an existing one-to-one conversation or creates a new one if it does not exist.
  Future<ConversationModel> getOrCreateConversation({
    required String currentUserId,
    required String peerUserId,
    required Map<String, dynamic> currentUserDetails,
    required Map<String, dynamic> peerUserDetails,
  });

  /// Persists a new [message] to Firestore subcollection `/conversations/{chatId}/messages/{id}`
  /// and updates the parent conversation metadata (last message preview, timestamp, unread count).
  Future<void> sendMessage({required MessageModel message});

  /// Updates translation fields on an existing message in Firestore.
  Future<void> updateMessageTranslation({
    required String conversationId,
    required String messageId,
    required String translatedContent,
    required String targetLanguage,
    required String targetDirection,
  });

  /// Resets the unread message count for [currentUserId] in [conversationId].
  Future<void> markConversationAsRead({
    required String conversationId,
    required String currentUserId,
  });

  /// Advances the delivery/read [status] for [messageIds] in [conversationId].
  ///
  /// Only [MessageStatus.delivered] and [MessageStatus.seen] are valid target
  /// statuses; [MessageStatus.sending] is local-only and must never be persisted.
  Future<void> updateMessagesStatus({
    required String conversationId,
    required List<String> messageIds,
    required MessageStatus status,
  });

  /// Updates the speech [transcript] on an existing voice message in Firestore.
  Future<void> updateMessageTranscript({
    required String conversationId,
    required String messageId,
    required String transcript,
  });

  /// Reads per-user per-conversation translation preferences, or `null` if none
  /// have been saved yet.
  Future<ChatTranslationPreferences?> getChatTranslationPreferences({
    required String userId,
    required String conversationId,
  });

  /// Persists per-user per-conversation translation preferences.
  Future<void> saveChatTranslationPreferences({
    required String userId,
    required ChatTranslationPreferences preferences,
  });
}

/// Production implementation of [IChatRepository] backed by Cloud Firestore.
class FirebaseChatRepository implements IChatRepository {
  FirebaseChatRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  @override
  Stream<List<ConversationModel>> getConversationsStream(String userId) {
    return _firestore
        .collection('conversations')
        .where('participantIds', arrayContains: userId)
        .snapshots()
        .map((snapshot) {
          final list = <ConversationModel>[];
          for (final doc in snapshot.docs) {
            try {
              list.add(ConversationModel.fromMap(doc.data(), id: doc.id));
            } catch (e, stackTrace) {
              developer.log(
                'Failed to parse conversation document ${doc.id}: $e',
                name: 'FirebaseChatRepository',
                error: e,
                stackTrace: stackTrace,
              );
            }
          }
          // Sort descending by last message timestamp in memory so no composite index is mandated
          list.sort(
            (a, b) => b.lastMessageTimestamp.compareTo(a.lastMessageTimestamp),
          );
          return list;
        });
  }

  @override
  Stream<List<MessageModel>> getMessagesStream(String conversationId) {
    return _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots()
        .map((snapshot) {
          final messages = <MessageModel>[];
          for (final doc in snapshot.docs) {
            try {
              messages.add(
                MessageModel.fromMap(
                  doc.data(),
                  documentId: doc.id,
                ),
              );
            } catch (e, stackTrace) {
              developer.log(
                'Failed to parse message document ${doc.id} in conversation $conversationId: $e',
                name: 'FirebaseChatRepository',
                error: e,
                stackTrace: stackTrace,
              );
            }
          }
          return messages;
        });
  }

  @override
  Future<ConversationModel> getOrCreateConversation({
    required String currentUserId,
    required String peerUserId,
    required Map<String, dynamic> currentUserDetails,
    required Map<String, dynamic> peerUserDetails,
  }) async {
    final canonicalId = ConversationModel.getCanonicalId(
      currentUserId,
      peerUserId,
    );
    final convRef = _firestore.collection('conversations').doc(canonicalId);

    return await _firestore.runTransaction((transaction) async {
      final doc = await transaction.get(convRef);
      if (doc.exists && doc.data() != null) {
        final existing = ConversationModel.fromMap(doc.data()!, id: doc.id);
        final updatedDetails = Map<String, Map<String, dynamic>>.from(
          existing.participantDetails,
        );
        updatedDetails[currentUserId] = currentUserDetails;
        transaction.update(convRef, {
          'participantDetails.$currentUserId': currentUserDetails,
        });
        return existing.copyWith(participantDetails: updatedDetails);
      } else {
        final newConv = ConversationModel.create(
          currentUserId: currentUserId,
          peerUserId: peerUserId,
          currentUserDetails: currentUserDetails,
          peerUserDetails: peerUserDetails,
        );
        transaction.set(convRef, newConv.toMap());
        return newConv;
      }
    }).timeout(const Duration(seconds: 10));
  }

  @override
  Future<void> sendMessage({required MessageModel message}) async {
    final persistedMessage = message.status == MessageStatus.sending
        ? message.copyWith(status: MessageStatus.sent)
        : message;
    final convRef =
        _firestore.collection('conversations').doc(persistedMessage.chatId);
    final msgRef = convRef.collection('messages').doc(persistedMessage.id);

    await _firestore.runTransaction((transaction) async {
      final convDoc = await transaction.get(convRef);
      transaction.set(msgRef, persistedMessage.toMap());

      if (convDoc.exists) {
        transaction.update(convRef, {
          'lastMessageContent': persistedMessage.originalContent,
          'lastMessageSenderId': persistedMessage.senderId,
          'lastMessageTimestamp':
              persistedMessage.timestamp.millisecondsSinceEpoch,
          'lastMessageId': persistedMessage.id,
          'updatedAt': DateTime.now().millisecondsSinceEpoch,
          'unreadCounts.${persistedMessage.receiverId}':
              FieldValue.increment(1),
        });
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
        );
        final convData = newConv.toMap();
        convData['unreadCounts'] = {
          persistedMessage.receiverId: 1,
          persistedMessage.senderId: 0,
        };
        transaction.set(convRef, convData);
      }
    }).timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> updateMessageTranslation({
    required String conversationId,
    required String messageId,
    required String translatedContent,
    required String targetLanguage,
    required String targetDirection,
  }) async {
    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .doc(messageId)
        .update({
          'translatedContent': translatedContent,
          'targetLanguage': targetLanguage,
          'targetDirection': targetDirection,
        })
        .timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> markConversationAsRead({
    required String conversationId,
    required String currentUserId,
  }) async {
    await _firestore.collection('conversations').doc(conversationId).update({
      'unreadCounts.$currentUserId': 0,
    }).timeout(const Duration(seconds: 5));
  }

  /// Maximum message updates per WriteBatch to stay within Firestore rules
  /// `get()` access-call limits when validating parent conversation membership.
  static const int _statusBatchSize = 20;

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

    final uniqueIds = messageIds.toSet().toList();
    final messagesRef = _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages');

    for (var i = 0; i < uniqueIds.length; i += _statusBatchSize) {
      final chunk = uniqueIds.sublist(
        i,
        (i + _statusBatchSize).clamp(0, uniqueIds.length),
      );
      final batch = _firestore.batch();
      for (final messageId in chunk) {
        batch.update(messagesRef.doc(messageId), {
          'status': status.name,
        });
      }
      await batch.commit().timeout(const Duration(seconds: 8));
    }
  }

  @override
  Future<void> updateMessageTranscript({
    required String conversationId,
    required String messageId,
    required String transcript,
  }) async {
    await _firestore
        .collection('conversations')
        .doc(conversationId)
        .collection('messages')
        .doc(messageId)
        .update({'transcript': transcript})
        .timeout(const Duration(seconds: 8));
  }

  @override
  Future<ChatTranslationPreferences?> getChatTranslationPreferences({
    required String userId,
    required String conversationId,
  }) async {
    final doc = await _firestore
        .collection('users')
        .doc(userId)
        .collection('conversation_settings')
        .doc(conversationId)
        .get()
        .timeout(const Duration(seconds: 8));
    if (!doc.exists || doc.data() == null) return null;
    return ChatTranslationPreferences.fromMap(
      doc.data()!,
      chatId: conversationId,
    );
  }

  @override
  Future<void> saveChatTranslationPreferences({
    required String userId,
    required ChatTranslationPreferences preferences,
  }) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('conversation_settings')
        .doc(preferences.chatId)
        .set(preferences.toMap(), SetOptions(merge: true))
        .timeout(const Duration(seconds: 8));
  }
}
