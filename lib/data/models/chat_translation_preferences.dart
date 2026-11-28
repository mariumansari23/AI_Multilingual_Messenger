import 'model_parse_helpers.dart';

/// Represents an individual user's translation settings for a specific conversation.
///
/// Stored in the user's private subcollection at:
/// `/users/{uid}/conversation_settings/{conversationId}`.
///
/// **User Preference Isolation**:
/// Translation preferences are completely decoupled between participants.
/// User A selecting incoming Urdu translation does not affect User B's view or settings.
class ChatTranslationPreferences {
  /// The canonical conversation ID to which these preferences apply.
  final String chatId;

  /// The language code the user uses when composing messages in this chat (e.g. 'en', 'ur').
  final String myTypingLanguage;

  /// The target language code incoming messages should be translated into (e.g. 'ur', 'es').
  final String incomingTargetLanguage;

  /// Whether incoming messages in foreign languages are automatically translated on receipt.
  final bool autoTranslateIncoming;

  /// Whether to render the original untranslated text alongside the translation.
  final bool showOriginalMessage;

  /// Timestamp when preferences were last modified.
  final DateTime updatedAt;

  const ChatTranslationPreferences({
    required this.chatId,
    required this.myTypingLanguage,
    required this.incomingTargetLanguage,
    this.autoTranslateIncoming = true,
    this.showOriginalMessage = true,
    required this.updatedAt,
  });

  /// Factory helper that produces sensible default preferences for a new chat.
  factory ChatTranslationPreferences.createDefault({
    required String chatId,
    String? userPreferredLanguage,
    String? peerPreferredLanguage,
  }) {
    final myLang = (userPreferredLanguage ?? 'en').trim().toLowerCase();
    final targetLang = myLang; // By default, translate peer messages to my preferred language
    final typingLang = myLang;

    return ChatTranslationPreferences(
      chatId: chatId,
      myTypingLanguage: typingLang,
      incomingTargetLanguage: targetLang,
      autoTranslateIncoming: true,
      showOriginalMessage: true,
      updatedAt: DateTime.now(),
    );
  }

  /// Converts this model into a Firestore-compatible JSON map.
  Map<String, dynamic> toMap() {
    return {
      'chatId': chatId,
      'myTypingLanguage': myTypingLanguage,
      'incomingTargetLanguage': incomingTargetLanguage,
      'autoTranslateIncoming': autoTranslateIncoming,
      'showOriginalMessage': showOriginalMessage,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  /// Reconstitutes a [ChatTranslationPreferences] from a Firestore map.
  factory ChatTranslationPreferences.fromMap(
    Map<String, dynamic> map, {
    required String chatId,
  }) {
    return ChatTranslationPreferences(
      chatId: ModelParseHelpers.asNonEmptyString(map['chatId']) ?? chatId,
      myTypingLanguage:
          (ModelParseHelpers.asNonEmptyString(map['myTypingLanguage']) ?? 'en')
              .toLowerCase(),
      incomingTargetLanguage:
          (ModelParseHelpers.asNonEmptyString(map['incomingTargetLanguage']) ??
                  'en')
              .toLowerCase(),
      autoTranslateIncoming:
          ModelParseHelpers.asBool(map['autoTranslateIncoming'], fallback: true),
      showOriginalMessage:
          ModelParseHelpers.asBool(map['showOriginalMessage'], fallback: true),
      updatedAt: ModelParseHelpers.parseDateTime(map['updatedAt']),
    );
  }

  ChatTranslationPreferences copyWith({
    String? chatId,
    String? myTypingLanguage,
    String? incomingTargetLanguage,
    bool? autoTranslateIncoming,
    bool? showOriginalMessage,
    DateTime? updatedAt,
  }) {
    return ChatTranslationPreferences(
      chatId: chatId ?? this.chatId,
      myTypingLanguage: (myTypingLanguage ?? this.myTypingLanguage).trim().toLowerCase(),
      incomingTargetLanguage:
          (incomingTargetLanguage ?? this.incomingTargetLanguage).trim().toLowerCase(),
      autoTranslateIncoming: autoTranslateIncoming ?? this.autoTranslateIncoming,
      showOriginalMessage: showOriginalMessage ?? this.showOriginalMessage,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChatTranslationPreferences &&
          runtimeType == other.runtimeType &&
          chatId == other.chatId &&
          myTypingLanguage == other.myTypingLanguage &&
          incomingTargetLanguage == other.incomingTargetLanguage &&
          autoTranslateIncoming == other.autoTranslateIncoming &&
          showOriginalMessage == other.showOriginalMessage;

  @override
  int get hashCode =>
      chatId.hashCode ^
      myTypingLanguage.hashCode ^
      incomingTargetLanguage.hashCode ^
      autoTranslateIncoming.hashCode ^
      showOriginalMessage.hashCode;
}
