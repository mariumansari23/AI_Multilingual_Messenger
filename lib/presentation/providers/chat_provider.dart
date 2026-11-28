import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../core/localization/text_direction_helper.dart';
import '../../data/models/chat_translation_preferences.dart';
import '../../data/models/conversation_model.dart';
import '../../data/models/message_model.dart';
import '../../data/repositories/chat_repository.dart';
import '../../services/translation_service.dart';
import '../../services/voice_storage_service.dart';

/// State management for real-time Firestore chat messages, conversations, and
/// on-device ML Kit translation in the AI Multilingual Messenger.
class ChatProvider extends ChangeNotifier {
  /// Local user ID for fallback attribution.
  static const String defaultCurrentUserId = 'user_me';
  static const String defaultCurrentUserName = 'You';

  /// Default demo peer.
  static const String defaultPeerUserId = 'user_fatima';
  static const String defaultPeerUserName = 'Fatima Zahra';

  String currentUserId;
  String currentUserName;
  String currentUserPreferredLanguage;
  String? currentUserAvatarUrl;

  String peerUserId;
  String peerUserName;
  String peerPreferredLanguage;
  String? peerAvatarUrl;

  final IChatRepository? repository;
  final TranslationService _translationService;
  final VoiceStorageService _voiceStorageService;

  final List<MessageModel> _messages = [];
  final Set<String> _translatingMessageIds = {};
  final Set<String> _autoTranslatedAttemptKeys = {};
  int _translationSequence = 0;
  final Map<String, int> _activeTranslationSeq = {};
  final Set<String> _markingAsReadIds = {};
  final Set<String> _markingDeliveredIds = {};
  final Set<String> _markingSeenIds = {};

  final List<ConversationModel> _conversations = [];
  ConversationModel? _activeConversation;
  ChatTranslationPreferences? _activePreferences;
  bool _autoTranslateIncoming = true;
  String _incomingTargetLanguage = 'en';

  StreamSubscription<List<ConversationModel>>? _conversationsSubscription;
  StreamSubscription<List<MessageModel>>? _messagesSubscription;

  bool _isDisposed = false;
  bool _hasInitializedSession = false;

  /// Monotonically incremented every time the authenticated account changes
  /// or the session is invalidated (e.g., on sign-out).
  /// Stream listeners and in-flight async operations capture this at the point
  /// they start; any event that arrives after a generation change is discarded.
  int _sessionGeneration = 0;

  bool _isLoadingConversations = false;
  bool _isLoadingMessages = false;
  bool _isUploadingVoice = false;
  String? _errorMessage;

  ChatProvider({
    this.currentUserId = defaultCurrentUserId,
    this.currentUserName = defaultCurrentUserName,
    this.currentUserPreferredLanguage = 'en',
    this.currentUserAvatarUrl,
    this.peerUserId = defaultPeerUserId,
    this.peerUserName = defaultPeerUserName,
    this.peerPreferredLanguage = 'ur',
    this.peerAvatarUrl,
    this.repository,
    TranslationService? translationService,
    VoiceStorageService? voiceStorageService,
    bool populateSamples = true,
  })  : _translationService = translationService ?? TranslationService(),
        _voiceStorageService =
            voiceStorageService ?? CloudinaryVoiceStorageService() {
    _incomingTargetLanguage = currentUserPreferredLanguage;
    if (populateSamples) {
      loadSampleMessages();
      _initializeSampleConversation();
    }
  }

  static final Random _random = Random.secure();
  static int _sequenceCounter = 0;

  /// Generates a collision-resistant message ID using microsecond timestamp,
  /// monotonic sequence counter, and secure random entropy.
  static String _generateMessageId() {
    final now = DateTime.now();
    _sequenceCounter = (_sequenceCounter + 1) & 0x7FFFFFFF;
    final rand = _random.nextInt(1000000).toString().padLeft(6, '0');
    return 'msg_${now.microsecondsSinceEpoch}_${_sequenceCounter}_$rand';
  }

  // ── Public getters ─────────────────────────────────────────────────────────

  /// An unmodifiable view of the messages in the active chat.
  List<MessageModel> get messages => List.unmodifiable(_messages);

  /// An unmodifiable view of the conversation list.
  List<ConversationModel> get conversations => List.unmodifiable(_conversations);

  /// The currently active conversation, or null if none selected.
  ConversationModel? get activeConversation => _activeConversation;

  /// Whether the active conversation contains any messages.
  bool get isEmpty => _messages.isEmpty;

  /// Total number of messages in the active conversation.
  int get messageCount => _messages.length;

  /// Saved per-conversation translation preferences for the active chat, if any.
  ChatTranslationPreferences? get activePreferences => _activePreferences;

  /// Whether automatic incoming translation is currently enabled.
  bool get autoTranslateIncoming => _autoTranslateIncoming;

  /// Target language code used when automatically translating incoming messages.
  String get incomingTargetLanguage => _incomingTargetLanguage;

  /// Whether a voice message upload/send is currently in progress.
  bool get isUploadingVoice => _isUploadingVoice;

  /// Whether the conversation list is currently loading from Firestore.
  bool get isLoadingConversations => _isLoadingConversations;

  /// Whether messages for the active conversation are loading from Firestore.
  bool get isLoadingMessages => _isLoadingMessages;

  /// Last error message, if any.
  String? get errorMessage => _errorMessage;

  /// Whether this provider is running in local demo mode (no repository).
  bool get isDemoMode => repository == null;

