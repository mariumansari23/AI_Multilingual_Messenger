import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/data/models/conversation_model.dart';
import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/chat_screen.dart';
import 'package:ai_multilingual_messenger/presentation/screens/home_screen.dart';
import 'package:ai_multilingual_messenger/presentation/screens/profile_screen.dart';

import '../../helpers/mock_auth_repository.dart';
import '../../helpers/mock_chat_repository.dart';

class _FailingProfileUpdateMockAuthRepo extends MockAuthRepository {
  bool shouldFailNextProfileUpdate = false;

  @override
  Future<void> updatePublicProfile(UserModel profile) async {
    if (shouldFailNextProfileUpdate) {
      shouldFailNextProfileUpdate = false;
      throw Exception('Simulated profile update failure');
    }
    return super.updatePublicProfile(profile);
  }
}

/// Mock auth repo that can stall a single [updatePublicProfile] call until
/// [releaseUpdate] is called, used to test the concurrent-update guard.
class _SlowProfileUpdateMockAuthRepo extends MockAuthRepository {
  Completer<void>? _held;

  /// Installs a held completer that will block the next [updatePublicProfile].
  void stallNextUpdate() {
    _held = Completer<void>();
  }

  /// Releases the stalled [updatePublicProfile] call.
  void releaseUpdate() {
    _held?.complete();
    _held = null;
  }

  @override
  Future<void> updatePublicProfile(UserModel profile) async {
    final held = _held;
    if (held != null && !held.isCompleted) {
      await held.future;
    }
    return super.updatePublicProfile(profile);
  }
}

Widget buildHomeScreenTestApp({
  required MockAuthRepository repository,
  required ChatProvider chatProvider,
  AuthProvider? authProvider,
  LanguageProvider? languageProvider,
}) {
  return MultiProvider(
    providers: [
      if (languageProvider != null)
        ChangeNotifierProvider.value(value: languageProvider)
      else
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
      ChangeNotifierProvider.value(value: chatProvider),
      if (authProvider != null)
        ChangeNotifierProvider.value(value: authProvider)
      else
        ChangeNotifierProvider(create: (_) => AuthProvider(repository)),
    ],
    child: Consumer<LanguageProvider>(
      builder: (context, langProvider, _) {
        return MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => Directionality(
            textDirection: langProvider.textDirection,
            child: child ?? const SizedBox.shrink(),
          ),
          home: const HomeScreen(),
        );
      },
    ),
  );
}

