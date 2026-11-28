import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'package:ai_multilingual_messenger/data/models/conversation_model.dart';
import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/services/translation_service.dart';
import '../../helpers/mock_auth_repository.dart';
import '../../helpers/mock_chat_repository.dart';

/// [MockChatRepository] subclass that keeps a list of broadcast controllers per
/// userId so tests can count subscriptions and deterministically push a late
/// event onto an earlier subscription even after same-UID re-login.
class _PerUserStreamMockRepo extends MockChatRepository {
  final Map<String, List<StreamController<List<ConversationModel>>>>
      _perUserControllers = {};

  @override
  Stream<List<ConversationModel>> getConversationsStream(String userId) {
    final controller = StreamController<List<ConversationModel>>.broadcast();
    _perUserControllers.putIfAbsent(userId, () => []).add(controller);
    return controller.stream;
  }

  List<StreamController<List<ConversationModel>>> controllersForUser(
    String userId,
  ) =>
      _perUserControllers[userId] ?? const [];

  void emitConversationsForUser(String userId, List<ConversationModel> list) {
    final listForUser = _perUserControllers[userId];
    if (listForUser != null && listForUser.isNotEmpty) {
      listForUser.last.add(list);
    }
  }

  @override
  void dispose() {
    for (final list in _perUserControllers.values) {
      for (final c in list) {
        c.close();
      }
    }
    super.dispose();
  }
}

/// A controllable fake [TranslationEngine] for unit tests.
/// Each call to [translateText] waits for the next value added via [complete].
class _FakeTranslationEngine implements TranslationEngine {
  // Queue of completers, one per pending translateText call.
  final _completers = <Completer<String>>[];

  /// Resolve the next pending [translateText] call with [result].
  void complete(String result) {
    if (_completers.isNotEmpty) {
      _completers.removeAt(0).complete(result);
    }
  }

  @override
  Future<bool> isModelDownloaded(TranslateLanguage language) async => true;

  @override
  Future<bool> downloadModel(TranslateLanguage language,
          {bool isWifiRequired = false}) async =>
      true;

  @override
  Future<bool> deleteModel(TranslateLanguage language) async => true;

  @override
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  }) {
    final completer = Completer<String>();
    _completers.add(completer);
    return completer.future;
  }
}