  /// Clears the current error message and notifies listeners if changed.
  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  /// Returns whether the message with [messageId] is currently being translated.
  bool isMessageTranslating(String messageId) =>
      _translatingMessageIds.contains(messageId);

  // ── User, Lifecycle & Real-Time Streams ───────────────────────────────────

  /// Whether an authenticated chat session has been initialized.
  bool get hasInitializedSession => _hasInitializedSession;

  /// Invalidates the current user's chat session (e.g., on sign-out).
  ///
  /// Increments [_sessionGeneration], cancels active Firestore subscriptions,
  /// clears session-specific state, and resets [currentUserId] so that a
  /// subsequent re-login (even with the same UID) is treated as a fresh session.
  /// Does NOT dispose the provider so it can remain alive at the app root.
  void clearSession() {
    if (!_hasInitializedSession &&
        _conversationsSubscription == null &&
        _messagesSubscription == null &&
        _activeConversation == null &&
        _translationService.cacheSize == 0) {
      return;
    }

    _sessionGeneration++;
    _hasInitializedSession = false;

    _conversationsSubscription?.cancel();
    _conversationsSubscription = null;
    _messagesSubscription?.cancel();
    _messagesSubscription = null;

    _activeConversation = null;
    _activePreferences = null;
    _messages.clear();
    _conversations.clear();
    _translatingMessageIds.clear();
    _autoTranslatedAttemptKeys.clear();
    _activeTranslationSeq.clear();
    _markingAsReadIds.clear();
    _markingDeliveredIds.clear();
    _markingSeenIds.clear();
    _translationService.clearCache();
    _isLoadingConversations = false;
    _isLoadingMessages = false;
    _isUploadingVoice = false;
    _errorMessage = null;

    currentUserId = defaultCurrentUserId;
    currentUserName = defaultCurrentUserName;
    currentUserPreferredLanguage = 'en';
    _incomingTargetLanguage = 'en';
    _autoTranslateIncoming = true;
    currentUserAvatarUrl = null;

    peerUserId = defaultPeerUserId;
    peerUserName = defaultPeerUserName;
    peerPreferredLanguage = 'ur';
    peerAvatarUrl = null;

    notifyListeners();
  }

  /// Initializes Firestore real-time conversation listening for [userId].
  void initializeForUser({
    required String userId,
    required String userName,
    String preferredLanguage = 'en',
    String? avatarUrl,
  }) {
    final isNewSession = !_hasInitializedSession || currentUserId != userId;
    _hasInitializedSession = true;
    currentUserId = userId;
    currentUserName = userName;
    currentUserPreferredLanguage = preferredLanguage;
    currentUserAvatarUrl = avatarUrl;
    if (isNewSession) {
      _incomingTargetLanguage = preferredLanguage;
    }

    if (isNewSession) {
      // Increment session generation BEFORE cancelling subscriptions so that
      // any pending stream events that fire during/after cancel() are discarded
      // by the generation guard in the listener closure.
      _sessionGeneration++;
      _messagesSubscription?.cancel();
      _messagesSubscription = null;
      _activeConversation = null;
      _activePreferences = null;
      _messages.clear();
      _conversations.clear();
      _translatingMessageIds.clear();
      _autoTranslatedAttemptKeys.clear();
      _activeTranslationSeq.clear();
      _markingAsReadIds.clear();
      _markingDeliveredIds.clear();
      _markingSeenIds.clear();
      _translationService.clearCache();
      _isLoadingMessages = false;
      _isUploadingVoice = false;
      _errorMessage = null;
    }

    final repo = repository;
    if (repo == null) {
      if (isNewSession) {
        notifyListeners();
      }
      return;
    }

    if (isNewSession || _conversationsSubscription == null) {
      _isLoadingConversations = true;
      _conversationsSubscription?.cancel();
      // Capture the generation at the moment we subscribe so that events
      // arriving after a subsequent logout or account switch are discarded.
      final subscribedGeneration = _sessionGeneration;
      _conversationsSubscription = repo
          .getConversationsStream(userId)
          .listen(
        (convList) {
          // Drop stale events that belong to a previous session
          if (_sessionGeneration != subscribedGeneration) return;
          _conversations.clear();
          _conversations.addAll(convList);
          _isLoadingConversations = false;
          _errorMessage = null;

          // If there is an active conversation, keep it updated and clear
          // newly arrived unread counts while the user is actively viewing it.
          if (_activeConversation != null) {
            final updatedIdx = _conversations.indexWhere(
              (c) => c.id == _activeConversation!.id,
            );
            if (updatedIdx != -1) {
              _activeConversation = _conversations[updatedIdx];
              if (_activeConversation!.getUnreadCount(userId) > 0) {
                _markActiveConversationAsReadIfNeeded(
                  repo: repo,
                  conversationId: _activeConversation!.id,
                  userId: userId,
                  sessionAtStart: subscribedGeneration,
                );
              }
            }
          }
          notifyListeners();
        },
        onError: (e) {
          if (_sessionGeneration != subscribedGeneration) return;
          debugPrint('getConversationsStream error: $e');
          _isLoadingConversations = false;
          _errorMessage = 'Could not load conversations.';
          notifyListeners();
        },
      );
      notifyListeners();
    }
  }

  /// Updates current user profile details when authenticated user state changes.
  void updateCurrentUser({
    required String userId,
    required String userName,
    String preferredLanguage = 'en',
    String? avatarUrl,
  }) {
    initializeForUser(
      userId: userId,
      userName: userName,
      preferredLanguage: preferredLanguage,
      avatarUrl: avatarUrl,
    );
  }

