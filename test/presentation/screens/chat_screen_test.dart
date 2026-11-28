import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/chat_screen.dart';
import 'package:ai_multilingual_messenger/services/translation_service.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import '../../helpers/mock_chat_repository.dart';

class _TargetAwareFakeEngine implements TranslationEngine {
  bool shouldThrow = false;
  final List<String> calls = [];
  Completer<String>? nextGate;

  @override
  Future<bool> isModelDownloaded(TranslateLanguage language) async => true;

  @override
  Future<bool> downloadModel(
    TranslateLanguage language, {
    bool isWifiRequired = false,
  }) async =>
      true;

  @override
  Future<bool> deleteModel(TranslateLanguage language) async => true;

  @override
  Future<String> translateText({
    required String text,
    required TranslateLanguage sourceLanguage,
    required TranslateLanguage targetLanguage,
  }) async {
    calls.add('${sourceLanguage.bcpCode}->${targetLanguage.bcpCode}:$text');
    if (nextGate != null) {
      final gate = nextGate!;
      nextGate = null;
      return gate.future;
    }
    if (shouldThrow) {
      throw Exception('Engine translation failed');
    }
    if (targetLanguage == TranslateLanguage.urdu) {
      return 'سلام اردو';
    }
    if (targetLanguage == TranslateLanguage.arabic) {
      return 'مرحبا عربي';
    }
    return '[${targetLanguage.bcpCode}] $text';
  }
}

class _ErrorStreamMockRepo extends MockChatRepository {
  final StreamController<List<MessageModel>> messagesController =
      StreamController<List<MessageModel>>.broadcast();

  @override
  Stream<List<MessageModel>> getMessagesStream(String conversationId) {
    return messagesController.stream;
  }

  @override
  void dispose() {
    messagesController.close();
    super.dispose();
  }
}

Widget _buildChatScreenTestApp({
  required ChatProvider chatProvider,
  LanguageProvider? languageProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider(
        create: (_) => languageProvider ?? LanguageProvider(),
      ),
      ChangeNotifierProvider.value(value: chatProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.lightTheme,
      home: const ChatScreen(),
    ),
  );
}

