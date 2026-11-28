import 'dart:ui';

import '../../core/localization/text_direction_helper.dart';
import 'model_parse_helpers.dart';

/// Type of content contained within a message.
enum MessageType {
  text,
  audio,
}

/// Delivery status of a message.
enum MessageStatus {
  sending,
  sent,
  delivered,
  seen,
}

/// Represents a chat message in the AI Multilingual Messenger.
///
/// Designed to be compatible with Cloud Firestore subcollection:
/// `/chats/{chatId}/messages/{messageId}`
///
/// Supports per-message language and script directionality tracking, as well as
/// optional translation fields for future on-device ML Kit translation.
class MessageModel {
  /// Unique identifier of the message.
  final String id;

  /// Identifier of the conversation/chat room.
  final String chatId;

  /// User ID of the message sender.
  final String senderId;

  /// Display name of the sender.
  final String senderName;

  /// User ID of the intended message recipient.
  final String receiverId;

  /// The type of message (text or audio).
  final MessageType type;

  /// The original content of the message as composed by the sender.
  final String originalContent;

  /// The ISO 639-1 code of the original message language (e.g. 'en', 'ur', 'ar').
  final String originalLanguage;

  /// Text direction of the original message: 'rtl' or 'ltr'.
  final String originalDirection;

  /// Optional translated text (populated when translation is executed).
  final String? translatedContent;

  /// Optional ISO 639-1 code of the target translation language.
  final String? targetLanguage;

  /// Optional text direction of the translated content ('rtl' or 'ltr').
  final String? targetDirection;

  /// Current delivery status of the message.
  final MessageStatus status;

  /// Timestamp when the message was sent or created.
  final DateTime timestamp;

  /// Optional download/stream URL for voice (`MessageType.audio`) messages.
  final String? audioUrl;

  /// Optional duration in milliseconds for voice messages.
  final int? audioDurationMs;

  /// Optional original-language speech transcript for voice messages.
  final String? transcript;