  /// Sets the active peer contact for messaging.
  void setActivePeer({
    required String peerId,
    required String peerName,
    String peerLanguage = 'en',
    String? peerAvatar,
  }) {
    peerUserId = peerId;
    peerUserName = peerName;
    peerPreferredLanguage = peerLanguage;
    peerAvatarUrl = peerAvatar;
    notifyListeners();
  }

  /// Selects and opens an existing conversation and subscribes to its real-time messages.
  Future<void> openConversation(ConversationModel conversation) async {
    _activeConversation = conversation;
    final targetConversationId = conversation.id;
    final sessionAtStart = _sessionGeneration;
    final peerId = conversation.getPeerId(currentUserId);
    final peerName = conversation.getPeerDisplayName(currentUserId);
    final peerLang = conversation.getPeerPreferredLanguage(currentUserId);
    final peerAvatar = conversation.getPeerAvatarUrl(currentUserId);

    setActivePeer(
      peerId: peerId,
      peerName: peerName,
      peerLanguage: peerLang,
      peerAvatar: peerAvatar,
    );

    _activePreferences = null;
    _autoTranslatedAttemptKeys.clear();
    _incomingTargetLanguage = currentUserPreferredLanguage;
    _autoTranslateIncoming = true;

    final repo = repository;
    if (repo != null) {
      _isLoadingMessages = true;
      _messages.clear();
      notifyListeners();

      _messagesSubscription?.cancel();
      _messagesSubscription = repo
          .getMessagesStream(targetConversationId)
          .listen(
        (newMessages) {
          // Guard: ignore stream events if session changed or active conversation switched
          if (_sessionGeneration != sessionAtStart ||
              _activeConversation?.id != targetConversationId) {
            return;
          }
          final incomingIds = newMessages.map((m) => m.id).toSet();
          final pendingSending = _messages
              .where((m) =>
                  m.status == MessageStatus.sending &&
                  m.chatId == targetConversationId &&
                  !incomingIds.contains(m.id))
              .toList();
          _messages.clear();
          _messages.addAll(newMessages);
          _messages.addAll(pendingSending);
          _isLoadingMessages = false;
          _errorMessage = null;
          notifyListeners();

          // Advance incoming messages through delivered -> seen while active
          _syncIncomingMessageStatuses(
            repo: repo,
            conversationId: targetConversationId,
            userId: currentUserId,
            sessionAtStart: sessionAtStart,
          );

          // Automatically translate incoming foreign-language messages when enabled
          _autoTranslateIncomingMessages(
            newMessages,
            conversationId: targetConversationId,
            sessionAtStart: sessionAtStart,
          );
        },
        onError: (e) {
          if (_sessionGeneration != sessionAtStart ||
              _activeConversation?.id != targetConversationId) {
            return;
          }
          debugPrint('getMessagesStream error: $e');
          _isLoadingMessages = false;
          _errorMessage = 'Could not load messages.';
          notifyListeners();
        },
      );

      // Reset unread count for current user
      _markActiveConversationAsReadIfNeeded(
        repo: repo,
        conversationId: targetConversationId,
        userId: currentUserId,
        sessionAtStart: sessionAtStart,
      );
    }
  }

  /// Cleans up active conversation state when leaving the chat screen without
  /// notifying listeners (safe to call from [State.dispose]).
  void closeActiveConversation() {
    _messagesSubscription?.cancel();
    _messagesSubscription = null;
    _activeConversation = null;
    _activePreferences = null;
    _messages.clear();
    _autoTranslatedAttemptKeys.clear();
    _markingDeliveredIds.clear();
    _markingSeenIds.clear();
    _isLoadingMessages = false;
  }

  /// Updates the active incoming translation settings in memory and, when
  /// [autoTranslateIncoming] is enabled, triggers translation for any
  /// un-translated incoming messages in the active conversation.
  void setIncomingTranslationConfig({
    required String targetLanguageCode,
    required bool autoTranslateIncoming,
  }) {
    final cleanTarget = targetLanguageCode.trim().toLowerCase();
    final changed = _incomingTargetLanguage != cleanTarget ||
        _autoTranslateIncoming != autoTranslateIncoming;
    _incomingTargetLanguage = cleanTarget;
    _autoTranslateIncoming = autoTranslateIncoming;
    if (changed) notifyListeners();
    if (autoTranslateIncoming && _activeConversation != null) {
      _autoTranslateIncomingMessages(
        List<MessageModel>.from(_messages),
        conversationId: _activeConversation!.id,
        sessionAtStart: _sessionGeneration,
      );
    }
  }

  /// Loads per-user per-conversation translation preferences from [repository].
  Future<ChatTranslationPreferences?> loadConversationPreferences(
    String conversationId,
  ) async {
    final repo = repository;
    if (repo == null || currentUserId.isEmpty || conversationId.isEmpty) {
      return null;
    }
    final sessionAtStart = _sessionGeneration;
    try {
      final prefs = await repo.getChatTranslationPreferences(
        userId: currentUserId,
        conversationId: conversationId,
      );
      if (_isDisposed ||
          _sessionGeneration != sessionAtStart ||
          _activeConversation?.id != conversationId) {
        return null;
      }
      _activePreferences = prefs;
      if (prefs != null) {
        _incomingTargetLanguage = prefs.incomingTargetLanguage;
        _autoTranslateIncoming = prefs.autoTranslateIncoming;
        notifyListeners();
        if (prefs.autoTranslateIncoming) {
          _autoTranslateIncomingMessages(
            List<MessageModel>.from(_messages),
            conversationId: conversationId,
            sessionAtStart: sessionAtStart,
          );
        }
      }
      return prefs;
    } catch (e) {
      debugPrint('loadConversationPreferences error: $e');
      return null;
    }
  }