void main() {
  late MockChatRepository mockRepo;
  late ChatProvider chatProvider;

  setUp(() async {
    mockRepo = MockChatRepository();
    chatProvider = ChatProvider(
      repository: mockRepo,
      populateSamples: false,
    );
    chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
    await chatProvider.startConversationWithUser(
      peerId: 'user_bob',
      peerName: 'Bob',
    );
  });

  tearDown(() {
    chatProvider.dispose();
    mockRepo.dispose();
  });

  testWidgets('Successful sendMessage clears input field and displays message',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _buildChatScreenTestApp(chatProvider: chatProvider),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat_input_field')),
      'Hello Bob',
    );
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();

    final textField = tester.widget<TextField>(
      find.byKey(const Key('chat_input_field')),
    );
    expect(textField.controller?.text, isEmpty);
    expect(find.text('Hello Bob'), findsOneWidget);
    expect(find.byKey(const Key('chat_error_snackbar')), findsNothing);
  });

  testWidgets(
      'Failed sendMessage retains typed text, rolls back bubble, and shows SnackBar',
      (WidgetTester tester) async {
    mockRepo.shouldFailNextSendMessage = true;

    await tester.pumpWidget(
      _buildChatScreenTestApp(chatProvider: chatProvider),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat_input_field')),
      'Offline message',
    );
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pumpAndSettle();

    // Input text is retained so the user does not lose their message
    final textField = tester.widget<TextField>(
      find.byKey(const Key('chat_input_field')),
    );
    expect(textField.controller?.text, equals('Offline message'));

    // Optimistic message was rolled back from the message list
    expect(chatProvider.messages, isEmpty);

    // Failure SnackBar is surfaced once
    expect(find.byKey(const Key('chat_error_snackbar')), findsOneWidget);
    expect(find.text('Failed to send message.'), findsOneWidget);
  });

  testWidgets(
      'Chat stream error surfaces SnackBar once without duplicating on rebuild',
      (WidgetTester tester) async {
    final errorRepo = _ErrorStreamMockRepo();
    final provider = ChatProvider(
      repository: errorRepo,
      populateSamples: false,
    );
    addTearDown(() {
      provider.dispose();
      errorRepo.dispose();
    });

    provider.initializeForUser(userId: 'user_alice', userName: 'Alice');
    await provider.startConversationWithUser(
      peerId: 'user_bob',
      peerName: 'Bob',
    );

    await tester.pumpWidget(_buildChatScreenTestApp(chatProvider: provider));
    errorRepo.messagesController.add([]);
    await tester.pumpAndSettle();

    // Emit stream error
    errorRepo.messagesController.addError(Exception('Network down'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('chat_error_snackbar')), findsOneWidget);
    expect(find.text('Could not load messages.'), findsOneWidget);

    // Trigger an unrelated rebuild; SnackBar count must remain 1 (no duplicate)
    provider.setActivePeer(peerId: 'user_bob', peerName: 'Bob Updated');
    await tester.pump();
    expect(find.byKey(const Key('chat_error_snackbar')), findsOneWidget);
  });

  testWidgets('Disposing ChatScreen while sendMessage is in-flight is safe',
      (WidgetTester tester) async {
    final gate = Completer<void>();
    mockRepo.nextSendMessageGate = gate;
    mockRepo.shouldFailNextSendMessage = true;

    await tester.pumpWidget(
      _buildChatScreenTestApp(chatProvider: chatProvider),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('chat_input_field')),
      'In-flight message',
    );
    await tester.tap(find.byKey(const Key('chat_send_button')));
    await tester.pump();

    // Unmount ChatScreen before sendMessage completes
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpAndSettle();

    // Resolve the pending failure after disposal — must not throw
    gate.complete();
    await tester.pumpAndSettle();
  });

  group('Target and source language selection & translation flow', () {
    testWidgets(
      'Selecting target language updates LanguageProvider, individual translation, RTL display, and re-translation destination without cache collision',
      (WidgetTester tester) async {
        final fakeEngine = _TargetAwareFakeEngine();
        final translationService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final langProvider = LanguageProvider()..setAutoTranslateIncoming(false);
        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: translationService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await localRepo.sendMessage(
          message: MessageModel.create(
            id: 'msg_en_1',
            chatId: 'user_alice_user_bob',
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Hello friend',
            originalLanguage: 'en',
          ),
        );

        await tester.pumpWidget(
          _buildChatScreenTestApp(
            chatProvider: localProvider,
            languageProvider: langProvider,
          ),
        );
        await tester.pumpAndSettle();

        // 1. Select Urdu (RTL) as target language via target badge
        await tester.tap(find.byKey(const Key('chat_target_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Urdu',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ur')));
        await tester.pumpAndSettle();

        expect(langProvider.targetLanguage.code, equals('ur'));
        expect(find.text('UR'), findsWidgets);
        expect(find.text('Translate to UR'), findsOneWidget);

        // 2. Individual message translation uses Urdu & displays RTL
        await tester.tap(find.byKey(const Key('translate_button')));
        await tester.pumpAndSettle();

        expect(find.text('سلام اردو'), findsOneWidget);
        expect(
          localProvider.messages.first.targetDirection,
          equals('rtl'),
        );
        final rtlWidget = tester.widget<Directionality>(
          find
              .ancestor(
                of: find.text('سلام اردو'),
                matching: find.byType(Directionality),
              )
              .first,
        );
        expect(rtlWidget.textDirection, equals(TextDirection.rtl));

        // 3. Change target language to Arabic via Language Pair sheet
        await tester.tap(find.byKey(const Key('chat_language_pair_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('target_language_option')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Arabic',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ar')));
        await tester.pumpAndSettle();

        expect(langProvider.targetLanguage.code, equals('ar'));
        expect(find.text('Translate to AR'), findsOneWidget);

        // 4. Re-translate: cache does NOT reuse Urdu result for Arabic
        await tester.tap(find.byKey(const Key('translate_button')));
        await tester.pumpAndSettle();

        expect(find.text('مرحبا عربي'), findsOneWidget);
        expect(fakeEngine.calls.length, equals(2));
        expect(fakeEngine.calls[0], startsWith('en->ur:'));
        expect(fakeEngine.calls[1], startsWith('en->ar:'));
      },
    );

    testWidgets(
      'Translate-all uses selected target language and source-language selection still works',
      (WidgetTester tester) async {
        final fakeEngine = _TargetAwareFakeEngine();
        final translationService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final langProvider = LanguageProvider()..setAutoTranslateIncoming(false);
        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: translationService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await localRepo.sendMessage(
          message: MessageModel.create(
            id: 'msg_en_bulk',
            chatId: 'user_alice_user_bob',
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Good morning',
            originalLanguage: 'en',
          ),
        );

        await tester.pumpWidget(
          _buildChatScreenTestApp(
            chatProvider: localProvider,
            languageProvider: langProvider,
          ),
        );
        await tester.pumpAndSettle();

        // Source language selection via Language Pair sheet
        await tester.tap(find.byKey(const Key('chat_language_pair_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('source_language_option')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Spanish',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_es')));
        await tester.pumpAndSettle();
        expect(langProvider.sourceLanguage.code, equals('es'));

        // Target language selection to Urdu
        await tester.tap(find.byKey(const Key('chat_target_language_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('language_picker_search_field')),
          'Urdu',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('language_tile_ur')));
        await tester.pumpAndSettle();

        // Tap Translate All
        await tester.tap(find.byKey(const Key('chat_translate_all_button')));
        await tester.pumpAndSettle();

        expect(find.text('سلام اردو'), findsOneWidget);
        expect(find.text('Translated 1 message to Urdu'), findsOneWidget);
      },
    );

    testWidgets(
      'Translation failure shows failure SnackBar and unsupported language throws TranslationException',
      (WidgetTester tester) async {
        final fakeEngine = _TargetAwareFakeEngine()..shouldThrow = true;
        final translationService = TranslationService(engine: fakeEngine);
        final localRepo = MockChatRepository();
        final langProvider = LanguageProvider()..setAutoTranslateIncoming(false);
        langProvider.setTargetLanguageFromCode('ur');

        final localProvider = ChatProvider(
          repository: localRepo,
          translationService: translationService,
          populateSamples: false,
        );
        addTearDown(() {
          localProvider.dispose();
          localRepo.dispose();
        });

        localProvider.initializeForUser(
          userId: 'user_alice',
          userName: 'Alice',
        );
        await localProvider.startConversationWithUser(
          peerId: 'user_bob',
          peerName: 'Bob',
        );
        await localRepo.sendMessage(
          message: MessageModel.create(
            id: 'msg_en_fail',
            chatId: 'user_alice_user_bob',
            senderId: 'user_bob',
            senderName: 'Bob',
            receiverId: 'user_alice',
            originalContent: 'Hello',
            originalLanguage: 'en',
          ),
        );

        await tester.pumpWidget(
          _buildChatScreenTestApp(
            chatProvider: localProvider,
            languageProvider: langProvider,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('translate_button')));
        await tester.pumpAndSettle();

        expect(
          find.text('Failed to translate message to Urdu'),
          findsOneWidget,
        );

        await expectLater(
          translationService.translateText(
            text: 'Hello',
            sourceLanguageCode: 'en',
            targetLanguageCode: 'zz_invalid',
          ),
          throwsA(isA<TranslationException>()),
        );
      },
    );
  });

  group('Demo-only actions visibility', () {
    testWidgets(
      'live repository mode hides demo menu and Load Sample Messages button while preserving translation actions',
      (WidgetTester tester) async {
        expect(chatProvider.isDemoMode, isFalse);

        await tester.pumpWidget(
          _buildChatScreenTestApp(chatProvider: chatProvider),
        );
        await tester.pumpAndSettle();

        // Empty state is shown, without Load Sample Messages button
        expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
        expect(find.byKey(const Key('btn_load_sample_messages')), findsNothing);
        expect(find.text('Load Sample Messages'), findsNothing);

        // Demo-only overflow menu is hidden; live translation buttons remain visible
        expect(find.byKey(const Key('chat_menu_button')), findsNothing);
        expect(find.text('Clear Conversation'), findsNothing);
        expect(
          find.byKey(const Key('chat_translate_all_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('chat_language_pair_button')),
          findsOneWidget,
        );

        // Sending a live message still works, and programmatic demo methods are no-ops
        await tester.enterText(
          find.byKey(const Key('chat_input_field')),
          'Live message',
        );
        await tester.tap(find.byKey(const Key('chat_send_button')));
        await tester.pumpAndSettle();
        expect(find.text('Live message'), findsOneWidget);

        chatProvider.clearMessages();
        chatProvider.loadSampleMessages();
        await tester.pump();
        expect(chatProvider.messageCount, equals(1));
        expect(find.text('Live message'), findsOneWidget);
      },
    );

    testWidgets(
      'demo mode shows Load Sample Messages and Clear Conversation menu actions and empty-state button',
      (WidgetTester tester) async {
        final demoProvider = ChatProvider(populateSamples: true);
        addTearDown(demoProvider.dispose);
        expect(demoProvider.isDemoMode, isTrue);

        await tester.pumpWidget(
          _buildChatScreenTestApp(chatProvider: demoProvider),
        );
        await tester.pumpAndSettle();

        expect(demoProvider.messageCount, equals(3));
        expect(find.byKey(const Key('chat_menu_button')), findsOneWidget);

        // Open menu and tap Clear Conversation
        await tester.tap(find.byKey(const Key('chat_menu_button')));
        await tester.pumpAndSettle();
        expect(find.text('Load Sample Messages'), findsOneWidget);
        expect(find.text('Clear Conversation'), findsOneWidget);

        await tester.tap(find.text('Clear Conversation'));
        await tester.pumpAndSettle();

        expect(demoProvider.isEmpty, isTrue);
        expect(find.byKey(const Key('chat_empty_state')), findsOneWidget);
        expect(
          find.byKey(const Key('btn_load_sample_messages')),
          findsOneWidget,
        );

        // Reload sample messages from empty-state button
        await tester.tap(find.byKey(const Key('btn_load_sample_messages')));
        await tester.pumpAndSettle();

        expect(demoProvider.messageCount, equals(3));
        expect(find.byKey(const Key('chat_message_list')), findsOneWidget);
      },
    );
  });
}