  const MessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.senderName,
    required this.receiverId,
    this.type = MessageType.text,
    required this.originalContent,
    required this.originalLanguage,
    required this.originalDirection,
    this.translatedContent,
    this.targetLanguage,
    this.targetDirection,
    this.status = MessageStatus.sent,
    required this.timestamp,
    this.audioUrl,
    this.audioDurationMs,
    this.transcript,
  });

  /// Factory helper that automatically determines [originalDirection]
  /// from [originalLanguage] using [TextDirectionHelper].
  factory MessageModel.create({
    required String id,
    required String chatId,
    required String senderId,
    required String senderName,
    required String receiverId,
    MessageType type = MessageType.text,
    required String originalContent,
    required String originalLanguage,
    String? translatedContent,
    String? targetLanguage,
    MessageStatus status = MessageStatus.sent,
    DateTime? timestamp,
    String? audioUrl,
    int? audioDurationMs,
    String? transcript,
  }) {
    final origDir = TextDirectionHelper.isRTL(originalLanguage) ? 'rtl' : 'ltr';
    final tgtDir = targetLanguage != null
        ? (TextDirectionHelper.isRTL(targetLanguage) ? 'rtl' : 'ltr')
        : null;

    return MessageModel(
      id: id,
      chatId: chatId,
      senderId: senderId,
      senderName: senderName,
      receiverId: receiverId,
      type: type,
      originalContent: originalContent,
      originalLanguage: originalLanguage.trim().toLowerCase(),
      originalDirection: origDir,
      translatedContent: translatedContent,
      targetLanguage: targetLanguage?.trim().toLowerCase(),
      targetDirection: tgtDir,
      status: status,
      timestamp: timestamp ?? DateTime.now(),
      audioUrl: audioUrl,
      audioDurationMs: audioDurationMs,
      transcript: transcript,
    );
  }

  /// Returns `true` if the sender is the given [currentUserId].
  bool isMe(String currentUserId) => senderId == currentUserId;

  /// Returns Flutter's [TextDirection] for the original message content,
  /// derived from [originalLanguage] via [TextDirectionHelper].
  TextDirection get originalTextDirection =>
      TextDirectionHelper.getDirection(originalLanguage);

  /// Returns Flutter's [TextDirection] for the translated content, if present.
  TextDirection? get targetTextDirection => targetLanguage != null
      ? TextDirectionHelper.getDirection(targetLanguage)
      : null;

  /// Returns `true` if translated content is available and non-empty.
  bool get hasTranslation =>
      translatedContent != null && translatedContent!.trim().isNotEmpty;

  /// Returns `true` if this is a voice/audio message.
  bool get isAudio => type == MessageType.audio;

  /// Returns `true` if a non-empty speech transcript is available.
  bool get hasTranscript =>
      transcript != null && transcript!.trim().isNotEmpty;

  /// Creates a copy of this message with optional updated fields.
  MessageModel copyWith({
    String? id,
    String? chatId,
    String? senderId,
    String? senderName,
    String? receiverId,
    MessageType? type,
    String? originalContent,
    String? originalLanguage,
    String? originalDirection,
    String? translatedContent,
    String? targetLanguage,
    String? targetDirection,
    MessageStatus? status,
    DateTime? timestamp,
    String? audioUrl,
    int? audioDurationMs,
    String? transcript,
  }) {
    return MessageModel(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      receiverId: receiverId ?? this.receiverId,
      type: type ?? this.type,
      originalContent: originalContent ?? this.originalContent,
      originalLanguage: originalLanguage ?? this.originalLanguage,
      originalDirection: originalDirection ?? this.originalDirection,
      translatedContent: translatedContent ?? this.translatedContent,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      targetDirection: targetDirection ?? this.targetDirection,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      audioUrl: audioUrl ?? this.audioUrl,
      audioDurationMs: audioDurationMs ?? this.audioDurationMs,
      transcript: transcript ?? this.transcript,
    );
  }

  /// Converts this [MessageModel] into a Map for Firestore or local storage serialization.
  Map<String, dynamic> toMap() {
    return {
      'messageId': id,
      'chatId': chatId,
      'senderId': senderId,
      'senderName': senderName,
      'receiverId': receiverId,
      'type': type.name,
      'originalContent': originalContent,
      'originalLanguage': originalLanguage,
      'originalDirection': originalDirection,
      if (translatedContent != null) 'translatedContent': translatedContent,
      if (targetLanguage != null) 'targetLanguage': targetLanguage,
      if (targetDirection != null) 'targetDirection': targetDirection,
      if (audioUrl != null) 'audioUrl': audioUrl,
      if (audioDurationMs != null) 'audioDurationMs': audioDurationMs,
      if (transcript != null) 'transcript': transcript,
      'status': status.name,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  /// Reconstructs a [MessageModel] from a Map (Firestore document snapshot data).
  factory MessageModel.fromMap(Map<String, dynamic> map, {String? documentId}) {
    final rawType =
        (ModelParseHelpers.asNonEmptyString(map['type']) ?? 'text')
            .toLowerCase();
    final parsedType = MessageType.values.firstWhere(
      (t) => t.name == rawType,
      orElse: () => MessageType.text,
    );

    final rawStatus =
        (ModelParseHelpers.asNonEmptyString(map['status']) ?? 'sent')
            .toLowerCase();
    final parsedStatus = MessageStatus.values.firstWhere(
      (s) => s.name == rawStatus,
      orElse: () => MessageStatus.sent,
    );

    final parsedTime = ModelParseHelpers.parseDateTime(map['timestamp']);

    final origLang =
        (ModelParseHelpers.asNonEmptyString(map['originalLanguage']) ?? 'en')
            .toLowerCase();
    final rawOrigDir =
        ModelParseHelpers.asNonEmptyString(map['originalDirection'])
            ?.toLowerCase();
    final origDir = (rawOrigDir == 'rtl' || rawOrigDir == 'ltr')
        ? rawOrigDir!
        : (TextDirectionHelper.isRTL(origLang) ? 'rtl' : 'ltr');

    final targetLang =
        ModelParseHelpers.asNonEmptyString(map['targetLanguage'])?.toLowerCase();
    final rawTargetDir =
        ModelParseHelpers.asNonEmptyString(map['targetDirection'])
            ?.toLowerCase();
    final targetDir = (rawTargetDir == 'rtl' || rawTargetDir == 'ltr')
        ? rawTargetDir
        : (targetLang != null
            ? (TextDirectionHelper.isRTL(targetLang) ? 'rtl' : 'ltr')
            : null);

    final resolvedDocId = ModelParseHelpers.asNonEmptyString(documentId);

    return MessageModel(
      id: resolvedDocId ??
          ModelParseHelpers.asNonEmptyString(map['messageId']) ??
          '',
      chatId: ModelParseHelpers.asNonEmptyString(map['chatId']) ?? '',
      senderId: ModelParseHelpers.asNonEmptyString(map['senderId']) ?? '',
      senderName: ModelParseHelpers.asString(map['senderName']),
      receiverId: ModelParseHelpers.asNonEmptyString(map['receiverId']) ?? '',
      type: parsedType,
      originalContent: ModelParseHelpers.asString(map['originalContent']),
      originalLanguage: origLang,
      originalDirection: origDir,
      translatedContent: map['translatedContent'] is String
          ? map['translatedContent'] as String
          : null,
      targetLanguage: targetLang,
      targetDirection: targetDir,
      status: parsedStatus,
      timestamp: parsedTime,
      audioUrl: ModelParseHelpers.asNonEmptyString(map['audioUrl']),
      audioDurationMs: map['audioDurationMs'] != null
          ? ModelParseHelpers.asInt(map['audioDurationMs'])
          : null,
      transcript: ModelParseHelpers.asNonEmptyString(map['transcript']),
    );
  }
}