  /// Persists per-user per-conversation translation preferences and applies them
  /// to the active session.
  Future<bool> saveConversationPreferences({
    required String typingLanguage,
    required String incomingTargetLanguage,
    required bool autoTranslateIncoming,
  }) async {
    final conv = _activeConversation;
    if (conv == null || currentUserId.isEmpty) return false;
    final prefs = ChatTranslationPreferences(
      chatId: conv.id,
      myTypingLanguage: typingLanguage.trim().toLowerCase(),
      incomingTargetLanguage: incomingTargetLanguage.trim().toLowerCase(),
      autoTranslateIncoming: autoTranslateIncoming,
      updatedAt: DateTime.now(),
    );
    _activePreferences = prefs;
    setIncomingTranslationConfig(
      targetLanguageCode: prefs.incomingTargetLanguage,
      autoTranslateIncoming: prefs.autoTranslateIncoming,
    );
    final repo = repository;
    if (repo == null) return true;
    final sessionAtStart = _sessionGeneration;
    try {
      await repo.saveChatTranslationPreferences(
        userId: currentUserId,
        preferences: prefs,
      );
      return !_isDisposed && _sessionGeneration == sessionAtStart;
    } catch (e) {
      debugPrint('saveConversationPreferences error: $e');
      return false;
    }
  }

  Future<void> _autoTranslateIncomingMessages(
    List<MessageModel> candidates, {
    required String conversationId,
    required int sessionAtStart,
  }) async {
    if (!_autoTranslateIncoming || _isDisposed) return;
    final target = _incomingTargetLanguage.trim().toLowerCase();
    if (target.isEmpty) return;

    for (final msg in candidates) {
      if (_isDisposed ||
          _sessionGeneration != sessionAtStart ||
          _activeConversation?.id != conversationId) {
        return;
      }
      if (msg.senderId == currentUserId) continue;
      if (msg.isAudio && !msg.hasTranscript) continue;
      if (msg.originalLanguage == target) continue;
      if (msg.targetLanguage == target && msg.hasTranslation) continue;
      if (_translatingMessageIds.contains(msg.id)) continue;

      final attemptKey = '${msg.id}::$target';
      if (_autoTranslatedAttemptKeys.contains(attemptKey)) continue;
      _autoTranslatedAttemptKeys.add(attemptKey);

      await translateMessage(msg.id, targetLanguageCode: target);
    }
  }

  /// Advances local message [messageId] to [nextStatus] only if it moves forward
  /// in the [MessageStatus] lifecycle (`sending` < `sent` < `delivered` < `seen`).
  bool _advanceLocalMessageStatus(String messageId, MessageStatus nextStatus) {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final current = _messages[idx];
    if (nextStatus.index <= current.status.index) return false;
    _messages[idx] = current.copyWith(status: nextStatus);
    return true;
  }

  bool _canSyncActiveConversationStatus({
    required String conversationId,
    required String userId,
    required int sessionAtStart,
  }) {
    return !_isDisposed &&
        _sessionGeneration == sessionAtStart &&
        userId.isNotEmpty &&
        conversationId.isNotEmpty &&
        currentUserId == userId &&
        _activeConversation?.id == conversationId;
  }

  Future<void> _syncIncomingMessageStatuses({
    required IChatRepository repo,
    required String conversationId,
    required String userId,
    required int sessionAtStart,
  }) async {
    if (!_canSyncActiveConversationStatus(
      conversationId: conversationId,
      userId: userId,
      sessionAtStart: sessionAtStart,
    )) {
      return;
    }

    final toDeliverIds = _messages
        .where((m) =>
            m.receiverId == userId &&
            m.status == MessageStatus.sent &&
            !_markingDeliveredIds.contains(m.id))
        .map((m) => m.id)
        .toList();

    if (toDeliverIds.isNotEmpty) {
      _markingDeliveredIds.addAll(toDeliverIds);
      try {
        await repo.updateMessagesStatus(
          conversationId: conversationId,
          messageIds: toDeliverIds,
          status: MessageStatus.delivered,
        );
        if (_canSyncActiveConversationStatus(
          conversationId: conversationId,
          userId: userId,
          sessionAtStart: sessionAtStart,
        )) {
          var changed = false;
          for (final id in toDeliverIds) {
            if (_advanceLocalMessageStatus(id, MessageStatus.delivered)) {
              changed = true;
            }
          }
          if (changed) notifyListeners();
        }
      } catch (e) {
        debugPrint('updateMessagesStatus(delivered) error: $e');
      } finally {
        _markingDeliveredIds.removeAll(toDeliverIds);
      }
    }

    await _markDeliveredMessagesAsSeen(
      repo: repo,
      conversationId: conversationId,
      userId: userId,
      sessionAtStart: sessionAtStart,
    );
  }