void main() {
  late MockChatRepository mockRepo;
  late ChatProvider provider;

  setUp(() {
    mockRepo = MockChatRepository();
    provider = ChatProvider(
      repository: mockRepo,
      populateSamples: false,
    );
  });

  tearDown(() {
    provider.dispose();
    mockRepo.dispose();
  });

  group('ChatProvider with MockChatRepository', () {
    test('initializeForUser subscribes to conversations stream', () async {
      // Seed a conversation for user_alice
      await mockRepo.getOrCreateConversation(
        currentUserId: 'user_alice',
        peerUserId: 'user_bob',
        currentUserDetails: {'displayName': 'Alice'},
        peerUserDetails: {'displayName': 'Bob'},
      );

      provider.initializeForUser(
        userId: 'user_alice',
        userName: 'Alice',
      );

      // Wait for stream event to propagate
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(provider.conversations.length, equals(1));
      expect(provider.conversations.first.id, equals('user_alice_user_bob'));
      expect(provider.isLoadingConversations, isFalse);
    });

    test('startConversationWithUser creates and opens conversation in repository', () async {
      provider.initializeForUser(
        userId: 'user_carol',
        userName: 'Carol',
      );

      final conv = await provider.startConversationWithUser(
        peerId: 'user_dave',
        peerName: 'Dave',
        peerLanguage: 'es',
        avatarUrl: 'https://example.com/dave.jpg',
      );

      expect(conv.id, equals('user_carol_user_dave'));
      expect(provider.activeConversation?.id, equals('user_carol_user_dave'));
      expect(provider.peerUserId, equals('user_dave'));
      expect(provider.peerUserName, equals('Dave'));
      expect(provider.peerAvatarUrl, equals('https://example.com/dave.jpg'));

      // Check stored in repo
      final stored = mockRepo.storedConversation('user_carol_user_dave');
      expect(stored, isNotNull);
      expect(stored!.getPeerDisplayName('user_carol'), equals('Dave'));
    });

    test('sendMessage persists message to repository', () async {
      provider.initializeForUser(
        userId: 'user_sender',
        userName: 'Sender',
      );

      await provider.startConversationWithUser(
        peerId: 'user_receiver',
        peerName: 'Receiver',
        peerLanguage: 'en',
      );

      final success = await provider.sendMessage('Test repository send', languageCode: 'en');
      expect(success, isTrue);

      final storedMsgs = mockRepo.storedMessages('user_receiver_user_sender');
      expect(storedMsgs.length, equals(1));
      expect(storedMsgs.first.originalContent, equals('Test repository send'));
      expect(storedMsgs.first.senderId, equals('user_sender'));
    });

    test('sendMessage handles repository failure gracefully', () async {
      provider.initializeForUser(
        userId: 'user_err_sender',
        userName: 'Err Sender',
      );

      await provider.startConversationWithUser(
        peerId: 'user_err_peer',
        peerName: 'Peer',
      );

      mockRepo.shouldFailNextSendMessage = true;

      final success = await provider.sendMessage('This should fail', languageCode: 'en');
      expect(success, isFalse);
      expect(provider.errorMessage, equals('Failed to send message.'));
    });

    test('openConversation resets unread count for current user', () async {
      final conv = await mockRepo.getOrCreateConversation(
        currentUserId: 'u_unread_1',
        peerUserId: 'u_unread_2',
        currentUserDetails: {},
        peerUserDetails: {},
      );

      // u_unread_1 sends to u_unread_2 -> unreadCount for u_unread_2 is 1
      provider.initializeForUser(
        userId: 'u_unread_1',
        userName: 'U1',
      );
      await provider.openConversation(conv);
      await provider.sendMessage('Hey', languageCode: 'en');

      expect(mockRepo.storedConversation(conv.id)!.getUnreadCount('u_unread_2'), equals(1));

      // Now u_unread_2 logs in and opens conversation
      final provider2 = ChatProvider(
        repository: mockRepo,
        populateSamples: false,
      );
      provider2.initializeForUser(
        userId: 'u_unread_2',
        userName: 'U2',
      );
      await provider2.openConversation(conv);

      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(mockRepo.storedConversation(conv.id)!.getUnreadCount('u_unread_2'), equals(0));
      provider2.dispose();
    });

    test('translateMessage targets message chatId even if active conversation switched', () async {
      // Use a controllable fake engine so we can pause translation mid-flight.
      final fakeEngine = _FakeTranslationEngine();
      final fakeService = TranslationService(engine: fakeEngine);
      final localRepo = MockChatRepository();
      final localProvider = ChatProvider(
        repository: localRepo,
        translationService: fakeService,
        populateSamples: false,
      );
      addTearDown(() {
        localProvider.dispose();
        localRepo.dispose();
      });

      localProvider.initializeForUser(userId: 'u_user', userName: 'User');

      final conv1 = await localProvider.startConversationWithUser(
        peerId: 'u_peer1',
        peerName: 'Peer 1',
      );
      await localProvider.sendMessage('Hello Peer 1', languageCode: 'en');

      // Let stream microtask fire so _messages is populated.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(localProvider.messages, isNotEmpty,
          reason: 'messages must be populated before we can translate');

      final msg1 = localProvider.messages.first;

      // Start translation — it will block inside fakeEngine.translateText()
      // until we call fakeEngine.complete().
      final translateFuture = localProvider.translateMessage(
        msg1.id,
        targetLanguageCode: 'ur',
      );

      // Let translateMessage reach the await inside _translationService.translateText
      await Future<void>.delayed(Duration.zero);

      // Switch to a different conversation while translation is still in-flight.
      final conv2 = await localProvider.startConversationWithUser(
        peerId: 'u_peer2',
        peerName: 'Peer 2',
      );
      expect(localProvider.activeConversation?.id, equals(conv2.id));

      // Now release the blocked translation with a fake Urdu result.
      fakeEngine.complete('ہیلو Peer 1');
      await translateFuture;

      // updateMessageTranslation must have been called on conv1, NOT conv2.
      final storedInConv1 = localRepo.storedMessages(conv1.id);
      expect(storedInConv1, isNotEmpty,
          reason: 'conv1 should still have its message');
      expect(storedInConv1.first.hasTranslation, isTrue,
          reason: 'translation must be persisted to conv1');
      expect(storedInConv1.first.targetLanguage, equals('ur'));
    });

    test('account switching clears active conversation and isolates message data', () async {
      provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      final convAlice = await provider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );
      await provider.sendMessage('Private Alice message', languageCode: 'en');
      await Future<void>.delayed(const Duration(milliseconds: 30));

      expect(provider.activeConversation?.id, equals(convAlice.id));
      expect(provider.messages, isNotEmpty);

      // Now switch to user_charlie
      provider.initializeForUser(userId: 'user_charlie', userName: 'Charlie');

      expect(provider.activeConversation, isNull,
          reason: 'Active conversation must be reset on account switch');
      expect(provider.messages, isEmpty,
          reason: 'Messages must be cleared to prevent cross-account leak');
      expect(provider.currentUserId, equals('user_charlie'));
    });

    test('sendMessage failure rolls back optimistic message and restores previous preview', () async {
      provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      await provider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );

      // First message succeeds
      final ok1 = await provider.sendMessage('Message 1', languageCode: 'en');
      expect(ok1, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.messages.length, equals(1));
      expect(provider.activeConversation?.lastMessageContent, equals('Message 1'));

      // Next message fails in repository
      mockRepo.shouldFailNextSendMessage = true;
      final ok2 = await provider.sendMessage('Message 2 that fails', languageCode: 'en');
      expect(ok2, isFalse);

      // The failed message must be rolled back from messages list
      expect(provider.messages.length, equals(1));
      expect(provider.messages.first.originalContent, equals('Message 1'));

      // The preview must be restored to Message 1
      expect(provider.activeConversation?.lastMessageContent, equals('Message 1'));
      expect(provider.errorMessage, equals('Failed to send message.'));
    });

    test('sendMessage failure rollback does not clobber newer conversation preview from concurrent send', () async {
      provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      final conv = await provider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );

      // Simulate a newer conversation state already committed
      final updatedConv = conv.copyWith(
        lastMessageContent: 'Newer message from elsewhere',
        lastMessageId: 'msg_newer_123',
      );
      mockRepo.emitConversations([updatedConv]);
      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Attempt to send a message that fails
      mockRepo.shouldFailNextSendMessage = true;
      final ok = await provider.sendMessage('Failing message', languageCode: 'en');
      expect(ok, isFalse);

      // Conversation preview must NOT be reverted to null or stale since lastMessageId does not match the failed ID
      expect(provider.activeConversation?.lastMessageContent, equals('Newer message from elsewhere'));
    });

    test('message ID generation is unique across rapid consecutive sends', () async {
      provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      await provider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );

      // Send 50 messages rapidly
      final ids = <String>{};
      for (int i = 0; i < 50; i++) {
        await provider.sendMessage('Rapid message $i', languageCode: 'en');
      }

      // Allow stream microtasks to propagate all messages to the local list
      await Future<void>.delayed(const Duration(milliseconds: 50));

      for (final msg in provider.messages) {
        ids.add(msg.id);
      }

      expect(ids.length, equals(50),
          reason: 'All 50 generated message IDs must be unique');
    });

    test('rapid conversation switching ignores stale stream emissions from earlier conversation', () async {
      provider.initializeForUser(userId: 'user_alice', userName: 'Alice');

      final conv1 = await provider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );
      final conv2 = await provider.startConversationWithUser(
        peerId: 'user_charlie',
        peerName: 'Charlie',
      );

      expect(provider.activeConversation?.id, equals(conv2.id));

      // Emit a message for conv1 after conv2 is active
      final now = DateTime.now();
      mockRepo.emitMessages(conv1.id, [
        MessageModel.create(
          id: 'stale_msg_1',
          chatId: conv1.id,
          senderId: 'user_bob',
          senderName: 'Bob',
          receiverId: 'user_alice',
          originalContent: 'Stale message from conv1',
          originalLanguage: 'en',
          status: MessageStatus.sent,
          timestamp: now,
        ),
      ]);

      await Future<void>.delayed(const Duration(milliseconds: 30));

      // Active messages must NOT contain conv1's message
      expect(provider.messages.any((m) => m.chatId == conv1.id), isFalse,
          reason: 'Stale stream emission for conv1 must be ignored');
    });

    test('ChatProvider safe disposal does not throw when streams emit post-dispose', () async {
      final localRepo = MockChatRepository();
      final localProvider = ChatProvider(
        repository: localRepo,
        populateSamples: false,
      );

      localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      await localProvider.startConversationWithUser(
        peerId: 'user_bob',
        peerName: 'Bob',
      );

      // Dispose provider
      localProvider.dispose();

      // Emitting on repo streams after disposal must not throw FlutterError
      expect(() {
        localRepo.emitConversations([]);
        localRepo.emitMessages('user_alice_user_bob', []);
      }, returnsNormally);
    });

    // ── Step C Approved Edge-Case Tests ─────────────────────────────────────

    test(
      'startConversationWithUser aborts and does not open old conversation if account switches mid-flight',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');

        // Gate getOrCreateConversation so we can switch accounts deterministically
        // while the network call is in-flight.
        final gate = Completer<void>();
        mockRepo.nextGetOrCreateGate = gate;

        final startFuture = provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );

        // Flush microtask so startConversationWithUser reaches the gate await.
        await Future<void>.delayed(Duration.zero);

        // Switch account to Charlie while Alice's startConversationWithUser is awaiting.
        provider.initializeForUser(userId: 'user_charlie', userName: 'Charlie');

        // Release the gate — Alice's getOrCreateConversation now returns.
        gate.complete();

        await expectLater(startFuture, throwsA(isA<StateError>()));

        // Charlie's session must remain clean — no Alice conversation opened.
        expect(provider.currentUserId, equals('user_charlie'));
        expect(provider.activeConversation, isNull);
        expect(provider.messages, isEmpty);
        expect(provider.isLoadingMessages, isFalse);
      },
    );

    test(
      'stale conversation-list stream events from previous user subscription are ignored after account switch',
      () async {
        final perUserRepo = _PerUserStreamMockRepo();
        final localProvider = ChatProvider(
          repository: perUserRepo,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          perUserRepo.dispose();
        });

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');

        // Switch to user_charlie.
        localProvider.initializeForUser(userId: 'user_charlie', userName: 'Charlie');

        // Simulate a late event delivered on Alice's stream (e.g., queued before
        // cancel() took effect).
        final aliceConv = ConversationModel.create(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
        );
        perUserRepo.emitConversationsForUser('user_alice', [aliceConv]);

        // Allow microtasks to drain.
        await Future<void>.delayed(Duration.zero);

        // Charlie's conversation list must NOT be polluted by Alice's conversation.
        expect(localProvider.conversations, isEmpty);
        expect(localProvider.currentUserId, equals('user_charlie'));
      },
    );

    test(
      'translateMessage returns false when Firestore persistence fails while keeping in-memory translation',
      () async {
        final fakeEngine = _FakeTranslationEngine();
        final fakeService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: fakeService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(userId: 'u_user', userName: 'User');
        await localProvider.startConversationWithUser(
          peerId: 'u_peer',
          peerName: 'Peer',
        );
        await localProvider.sendMessage('Hello world', languageCode: 'en');
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final msg = localProvider.messages.first;

        // Configure the repository to fail the upcoming Firestore translation save.
        localRepo.shouldFailNextUpdateTranslation = true;

        final translateFuture = localProvider.translateMessage(
          msg.id,
          targetLanguageCode: 'ur',
        );

        await Future<void>.delayed(Duration.zero);
        fakeEngine.complete('ہیلو دنیا');

        final result = await translateFuture;

        // Must report false because Firestore persistence failed.
        expect(result, isFalse);

        // In-memory message still holds the translated text for immediate UI display.
        expect(localProvider.messages.first.hasTranslation, isTrue);
        expect(
          localProvider.messages.first.translatedContent,
          equals('ہیلو دنیا'),
        );

        // Loading indicator must be cleared cleanly.
        expect(localProvider.isMessageTranslating(msg.id), isFalse);
      },
    );

    test(
      'sendMessage failure after provider disposal does not mutate state or throw',
      () async {
        final localRepo = MockChatRepository();
        final localProvider = ChatProvider(
          repository: localRepo,
          populateSamples: false,
        );
        addTearDown(() => localRepo.dispose());

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        // Drain the initial empty-list microtask from getMessagesStream so it
        // doesn't overwrite our optimistic message mid-test.
        await Future<void>.delayed(Duration.zero);

        // Gate sendMessage so we can dispose the provider while it is in-flight.
        final gate = Completer<void>();
        localRepo.nextSendMessageGate = gate;
        localRepo.shouldFailNextSendMessage = true;

        final sendFuture = localProvider.sendMessage(
          'In-flight message',
          languageCode: 'en',
        );

        await Future<void>.delayed(Duration.zero);
        expect(localProvider.messages.length, equals(1));

        // Dispose while sendMessage is awaiting repo.sendMessage.
        localProvider.dispose();

        // Unblock repo.sendMessage so it throws.
        gate.complete();

        final result = await sendFuture;
        expect(result, isFalse);
        // Because _isDisposed short-circuited the catch block, no rollback
        // mutation occurred on the disposed provider's list and no error was thrown.
        expect(localProvider.messages.length, equals(1));
        expect(localProvider.errorMessage, isNull);
      },
    );

    // ── Same-UID Logout / Re-Login Lifecycle Regression Tests ─────────────────

    test(
      'clearSession invalidates ChatProvider session state on logout',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await provider.sendMessage('Secret pre-logout msg', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);

        expect(provider.hasInitializedSession, isTrue);
        expect(provider.activeConversation, isNotNull);
        expect(provider.messages, isNotEmpty);
        expect(provider.conversations, isNotEmpty);

        provider.clearSession();

        expect(provider.hasInitializedSession, isFalse);
        expect(provider.currentUserId, equals(ChatProvider.defaultCurrentUserId));
        expect(provider.activeConversation, isNull);
        expect(provider.messages, isEmpty);
        expect(provider.conversations, isEmpty);
        expect(provider.isLoadingConversations, isFalse);
        expect(provider.isLoadingMessages, isFalse);
        expect(provider.errorMessage, isNull);
      },
    );

    test(
      'same-UID re-login establishes a new session, resubscribes stream, and ignores pre-logout stream events',
      () async {
        final perUserRepo = _PerUserStreamMockRepo();
        final localProvider = ChatProvider(
          repository: perUserRepo,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          perUserRepo.dispose();
        });

        // 1. Initial login as user_alice
        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        expect(perUserRepo.controllersForUser('user_alice').length, equals(1));

        // 2. Logout
        localProvider.clearSession();
        expect(localProvider.hasInitializedSession, isFalse);

        // 3. Re-login with the EXACT SAME UID ('user_alice')
        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        expect(localProvider.hasInitializedSession, isTrue);

        // Must have created a brand-new conversation-list subscription
        final controllers = perUserRepo.controllersForUser('user_alice');
        expect(controllers.length, equals(2));

        // 4. Late event from pre-logout stream (controllers[0]) must be ignored
        final staleConv = ConversationModel.create(
          currentUserId: 'user_alice',
          peerUserId: 'user_stale',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Stale'},
          lastMessageContent: 'Stale pre-logout snippet',
        );
        controllers[0].add([staleConv]);
        await Future<void>.delayed(Duration.zero);
        expect(localProvider.conversations, isEmpty);

        // 5. Event on the new session's stream (controllers[1]) is accepted
        final freshConv = ConversationModel.create(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
          lastMessageContent: 'Fresh post-relogin snippet',
        );
        controllers[1].add([freshConv]);
        await Future<void>.delayed(Duration.zero);
        expect(localProvider.conversations.length, equals(1));
        expect(
          localProvider.conversations.first.lastMessageContent,
          equals('Fresh post-relogin snippet'),
        );
      },
    );

    test(
      'pending startConversationWithUser from pre-logout session cannot open conversation after same-UID re-login',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');

        final gate = Completer<void>();
        mockRepo.nextGetOrCreateGate = gate;

        final startFuture = provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await Future<void>.delayed(Duration.zero);

        // Logout and immediately re-login with the SAME UID while awaiting
        provider.clearSession();
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');

        gate.complete();

        await expectLater(startFuture, throwsA(isA<StateError>()));
        expect(provider.activeConversation, isNull);
        expect(provider.messages, isEmpty);
      },
    );

    test(
      'pending sendMessage failure and translateMessage from pre-logout session cannot mutate same-UID re-login session',
      () async {
        final fakeEngine = _FakeTranslationEngine();
        final fakeService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: fakeService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await localProvider.sendMessage('Hello', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);

        final msg = localProvider.messages.first;

        // Start a gated failing sendMessage AND a gated translateMessage
        final sendGate = Completer<void>();
        localRepo.nextSendMessageGate = sendGate;
        localRepo.shouldFailNextSendMessage = true;

        final pendingSend = localProvider.sendMessage(
          'Pre-logout failing send',
          languageCode: 'en',
        );
        final pendingTranslate = localProvider.translateMessage(
          msg.id,
          targetLanguageCode: 'ur',
        );
        await Future<void>.delayed(Duration.zero);

        // Logout and re-login with the SAME UID while both are in-flight
        localProvider.clearSession();
        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');

        // Unblock both pre-logout operations
        sendGate.complete();
        fakeEngine.complete('ہیلو');

        expect(await pendingSend, isFalse);
        expect(await pendingTranslate, isFalse);

        // New session must remain completely clean — no errorMessage or stale state
        expect(localProvider.errorMessage, isNull);
        expect(localProvider.activeConversation, isNull);
        expect(localProvider.messages, isEmpty);
        expect(localProvider.isMessageTranslating(msg.id), isFalse);
      },
    );

    test(
      'failed signOut preserves authenticated AuthProvider state and does not clear ChatProvider session',
      () async {
        final mockAuthRepo = MockAuthRepository();
        final authProvider = AuthProvider(mockAuthRepo);
        addTearDown(() {
          authProvider.dispose();
          mockAuthRepo.dispose();
        });

        await authProvider.signIn(
          email: 'alice@example.com',
          password: 'password123',
        );
        final uid = authProvider.firebaseUser!.uid;
        provider.initializeForUser(userId: uid, userName: 'Alice');
        await provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );

        // Simulate signOut failure while user remains active
        mockAuthRepo.shouldFailSignOut = true;
        await authProvider.signOut();

        // AuthProvider remains authenticated; logout guard must NOT clear ChatProvider
        expect(authProvider.state, equals(AuthState.authenticated));
        if (authProvider.state == AuthState.unauthenticated) {
          provider.clearSession();
        }

        expect(provider.hasInitializedSession, isTrue);
        expect(provider.currentUserId, equals(uid));
        expect(provider.activeConversation, isNotNull);
      },
    );

    test(
      'successful sendMessage clears prior errorMessage and clearError resets it',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );

        mockRepo.shouldFailNextSendMessage = true;
        final failed = await provider.sendMessage('First', languageCode: 'en');
        expect(failed, isFalse);
        expect(provider.errorMessage, equals('Failed to send message.'));

        // Retry succeeds -> clears stale errorMessage
        final succeeded =
            await provider.sendMessage('Retry', languageCode: 'en');
        expect(succeeded, isTrue);
        expect(provider.errorMessage, isNull);

        // Failing again and calling clearError()
        mockRepo.shouldFailNextSendMessage = true;
        await provider.sendMessage('Second fail', languageCode: 'en');
        expect(provider.errorMessage, equals('Failed to send message.'));
        provider.clearError();
        expect(provider.errorMessage, isNull);
      },
    );

    test(
      'startConversationWithUser failure resets isLoadingMessages, sets errorMessage, and allows retry',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        mockRepo.shouldFailNextGetOrCreateConversation = true;

        await expectLater(
          provider.startConversationWithUser(
            peerId: 'user_bob',
            peerName: 'Bob',
          ),
          throwsException,
        );

        expect(provider.isLoadingMessages, isFalse);
        expect(
          provider.errorMessage,
          equals('Could not start conversation. Please try again.'),
        );
        expect(provider.activeConversation, isNull);

        // Retry succeeds
        final conv = await provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        expect(conv.id, equals('user_alice_user_bob'));
        expect(provider.activeConversation?.id, equals('user_alice_user_bob'));
      },
    );

    test(
      'startConversationWithUser failure after session change does not mutate new session',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        final gate = Completer<void>();
        mockRepo.nextGetOrCreateGate = gate;
        mockRepo.shouldFailNextGetOrCreateConversation = true;

        final future = provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await Future<void>.delayed(Duration.zero);

        // Switch session before failure completes
        provider.clearSession();
        provider.initializeForUser(userId: 'user_charlie', userName: 'Charlie');

        gate.complete();

        await expectLater(future, throwsException);
        expect(provider.currentUserId, equals('user_charlie'));
        expect(provider.errorMessage, isNull);
        expect(provider.activeConversation, isNull);
      },
    );

    test(
      'stale in-flight translateMessage for older target language cannot overwrite newer target language',
      () async {
        final fakeEngine = _FakeTranslationEngine();
        final fakeService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: fakeService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await localProvider.sendMessage('Hello', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);

        final msgId = localProvider.messages.first.id;

        // Start older translation (ur) and newer translation (ar) before ur finishes
        final urFuture = localProvider.translateMessage(
          msgId,
          targetLanguageCode: 'ur',
        );
        final arFuture = localProvider.translateMessage(
          msgId,
          targetLanguageCode: 'ar',
        );
        await Future<void>.delayed(Duration.zero);

        fakeEngine.complete('ہیلو'); // resolves ur (seq 1) -> dropped because seq != 2
        fakeEngine.complete('مرحبا'); // resolves ar (seq 2) -> applied!

        expect(await urFuture, isFalse);
        expect(await arFuture, isTrue);

        final updated = localProvider.messages.first;
        expect(updated.targetLanguage, equals('ar'));
        expect(updated.translatedContent, equals('مرحبا'));
      },
    );
  });

  group('Active conversation unread count synchronization', () {
    test(
      'incoming peer messages while chat is active clear active unread count without affecting other chats or repeating writes',
      () async {
        final countingRepo = _CountingReadMockRepo();
        final localProvider = ChatProvider(
          repository: countingRepo,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          countingRepo.dispose();
        });

        final convActive = await countingRepo.getOrCreateConversation(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
        );
        final convOther = await countingRepo.getOrCreateConversation(
          currentUserId: 'user_alice',
          peerUserId: 'user_carol',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Carol'},
        );

        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );
        await localProvider.openConversation(convActive);
        await Future<void>.delayed(Duration.zero);

        // Initial open called markConversationAsRead once
        expect(countingRepo.markAsReadCalls[convActive.id], equals(1));

        // Own sent message must NOT trigger markConversationAsRead
        await localProvider.sendMessage('Hi Bob', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);
        expect(countingRepo.markAsReadCalls[convActive.id], equals(1));

        // Incoming message in OTHER conversation must NOT be marked as read
        await countingRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_carol_1',
            chatId: convOther.id,
            senderId: 'user_carol',
            senderName: 'Carol',
            receiverId: 'user_alice',
            originalContent: 'Hey Alice',
            originalLanguage: 'en',
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(
          countingRepo.storedConversation(convOther.id)!.getUnreadCount('user_alice'),
          equals(1),
        );
        expect(countingRepo.markAsReadCalls[convOther.id], isNull);

        // Incoming message from peer in ACTIVE conversation triggers markAsRead
        await countingRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_bob_1',
            chatId: convActive.id,
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Hello Alice',
            originalLanguage: 'en',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(countingRepo.markAsReadCalls[convActive.id], equals(2));
        expect(
          countingRepo.storedConversation(convActive.id)!.getUnreadCount('user_alice'),
          equals(0),
        );
        // Other conversation remains unread
        expect(
          countingRepo.storedConversation(convOther.id)!.getUnreadCount('user_alice'),
          equals(1),
        );

        // Repeated emission with unread == 0 does NOT cause extra writes
        countingRepo.emitConversations([
          countingRepo.storedConversation(convActive.id)!,
          countingRepo.storedConversation(convOther.id)!,
        ]);
        await Future<void>.delayed(Duration.zero);
        expect(countingRepo.markAsReadCalls[convActive.id], equals(2));
      },
    );

    test(
      'in-flight markConversationAsRead deduplicates concurrent calls, handles failure gracefully, and respects session/disposal',
      () async {
        final countingRepo = _CountingReadMockRepo();
        final localProvider = ChatProvider(
          repository: countingRepo,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          countingRepo.dispose();
        });

        final conv = await countingRepo.getOrCreateConversation(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
        );

        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );

        // Gate markConversationAsRead to test concurrent deduplication + session change
        final gate = Completer<void>();
        countingRepo.nextMarkAsReadGate = gate;
        await localProvider.openConversation(conv);

        // Emit two rapid unread updates while first markConversationAsRead is in-flight
        countingRepo.emitConversations([
          conv.copyWith(unreadCounts: {'user_alice': 1, 'user_bob': 0}),
        ]);
        countingRepo.emitConversations([
          conv.copyWith(unreadCounts: {'user_alice': 2, 'user_bob': 0}),
        ]);
        await Future<void>.delayed(Duration.zero);

        // Only 1 in-flight call was issued
        expect(countingRepo.markAsReadCalls[conv.id], equals(1));

        // Switch session before gate completes, then complete gate safely
        localProvider.clearSession();
        gate.complete();
        await Future<void>.delayed(Duration.zero);
        expect(localProvider.hasInitializedSession, isFalse);

        // Re-login and test markConversationAsRead failure does not corrupt state
        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );
        countingRepo.shouldFailNextMarkAsRead = true;
        await localProvider.openConversation(conv);
        await Future<void>.delayed(Duration.zero);

        expect(localProvider.errorMessage, isNull);
        expect(localProvider.activeConversation?.id, equals(conv.id));

        // Leaving chat screen (closeActiveConversation) stops auto-clearing unread
        localProvider.closeActiveConversation();
        await countingRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_bob_after_close',
            chatId: conv.id,
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Are you there?',
            originalLanguage: 'en',
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(
          countingRepo.storedConversation(conv.id)!.getUnreadCount('user_alice'),
          equals(1),
        );
      },
    );

    test(
      'sendMessage uses optimistic sending status, transitions to sent on success, and rolls back on failure',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        await provider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );

        final gate = Completer<void>();
        mockRepo.nextSendMessageGate = gate;

        final sendFuture = provider.sendMessage('In-flight message', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);

        // While in-flight, local optimistic message has MessageStatus.sending
        expect(provider.messages.length, equals(1));
        expect(provider.messages.first.status, equals(MessageStatus.sending));

        gate.complete();
        expect(await sendFuture, isTrue);
        await Future<void>.delayed(Duration.zero);

        // After success, local and persisted message both have MessageStatus.sent
        expect(provider.messages.length, equals(1));
        expect(provider.messages.first.status, equals(MessageStatus.sent));
        final chatId = provider.activeConversation!.id;
        expect(
          mockRepo.storedMessages(chatId).first.status,
          equals(MessageStatus.sent),
        );

        // Failed send rolls back optimistic message and never marks it sent/delivered/seen
        final failGate = Completer<void>();
        mockRepo.nextSendMessageGate = failGate;
        mockRepo.shouldFailNextSendMessage = true;

        final failFuture = provider.sendMessage('Will fail', languageCode: 'en');
        await Future<void>.delayed(Duration.zero);
        expect(provider.messages.length, equals(2));
        expect(provider.messages.last.status, equals(MessageStatus.sending));

        failGate.complete();
        expect(await failFuture, isFalse);
        expect(provider.messages.length, equals(1));
        expect(provider.errorMessage, equals('Failed to send message.'));
      },
    );

    test(
      'receiver opening active conversation advances incoming messages sequentially sent -> delivered -> seen without duplicate writes',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        final conv = await mockRepo.getOrCreateConversation(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
        );

        // Bob sends two messages to Alice (persisted with status: sent)
        await mockRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_seq_1',
            chatId: conv.id,
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Hi Alice',
            originalLanguage: 'en',
            status: MessageStatus.sent,
          ),
        );
        await mockRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_seq_2',
            chatId: conv.id,
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'How are you?',
            originalLanguage: 'en',
            status: MessageStatus.sent,
          ),
        );

        // Alice opens the conversation
        await provider.openConversation(conv);
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);

        // Sequential transitions: first delivered, then seen
        expect(mockRepo.statusUpdateCalls.length, equals(2));
        expect(mockRepo.statusUpdateCalls[0].status, equals(MessageStatus.delivered));
        expect(
          mockRepo.statusUpdateCalls[0].messageIds,
          containsAll(['m_seq_1', 'm_seq_2']),
        );
        expect(mockRepo.statusUpdateCalls[1].status, equals(MessageStatus.seen));
        expect(
          mockRepo.statusUpdateCalls[1].messageIds,
          containsAll(['m_seq_1', 'm_seq_2']),
        );

        // Both provider and repository now show seen
        expect(
          provider.messages.every((m) => m.status == MessageStatus.seen),
          isTrue,
        );
        expect(
          mockRepo
              .storedMessages(conv.id)
              .every((m) => m.status == MessageStatus.seen),
          isTrue,
        );

        // Re-emitting the same seen messages must NOT trigger additional writes
        mockRepo.emitMessages(conv.id, mockRepo.storedMessages(conv.id));
        await Future<void>.delayed(Duration.zero);
        expect(mockRepo.statusUpdateCalls.length, equals(2));
      },
    );

    test(
      'in-flight status update is safely ignored if session clears before completion',
      () async {
        provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        final conv = await mockRepo.getOrCreateConversation(
          currentUserId: 'user_alice',
          peerUserId: 'user_bob',
          currentUserDetails: {'displayName': 'Alice'},
          peerUserDetails: {'displayName': 'Bob'},
        );
        await mockRepo.sendMessage(
          message: MessageModel.create(
            id: 'm_session_1',
            chatId: conv.id,
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Session test',
            originalLanguage: 'en',
            status: MessageStatus.sent,
          ),
        );

        final statusGate = Completer<void>();
        mockRepo.nextUpdateStatusGate = statusGate;

        await provider.openConversation(conv);
        await Future<void>.delayed(Duration.zero);

        // Session is cleared while delivered update is in-flight
        provider.clearSession();
        statusGate.complete();
        await Future<void>.delayed(Duration.zero);

        // Must NOT proceed to seen after session cleared
        expect(mockRepo.statusUpdateCalls.length, equals(1));
        expect(mockRepo.statusUpdateCalls.first.status, equals(MessageStatus.delivered));
        expect(provider.messages, isEmpty);
        expect(provider.hasInitializedSession, isFalse);
      },
    );

    test(
      'clearSession clears TranslationService cache on logout',
      () async {
        final fakeEngine = _FakeTranslationEngine();
        final fakeService = TranslationService(engine: fakeEngine);
        final localProvider = ChatProvider(
          repository: mockRepo,
          translationService: fakeService,
          populateSamples: false,
        );

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        final txFuture = fakeService.translateText(
          text: 'Hello',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'ur',
        );
        await Future<void>.delayed(Duration.zero);
        fakeEngine.complete('ہیلو');
        await txFuture;
        expect(fakeService.cacheSize, equals(1));

        localProvider.clearSession();
        expect(fakeService.cacheSize, equals(0));
        localProvider.dispose();
      },
    );

    test(
      'initializeForUser clears TranslationService cache on account switch but preserves it for same user',
      () async {
        final fakeEngine = _FakeTranslationEngine();
        final fakeService = TranslationService(engine: fakeEngine);
        final localProvider = ChatProvider(
          repository: mockRepo,
          translationService: fakeService,
          populateSamples: false,
        );

        localProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
        final txFuture = fakeService.translateText(
          text: 'Hello',
          sourceLanguageCode: 'en',
          targetLanguageCode: 'ur',
        );
        await Future<void>.delayed(Duration.zero);
        fakeEngine.complete('ہیلو');
        await txFuture;
        expect(fakeService.cacheSize, equals(1));

        // Same user re-sync (e.g. profile language update or navigation) keeps cache
        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
          preferredLanguage: 'fr',
        );
        expect(fakeService.cacheSize, equals(1));

        // Different user (account switch) clears cache
        localProvider.initializeForUser(userId: 'user_bob', userName: 'Bob');
        expect(fakeService.cacheSize, equals(0));
        localProvider.dispose();
      },
    );
  });
}

class _CountingReadMockRepo extends MockChatRepository {
  final Map<String, int> markAsReadCalls = {};
  Completer<void>? nextMarkAsReadGate;
  bool shouldFailNextMarkAsRead = false;

  @override
  Future<void> markConversationAsRead({
    required String conversationId,
    required String currentUserId,
  }) async {
    markAsReadCalls[conversationId] = (markAsReadCalls[conversationId] ?? 0) + 1;
    if (nextMarkAsReadGate != null) {
      final gate = nextMarkAsReadGate!;
      nextMarkAsReadGate = null;
      await gate.future;
    }
    if (shouldFailNextMarkAsRead) {
      shouldFailNextMarkAsRead = false;
      throw Exception('Mock markConversationAsRead failure');
    }
    return super.markConversationAsRead(
      conversationId: conversationId,
      currentUserId: currentUserId,
    );
  }
}