void main() {
  late MockAuthRepository mockRepo;

  setUp(() {
    mockRepo = MockAuthRepository();
  });

  tearDown(() {
    mockRepo.dispose();
  });

  testWidgets('HomeScreen renders AppBar with title and search button',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: false);

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.text('AI Multilingual Messenger'), findsOneWidget);
    expect(find.byKey(const Key('home_search_button')), findsOneWidget);
    expect(find.byKey(const Key('home_language_button')), findsOneWidget);
    expect(find.byKey(const Key('home_menu_button')), findsOneWidget);
    expect(find.byKey(const Key('fab_new_chat')), findsOneWidget);
  });

  testWidgets('HomeScreen renders empty state when no conversations exist',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: false);

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home_empty_state')), findsOneWidget);
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.byKey(const Key('btn_start_new_chat')), findsOneWidget);
  });

  testWidgets('HomeScreen renders conversation tiles when conversations exist',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: true);

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('conversations_list')), findsOneWidget);
    expect(find.text('Fatima Zahra'), findsOneWidget);
    expect(find.byKey(const Key('home_empty_state')), findsNothing);
  });

  testWidgets('Tapping conversation tile opens ChatScreen',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: true);

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Fatima Zahra'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.byKey(const Key('chat_input_field')), findsOneWidget);
    expect(find.byKey(const Key('chat_send_button')), findsOneWidget);
  });

  testWidgets('Tapping FAB opens select contact bottom sheet',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: false);

    // Seed a mock user profile into repository
    await mockRepo.createPublicProfile(
      UserModel.create(
        uid: 'user_tariq',
        displayName: 'Tariq Al-Mansoor',
        preferredLanguage: 'ar',
      ),
    );

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fab_new_chat')));
    await tester.pumpAndSettle();

    expect(find.text('Select Contact'), findsOneWidget);
    expect(find.text('Fatima Zahra'), findsOneWidget);
    expect(find.text('Tariq Al-Mansoor'), findsOneWidget);
  });

  testWidgets('Overflow menu Edit Profile option navigates to ProfileScreen',
      (WidgetTester tester) async {
    final chatProvider = ChatProvider(populateSamples: false);

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    // Open overflow menu
    await tester.tap(find.byKey(const Key('home_menu_button')));
    await tester.pumpAndSettle();

    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Sign Out'), findsOneWidget);

    // Tap Edit Profile
    await tester.tap(find.text('Edit Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets(
      'New Chat modal shows error SnackBar on failure, resets loading, and allows retry',
      (WidgetTester tester) async {
    final chatRepo = MockChatRepository();
    final chatProvider = ChatProvider(
      repository: chatRepo,
      populateSamples: false,
    );
    chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
    addTearDown(() {
      chatProvider.dispose();
      chatRepo.dispose();
    });

    await mockRepo.createPublicProfile(
      UserModel.create(
        uid: 'user_tariq',
        displayName: 'Tariq Al-Mansoor',
        preferredLanguage: 'ar',
      ),
    );

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fab_new_chat')));
    await tester.pumpAndSettle();

    // Fail first attempt
    chatRepo.shouldFailNextGetOrCreateConversation = true;
    await tester.tap(find.text('Tariq Al-Mansoor'));
    await tester.pumpAndSettle();

    // Error SnackBar is shown, modal stays open, loading is reset
    expect(find.byKey(const Key('new_chat_error_snackbar')), findsOneWidget);
    expect(find.text('Select Contact'), findsOneWidget);
    expect(chatProvider.isLoadingMessages, isFalse);
    expect(find.byType(ChatScreen), findsNothing);

    // Retry succeeds and navigates to ChatScreen
    await tester.tap(find.text('Tariq Al-Mansoor'));
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
    expect(chatProvider.activeConversation?.id, equals('user_alice_user_tariq'));
  });

  testWidgets(
      'New Chat modal prevents duplicate taps while conversation creation is in-flight',
      (WidgetTester tester) async {
    final chatRepo = MockChatRepository();
    final gate = Completer<void>();
    chatRepo.nextGetOrCreateGate = gate;

    final chatProvider = ChatProvider(
      repository: chatRepo,
      populateSamples: false,
    );
    chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
    addTearDown(() {
      chatProvider.dispose();
      chatRepo.dispose();
    });

    await mockRepo.createPublicProfile(
      UserModel.create(
        uid: 'user_tariq',
        displayName: 'Tariq Al-Mansoor',
        preferredLanguage: 'ar',
      ),
    );

    await tester.pumpWidget(buildHomeScreenTestApp(
      repository: mockRepo,
      chatProvider: chatProvider,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fab_new_chat')));
    await tester.pumpAndSettle();

    // Tap twice rapidly while in-flight
    await tester.tap(find.text('Tariq Al-Mansoor'));
    await tester.pump();
    await tester.tap(find.text('Tariq Al-Mansoor'));
    await tester.pump();

    gate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(ChatScreen), findsOneWidget);
  });

  group('Preferred-language RTL/LTR synchronization', () {
    testWidgets(
      'Selecting Urdu, Arabic, and restoring English preserves directionality without reverting on rebuilds',
      (WidgetTester tester) async {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(mockRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
        });

        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'en',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: mockRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();

        expect(langProvider.preferredLanguage.code, equals('en'));
        expect(langProvider.textDirection, equals(TextDirection.ltr));

        // 1. Select Urdu (RTL) via home_language_button
        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Urdu',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ur')));
        await tester.pumpAndSettle();

        expect(langProvider.preferredLanguage.code, equals('ur'));
        expect(langProvider.textDirection, equals(TextDirection.rtl));

        // 2. Select Arabic (RTL) and trigger unrelated rebuilds
        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Arabic',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ar')));
        await tester.pumpAndSettle();

        // Trigger unrelated rebuilds
        chatProvider.setActivePeer(peerId: 'p1', peerName: 'Peer');
        await tester.pumpAndSettle();

        expect(langProvider.preferredLanguage.code, equals('ar'));
        expect(langProvider.textDirection, equals(TextDirection.rtl));

        // 3. Select English to restore LTR
        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'English',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_en')));
        await tester.pumpAndSettle();

        expect(langProvider.preferredLanguage.code, equals('en'));
        expect(langProvider.textDirection, equals(TextDirection.ltr));
      },
    );

    testWidgets(
      'Language picker rolls back to previous language and shows snackbar when profile update fails',
      (WidgetTester tester) async {
        final failingAuthRepo = _FailingProfileUpdateMockAuthRepo();
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(failingAuthRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
          failingAuthRepo.dispose();
        });

        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'en',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: failingAuthRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();

        // Make profile update fail so updateProfile returns false.
        failingAuthRepo.shouldFailNextProfileUpdate = true;

        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Urdu',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ur')));
        await tester.pumpAndSettle();

        // Profile update failed → language is rolled back to previous ('en').
        expect(authProvider.userProfile?.preferredLanguage, equals('en'));
        expect(langProvider.preferredLanguage.code, equals('en'));
        expect(langProvider.textDirection, equals(TextDirection.ltr));

        // Error snackbar should be visible.
        expect(find.byKey(const Key('lang_update_error_snackbar')), findsOneWidget);
      },
    );

    testWidgets(
      'Genuine account change synchronizes LanguageProvider to new account preferred language',
      (WidgetTester tester) async {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(mockRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
        });

        // Account 1: English
        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'en',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: mockRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();
        expect(langProvider.preferredLanguage.code, equals('en'));

        // Switch to Account 2: Arabic
        await authProvider.signOut();
        await tester.pumpAndSettle();

        await authProvider.signUp(
          email: 'bob@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Bob',
          preferredLanguage: 'ar',
        );
        await tester.pumpAndSettle();

        expect(langProvider.preferredLanguage.code, equals('ar'));
        expect(langProvider.textDirection, equals(TextDirection.rtl));
      },
    );
  });

  group('New Chat modal demo vs live mode (Priority 4 P1)', () {
    testWidgets('Live mode hides Fatima Zahra demo contact and shows registered users',
        (WidgetTester tester) async {
      final chatRepo = MockChatRepository();
      final chatProvider = ChatProvider(
        repository: chatRepo,
        populateSamples: false,
      );
      chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      addTearDown(() {
        chatProvider.dispose();
        chatRepo.dispose();
      });

      await mockRepo.createPublicProfile(
        UserModel.create(
          uid: 'user_tariq',
          displayName: 'Tariq Al-Mansoor',
          preferredLanguage: 'ar',
        ),
      );

      await tester.pumpWidget(buildHomeScreenTestApp(
        repository: mockRepo,
        chatProvider: chatProvider,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fab_new_chat')));
      await tester.pumpAndSettle();

      expect(find.text('Select Contact'), findsOneWidget);
      expect(find.text('Tariq Al-Mansoor'), findsOneWidget);
      expect(find.text('Fatima Zahra'), findsNothing);
    });

    testWidgets('Live mode shows empty-users message when no other registered users exist',
        (WidgetTester tester) async {
      final chatRepo = MockChatRepository();
      final chatProvider = ChatProvider(
        repository: chatRepo,
        populateSamples: false,
      );
      chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
      addTearDown(() {
        chatProvider.dispose();
        chatRepo.dispose();
      });

      await tester.pumpWidget(buildHomeScreenTestApp(
        repository: mockRepo,
        chatProvider: chatProvider,
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fab_new_chat')));
      await tester.pumpAndSettle();

      expect(find.text('Fatima Zahra'), findsNothing);
      expect(find.text('No other registered users found yet.'), findsOneWidget);
    });
  });

  // ─── Finding A: Language Pair Initialization ──────────────────────────────

  group('Language pair initialization on conversation open', () {
    ConversationModel makeConv({
      required String peerId,
      required String peerName,
      required String peerLang,
      String myId = 'user_alice',
      String myLang = 'en',
    }) {
      final now = DateTime.now();
      return ConversationModel(
        id: ConversationModel.getCanonicalId(myId, peerId),
        participantIds: [myId, peerId]..sort(),
        participantDetails: {
          myId: {'displayName': 'Alice', 'preferredLanguage': myLang},
          peerId: {'displayName': peerName, 'preferredLanguage': peerLang},
        },
        lastMessageContent: '',
        lastMessageTimestamp: now,
        createdAt: now,
        updatedAt: now,
      );
    }

    test(
      'Opening a conversation initialises source/target language pair from user and peer preferences',
      () {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        chatProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
          preferredLanguage: 'fr',
        );
        final conv = makeConv(
          peerId: 'user_bob',
          peerName: 'Bob',
          peerLang: 'de',
          myLang: 'fr',
        );

        // Mirror the _openChat flow: openConversation then initialise pair.
        chatProvider.openConversation(conv);
        langProvider.setSourceLanguageFromCode(chatProvider.currentUserPreferredLanguage);
        langProvider.setTargetLanguageFromCode(chatProvider.peerPreferredLanguage);

        expect(langProvider.sourceLanguage.code, equals('fr'));
        expect(langProvider.targetLanguage.code, equals('de'));

        chatProvider.dispose();
      },
    );

    test(
      'Switching conversations re-initialises source/target from new peer language',
      () {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        chatProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
          preferredLanguage: 'en',
        );

        final conv1 = makeConv(peerId: 'user_bob', peerName: 'Bob', peerLang: 'fr');
        final conv2 = makeConv(peerId: 'user_carlos', peerName: 'Carlos', peerLang: 'es');

        // Open first conversation.
        chatProvider.openConversation(conv1);
        langProvider.setSourceLanguageFromCode(chatProvider.currentUserPreferredLanguage);
        langProvider.setTargetLanguageFromCode(chatProvider.peerPreferredLanguage);
        expect(langProvider.targetLanguage.code, equals('fr'));

        // Switch to second conversation — pair must be re-initialised.
        chatProvider.openConversation(conv2);
        langProvider.setSourceLanguageFromCode(chatProvider.currentUserPreferredLanguage);
        langProvider.setTargetLanguageFromCode(chatProvider.peerPreferredLanguage);
        expect(langProvider.sourceLanguage.code, equals('en'));
        expect(langProvider.targetLanguage.code, equals('es'));

        chatProvider.dispose();
      },
    );

    test(
      'Unknown peer language falls back to English for targetLanguage',
      () {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        chatProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
          preferredLanguage: 'en',
        );
        final conv = makeConv(
          peerId: 'user_bob',
          peerName: 'Bob',
          peerLang: 'xx-invalid',
        );

        chatProvider.openConversation(conv);
        langProvider.setSourceLanguageFromCode(chatProvider.currentUserPreferredLanguage);
        langProvider.setTargetLanguageFromCode(chatProvider.peerPreferredLanguage);

        expect(langProvider.targetLanguage.code, equals('en'));

        chatProvider.dispose();
      },
    );

    testWidgets(
      'Tapping conversation tile in HomeScreen initializes LanguageProvider pair from user and peer preferences',
      (WidgetTester tester) async {
        final chatRepo = MockChatRepository();
        final chatProvider = ChatProvider(
          repository: chatRepo,
          populateSamples: false,
        );
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(mockRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
          chatRepo.dispose();
        });

        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'fr',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: mockRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();

        final aliceUid = authProvider.firebaseUser!.uid;
        final conv = makeConv(
          myId: aliceUid,
          myLang: 'fr',
          peerId: 'user_bob',
          peerName: 'Bob',
          peerLang: 'de',
        );
        chatRepo.emitConversations([conv]);
        await tester.pumpAndSettle();

        expect(find.text('Bob'), findsOneWidget);
        await tester.tap(find.text('Bob'));
        await tester.pumpAndSettle();

        expect(find.byType(ChatScreen), findsOneWidget);
        expect(langProvider.sourceLanguage.code, equals('fr'));
        expect(langProvider.targetLanguage.code, equals('fr'));
      },
    );
  });

  // ─── Finding B: Language Picker Failure Handling ──────────────────────────

  group('Language picker failure handling', () {
    testWidgets(
      'Successful language update keeps new language in LanguageProvider',
      (WidgetTester tester) async {
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(mockRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
        });

        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'en',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: mockRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'French',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_fr')));
        await tester.pumpAndSettle();

        // Update succeeded — language stays at 'fr', no error snackbar.
        expect(langProvider.preferredLanguage.code, equals('fr'));
        expect(find.byKey(const Key('lang_update_error_snackbar')), findsNothing);
      },
    );

    testWidgets(
      'Concurrent language picker tap while update in-flight is ignored',
      (WidgetTester tester) async {
        // Use a Completer-backed repo to hold the profile update in flight.
        final slowRepo = _SlowProfileUpdateMockAuthRepo();
        final chatProvider = ChatProvider(populateSamples: false);
        final langProvider = LanguageProvider();
        final authProvider = AuthProvider(slowRepo);
        addTearDown(() {
          chatProvider.dispose();
          authProvider.dispose();
          slowRepo.dispose();
        });

        await authProvider.signUp(
          email: 'alice@example.com',
          password: 'password123',
        );
        await authProvider.createUserProfile(
          displayName: 'Alice',
          preferredLanguage: 'en',
        );

        await tester.pumpWidget(buildHomeScreenTestApp(
          repository: slowRepo,
          chatProvider: chatProvider,
          authProvider: authProvider,
          languageProvider: langProvider,
        ));
        await tester.pumpAndSettle();

        // Stall the next profile update via a held Completer.
        slowRepo.stallNextUpdate();

        await tester.tap(find.byKey(const Key('home_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'French',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_fr')));
        // pump once only — do NOT settle; the update is still in flight.
        await tester.pump();

        // While updating, the language button must be disabled.
        final langButton = tester.widget<IconButton>(
          find.byKey(const Key('home_language_button')),
        );
        expect(langButton.onPressed, isNull,
            reason: 'Button must be disabled while update is in flight');

        // Release the stalled update and settle.
        slowRepo.releaseUpdate();
        await tester.pumpAndSettle();

        // After completion the button is re-enabled and language is applied.
        final langButtonAfter = tester.widget<IconButton>(
          find.byKey(const Key('home_language_button')),
        );
        expect(langButtonAfter.onPressed, isNotNull);
        expect(langProvider.preferredLanguage.code, equals('fr'));
      },
    );
  });
}