  Future<void> _markDeliveredMessagesAsSeen({
    required IChatRepository repo,
    required String conversationId,
    required String userId,
    required int sessionAtStart,
  }) async {
    if (!_canSyncActiveConversationStatus(
      conversationId: conversationId,
      userId: userId,
      sessionAtStart: sessionAtStart,
    )) {
      return;
    }

    final toSeenIds = _messages
        .where((m) =>
            m.receiverId == userId &&
            m.status == MessageStatus.delivered &&
            !_markingSeenIds.contains(m.id))
        .map((m) => m.id)
        .toList();

    if (toSeenIds.isEmpty) return;

    _markingSeenIds.addAll(toSeenIds);
    try {
      await repo.updateMessagesStatus(
        conversationId: conversationId,
        messageIds: toSeenIds,
        status: MessageStatus.seen,
      );
      if (_canSyncActiveConversationStatus(
        conversationId: conversationId,
        userId: userId,
        sessionAtStart: sessionAtStart,
      )) {
        var changed = false;
        for (final id in toSeenIds) {
          if (_advanceLocalMessageStatus(id, MessageStatus.seen)) {
            changed = true;
          }
        }
        if (changed) notifyListeners();
      }
    } catch (e) {
      debugPrint('updateMessagesStatus(seen) error: $e');
    } finally {
      _markingSeenIds.removeAll(toSeenIds);
    }
  }

  void _markActiveConversationAsReadIfNeeded({
    required IChatRepository repo,
    required String conversationId,
    required String userId,
    required int sessionAtStart,
  }) {
    if (_isDisposed ||
        _sessionGeneration != sessionAtStart ||
        userId.isEmpty ||
        conversationId.isEmpty ||
        currentUserId != userId ||
        _activeConversation?.id != conversationId) {
      return;
    }

    _markDeliveredMessagesAsSeen(
      repo: repo,
      conversationId: conversationId,
      userId: userId,
      sessionAtStart: sessionAtStart,
    );

    if (_markingAsReadIds.contains(conversationId)) {
      return;
    }

    _markingAsReadIds.add(conversationId);
    repo
        .markConversationAsRead(
          conversationId: conversationId,
          currentUserId: userId,
        )
        .catchError((e) {
      debugPrint('markConversationAsRead error: $e');
    }).whenComplete(() {
      _markingAsReadIds.remove(conversationId);
    });
  }

  /// Starts or opens a 1-to-1 conversation with the given contact.
  ///
  /// Throws [StateError] if the account session changes while awaiting
  /// [IChatRepository.getOrCreateConversation], preventing a previous user's
  /// conversation from being opened in the new user's session.
  Future<ConversationModel> startConversationWithUser({
    required String peerId,
    required String peerName,
    String peerLanguage = 'en',
    String? avatarUrl,
  }) async {
    final canonicalId =
        ConversationModel.getCanonicalId(currentUserId, peerId);

    final repo = repository;
    // If repository is available, get or create in Firestore
    if (repo != null) {
      // Finding #2: snapshot the session generation before the async gap so we
      // can detect an account switch that occurred while the network call was
      // in-flight and abort before touching provider state.
      final sessionAtStart = _sessionGeneration;

      _isLoadingMessages = true;
      _errorMessage = null;
      notifyListeners();

      final currentDetails = <String, dynamic>{
        'displayName': currentUserName,
        'preferredLanguage': currentUserPreferredLanguage,
      };
      if (currentUserAvatarUrl != null) {
        currentDetails['avatarUrl'] = currentUserAvatarUrl;
      }

      final peerDetails = <String, dynamic>{
        'displayName': peerName,
        'preferredLanguage': peerLanguage,
      };
      if (avatarUrl != null) {
        peerDetails['avatarUrl'] = avatarUrl;
      }

      try {
        final conv = await repo.getOrCreateConversation(
          currentUserId: currentUserId,
          peerUserId: peerId,
          currentUserDetails: currentDetails,
          peerUserDetails: peerDetails,
        );

        // Guard: account may have changed or logged out while awaiting the network call.
        // Abort to avoid opening a previous session's conversation in the new session.
        if (_isDisposed || _sessionGeneration != sessionAtStart) {
          // Do not call notifyListeners() or overwrite _isLoadingMessages — the new
          // session's clearSession()/initializeForUser() manages its own state.
          throw StateError(
            'Account session changed during startConversationWithUser; '
            'aborting to prevent cross-session data exposure.',
          );
        }

        await openConversation(conv);
        return conv;
      } catch (e) {
        if (_isDisposed || _sessionGeneration != sessionAtStart) {
          rethrow;
        }
        debugPrint('startConversationWithUser error: $e');
        _isLoadingMessages = false;
        _errorMessage = 'Could not start conversation. Please try again.';
        notifyListeners();
        rethrow;
      }
    }

    // In-memory fallback
    final existingIndex =
        _conversations.indexWhere((c) => c.id == canonicalId);
    if (existingIndex != -1) {
      final existing = _conversations[existingIndex];
      await openConversation(existing);
      return existing;
    }

    final fallbackCurrentDetails = <String, dynamic>{
      'displayName': currentUserName,
      'preferredLanguage': currentUserPreferredLanguage,
    };
    if (currentUserAvatarUrl != null) {
      fallbackCurrentDetails['avatarUrl'] = currentUserAvatarUrl;
    }

    final fallbackPeerDetails = <String, dynamic>{
      'displayName': peerName,
      'preferredLanguage': peerLanguage,
    };
    if (avatarUrl != null) {
      fallbackPeerDetails['avatarUrl'] = avatarUrl;
    }

    final newConv = ConversationModel.create(
      currentUserId: currentUserId,
      peerUserId: peerId,
      currentUserDetails: fallbackCurrentDetails,
      peerUserDetails: fallbackPeerDetails,
    );

    _conversations.insert(0, newConv);
    await openConversation(newConv);
    notifyListeners();
    return newConv;
  }

  // ── Message Operations ─────────────────────────────────────────────────────

  /// Sends a new outgoing text message from the current user in [languageCode].
  Future<bool> sendMessage(String content, {required String languageCode}) async {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) return false;

    final now = DateTime.now();
    final id = _generateMessageId();
    final chatId = _activeConversation?.id ??
        ConversationModel.getCanonicalId(currentUserId, peerUserId);
    final sessionAtStart = _sessionGeneration;

    final repo = repository;
    final newMessage = MessageModel.create(
      id: id,
      chatId: chatId,
      senderId: currentUserId,
      senderName: currentUserName,
      receiverId: peerUserId,
      originalContent: cleanContent,
      originalLanguage: languageCode,
      status: repo != null ? MessageStatus.sending : MessageStatus.sent,
      timestamp: now,
    );

    // Optimistically add to local messages with sending status when persisting
    if (repo == null || !_messages.any((m) => m.id == id)) {
      _messages.add(newMessage);
    }

    // Save previous conversation state for rollback if repository persistence fails
    ConversationModel? previousConvState;
    if (_activeConversation != null) {
      final convIndex =
          _conversations.indexWhere((c) => c.id == _activeConversation!.id);
      if (convIndex != -1) {
        previousConvState = _conversations[convIndex];
        final updatedConv = _conversations[convIndex].copyWith(
          lastMessageContent: cleanContent,
          lastMessageSenderId: currentUserId,
          lastMessageId: id,
          lastMessageTimestamp: now,
          updatedAt: now,
        );
        _conversations[convIndex] = updatedConv;
        _activeConversation = updatedConv;
      }
    }

    notifyListeners();

    if (repo != null) {
      try {
        // Persist with sent status; sending remains optimistic local-only
        await repo.sendMessage(
          message: newMessage.copyWith(status: MessageStatus.sent),
        );
        if (!_isDisposed && _sessionGeneration == sessionAtStart) {
          final statusUpdated =
              _advanceLocalMessageStatus(id, MessageStatus.sent);
          final errorCleared = _errorMessage != null;
          if (errorCleared) {
            _errorMessage = null;
          }
          if (statusUpdated || errorCleared) {
            notifyListeners();
          }
        }
        return true;
      } catch (e) {
        debugPrint('sendMessage error: $e');

        // Skip state mutations if provider was disposed or session changed during the await
        if (_isDisposed || _sessionGeneration != sessionAtStart) return false;

        _errorMessage = 'Failed to send message.';

        // Safe message rollback: remove only the failed optimistic message
        _messages.removeWhere((m) => m.id == id);

        // Safe conversation rollback: revert ONLY if no newer message was sent concurrently
        if (previousConvState != null) {
          final convIndex =
              _conversations.indexWhere((c) => c.id == previousConvState!.id);
          if (convIndex != -1 && _conversations[convIndex].lastMessageId == id) {
            _conversations[convIndex] = previousConvState;
            if (_activeConversation?.id == previousConvState.id) {
              _activeConversation = previousConvState;
            }
          }
        }

        notifyListeners();
        return false;
      }
    }
    return true;
  }

  /// Uploads and sends a voice message (`MessageType.audio`) in [languageCode].
  ///
  /// When [transcript] is provided (e.g. from live STT during recording), it is
  /// attached as metadata so receivers can read and translate it.
  Future<bool> sendVoiceMessage({
    required List<int> audioBytes,
    required int durationMs,
    required String languageCode,
    String? transcript,
    String? localFilePath,
  }) async {
    if (audioBytes.isEmpty) {
      _errorMessage = 'Voice recording is empty.';
      notifyListeners();
      return false;
    }

    final cleanTranscript = transcript?.trim();
    final previewContent = (cleanTranscript != null && cleanTranscript.isNotEmpty)
        ? cleanTranscript
        : 'Voice message';

    final now = DateTime.now();
    final id = _generateMessageId();
    final chatId = _activeConversation?.id ??
        ConversationModel.getCanonicalId(currentUserId, peerUserId);
    final repo = repository;
    final sessionAtStart = _sessionGeneration;

    _isUploadingVoice = true;
    _errorMessage = null;
    notifyListeners();

    String audioUrl;
    if (repo != null) {
      try {
        audioUrl = await _voiceStorageService.uploadAudio(
          bytes: audioBytes,
          filename: '$id.m4a',
        );
      } catch (e) {
        debugPrint('sendVoiceMessage upload error: $e');
        if (_isDisposed || _sessionGeneration != sessionAtStart) return false;
        _isUploadingVoice = false;
        _errorMessage = 'Failed to upload voice message. Please retry.';
        notifyListeners();
        return false;
      }
    } else {
      audioUrl = localFilePath ?? 'local://$id.m4a';
    }

    if (_isDisposed || _sessionGeneration != sessionAtStart) return false;
    _isUploadingVoice = false;

    final newMessage = MessageModel.create(
      id: id,
      chatId: chatId,
      senderId: currentUserId,
      senderName: currentUserName,
      receiverId: peerUserId,
      type: MessageType.audio,
      originalContent: previewContent,
      originalLanguage: languageCode,
      status: repo != null ? MessageStatus.sending : MessageStatus.sent,
      timestamp: now,
      audioUrl: audioUrl,
      audioDurationMs: durationMs,
      transcript: (cleanTranscript != null && cleanTranscript.isNotEmpty)
          ? cleanTranscript
          : null,
    );

    ConversationModel? previousConvState;
    if (_activeConversation != null) {
      final convIndex =
          _conversations.indexWhere((c) => c.id == _activeConversation!.id);
      if (convIndex != -1) {
        previousConvState = _conversations[convIndex];
        final updatedConv = previousConvState.copyWith(
          lastMessageContent: 'Voice message',
          lastMessageSenderId: currentUserId,
          lastMessageId: id,
          lastMessageTimestamp: now,
          updatedAt: now,
        );
        _conversations[convIndex] = updatedConv;
        _activeConversation = updatedConv;
      }
    }

    _messages.add(newMessage);
    notifyListeners();

    if (repo != null) {
      try {
        await repo.sendMessage(message: newMessage);
        if (_isDisposed || _sessionGeneration != sessionAtStart) return false;
        final idx = _messages.indexWhere((m) => m.id == id);
        if (idx != -1 && _messages[idx].status == MessageStatus.sending) {
          _messages[idx] = _messages[idx].copyWith(status: MessageStatus.sent);
          notifyListeners();
        }
        return true;
      } catch (e) {
        debugPrint('sendVoiceMessage persist error: $e');
        if (_isDisposed || _sessionGeneration != sessionAtStart) return false;
        _errorMessage = 'Failed to send voice message.';
        _messages.removeWhere((m) => m.id == id);
        if (previousConvState != null) {
          final convIndex =
              _conversations.indexWhere((c) => c.id == previousConvState!.id);
          if (convIndex != -1 && _conversations[convIndex].lastMessageId == id) {
            _conversations[convIndex] = previousConvState;
            if (_activeConversation?.id == previousConvState.id) {
              _activeConversation = previousConvState;
            }
          }
        }
        notifyListeners();
        return false;
      }
    }
    return true;
  }

  /// Simulates receiving an incoming message from the peer in [languageCode].
  void receiveMessage({
    required String content,
    required String languageCode,
    String? senderName,
  }) {
    final cleanContent = content.trim();
    if (cleanContent.isEmpty) return;

    final now = DateTime.now();
    final id = _generateMessageId();
    final chatId = _activeConversation?.id ??
        ConversationModel.getCanonicalId(currentUserId, peerUserId);

    final newMessage = MessageModel.create(
      id: id,
      chatId: chatId,
      senderId: peerUserId,
      senderName: senderName ?? peerUserName,
      receiverId: currentUserId,
      originalContent: cleanContent,
      originalLanguage: languageCode,
      status: MessageStatus.sent,
      timestamp: now,
    );

    _messages.add(newMessage);

    if (_activeConversation != null) {
      final convIndex =
          _conversations.indexWhere((c) => c.id == _activeConversation!.id);
      if (convIndex != -1) {
        final updatedConv = _conversations[convIndex].copyWith(
          lastMessageContent: cleanContent,
          lastMessageSenderId: peerUserId,
          lastMessageId: id,
          lastMessageTimestamp: now,
          updatedAt: now,
        );
        _conversations[convIndex] = updatedConv;
        _activeConversation = updatedConv;
      }
    }

    notifyListeners();
  }

  /// Translates a single message with [messageId] into [targetLanguageCode].
  ///
  /// Returns `true` only if both ML Kit translation AND Firestore persistence
  /// succeed. Returns `false` if either step fails.
  ///
  /// **Important:** If Firestore persistence fails, the translated text is
  /// still applied in memory so the user sees the result immediately. The
  /// return value signals whether the translation was durably saved.
  Future<bool> translateMessage(
    String messageId, {
    required String targetLanguageCode,
  }) async {
    final index = _messages.indexWhere((m) => m.id == messageId);
    if (index == -1) return false;

    final message = _messages[index];
    final cleanTarget = targetLanguageCode.trim().toLowerCase();
    final textToTranslate = message.isAudio
        ? (message.transcript ?? '').trim()
        : message.originalContent;

    if (textToTranslate.isEmpty) {
      return false;
    }

    // Deduplication check: Already translated to this target language
    if (message.targetLanguage == cleanTarget && message.hasTranslation) {
      return true;
    }

    // No translation needed if message is already in target language
    if (message.originalLanguage == cleanTarget) {
      return true;
    }

    final sessionAtStart = _sessionGeneration;
    final seq = ++_translationSequence;
    _activeTranslationSeq[messageId] = seq;
    _translatingMessageIds.add(messageId);
    notifyListeners();

    try {
      final translated = await _translationService.translateText(
        text: textToTranslate,
        sourceLanguageCode: message.originalLanguage,
        targetLanguageCode: cleanTarget,
      );

      // Skip mutations if provider was disposed, session changed, or a newer
      // translation request for this message superseded this one.
      if (_isDisposed ||
          _sessionGeneration != sessionAtStart ||
          _activeTranslationSeq[messageId] != seq) {
        return false;
      }

      final isRtl = TextDirectionHelper.isRTL(cleanTarget);
      final updatedMessage = message.copyWith(
        translatedContent: translated,
        targetLanguage: cleanTarget,
        targetDirection: isRtl ? 'rtl' : 'ltr',
      );
      final currentIndex = _messages.indexWhere((m) => m.id == messageId);
      if (currentIndex != -1) {
        _messages[currentIndex] = updatedMessage;
      }

      // Finding #4: await the Firestore write so a failure is accurately
      // reflected in the return value. The in-memory update above is kept
      // regardless so the user sees the translation immediately.
      final repo = repository;
      if (repo != null) {
        try {
          await repo.updateMessageTranslation(
            conversationId: message.chatId,
            messageId: messageId,
            translatedContent: translated,
            targetLanguage: cleanTarget,
            targetDirection: isRtl ? 'rtl' : 'ltr',
          );
          if (_isDisposed ||
              _sessionGeneration != sessionAtStart ||
              _activeTranslationSeq[messageId] != seq) {
            return false;
          }
        } catch (e) {
          debugPrint('updateMessageTranslation persistence error: $e');
          // In-memory translation is already applied; return false to signal
          // that the translation was NOT durably saved to Firestore.
          return false;
        }
      }

      return true;
    } catch (_) {
      return false;
    } finally {
      if (_sessionGeneration == sessionAtStart &&
          _activeTranslationSeq[messageId] == seq) {
        _activeTranslationSeq.remove(messageId);
        _translatingMessageIds.remove(messageId);
        notifyListeners();
      }
    }
  }

  /// Translates all conversation messages into [targetLanguageCode].
  Future<int> translateConversation({required String targetLanguageCode}) async {
    final cleanTarget = targetLanguageCode.trim().toLowerCase();
    final sessionAtStart = _sessionGeneration;
    int count = 0;

    for (final message in List<MessageModel>.from(_messages)) {
      if (_isDisposed || _sessionGeneration != sessionAtStart) break;
      if (message.originalLanguage != cleanTarget &&
          !(message.targetLanguage == cleanTarget && message.hasTranslation)) {
        final success = await translateMessage(
          message.id,
          targetLanguageCode: cleanTarget,
        );
        if (success) count++;
      }
    }

    return count;
  }

  /// Clears all messages to allow testing the empty chat state in demo mode.
  void clearMessages() {
    if (!isDemoMode) return;
    _messages.clear();
    _translatingMessageIds.clear();
    if (_activeConversation != null) {
      final idx =
          _conversations.indexWhere((c) => c.id == _activeConversation!.id);
      if (idx != -1) {
        _conversations[idx] = _conversations[idx].copyWith(
          lastMessageContent: '',
          lastMessageTimestamp: DateTime.now(),
        );
      }
    }
    notifyListeners();
  }

  /// Populates sample received messages in English (LTR), Urdu (RTL), and Arabic (RTL)
  /// to demonstrate multilingual conversation and script directionality in demo mode.
  void loadSampleMessages() {
    if (!isDemoMode) return;
    _messages.clear();
    _translatingMessageIds.clear();

    final now = DateTime.now();

    _messages.addAll([
      // 1. English (LTR) received message
      MessageModel.create(
        id: 'sample_en_1',
        chatId: 'chat_${currentUserId}_$peerUserId',
        senderId: peerUserId,
        senderName: peerUserName,
        receiverId: currentUserId,
        originalContent: 'Hello! Welcome to the AI Multilingual Messenger.',
        originalLanguage: 'en',
        status: MessageStatus.sent,
        timestamp: now.subtract(const Duration(minutes: 5)),
      ),

      // 2. Urdu (RTL) received message
      MessageModel.create(
        id: 'sample_ur_2',
        chatId: 'chat_${currentUserId}_$peerUserId',
        senderId: peerUserId,
        senderName: peerUserName,
        receiverId: currentUserId,
        originalContent: 'آپ کا کیا حال ہے؟ کیا آپ خیریت سے ہیں؟',
        originalLanguage: 'ur',
        status: MessageStatus.sent,
        timestamp: now.subtract(const Duration(minutes: 3)),
      ),

      // 3. Arabic (RTL) received message
      MessageModel.create(
        id: 'sample_ar_3',
        chatId: 'chat_${currentUserId}_$peerUserId',
        senderId: peerUserId,
        senderName: peerUserName,
        receiverId: currentUserId,
        originalContent: 'مرحباً! أتمنى لك يوماً سعيداً وموفقاً في دراستك.',
        originalLanguage: 'ar',
        status: MessageStatus.sent,
        timestamp: now.subtract(const Duration(minutes: 1)),
      ),
    ]);

    // Ensure sample conversation exists and mirrors the latest snippet
    if (_conversations.isEmpty) {
      _initializeSampleConversation();
    } else {
      final idx = _conversations
          .indexWhere((c) => c.getPeerId(currentUserId) == peerUserId);
      if (idx != -1) {
        _conversations[idx] = _conversations[idx].copyWith(
          lastMessageContent: _messages.last.originalContent,
          lastMessageSenderId: _messages.last.senderId,
          lastMessageId: _messages.last.id,
          lastMessageTimestamp: _messages.last.timestamp,
        );
      }
    }

    notifyListeners();
  }

  void _initializeSampleConversation() {
    final sampleConv = ConversationModel.create(
      currentUserId: currentUserId,
      peerUserId: peerUserId,
      currentUserDetails: {
        'displayName': currentUserName,
        'preferredLanguage': 'en',
      },
      peerUserDetails: {
        'displayName': peerUserName,
        'preferredLanguage': 'ur',
      },
      lastMessageContent:
          _messages.isNotEmpty ? _messages.last.originalContent : '',
      lastMessageSenderId:
          _messages.isNotEmpty ? _messages.last.senderId : peerUserId,
      lastMessageId:
          _messages.isNotEmpty ? _messages.last.id : null,
      timestamp:
          _messages.isNotEmpty ? _messages.last.timestamp : DateTime.now(),
    );
    _conversations.clear();
    _conversations.add(sampleConv);
    _activeConversation = sampleConv;
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _conversationsSubscription?.cancel();
    _conversationsSubscription = null;
    _messagesSubscription?.cancel();
    _messagesSubscription = null;
    super.dispose();
  }
}
