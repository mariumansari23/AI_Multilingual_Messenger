import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/services/translation_service.dart';
import 'package:ai_multilingual_messenger/services/voice_storage_service.dart';

import '../../helpers/mock_chat_repository.dart';

class _FakeTranslationEngine implements TranslationEngine {
  final List<String> calls = [];
  bool shouldThrow = false;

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
    if (shouldThrow) throw Exception('Translation failed');
    return '[${targetLanguage.bcpCode}] $text';
  }
}

class _FakeVoiceStorageService implements VoiceStorageService {
  bool shouldThrow = false;
  int uploadCalls = 0;

  @override
  Future<String> uploadAudio({
    required List<int> bytes,
    required String filename,
  }) async {
    uploadCalls++;
    if (shouldThrow) throw Exception('Upload failed');
    return 'https://res.cloudinary.com/demo/video/upload/$filename';
  }
}

void main() {
  late MockChatRepository repo;
  late _FakeTranslationEngine engine;
  late _FakeVoiceStorageService storage;
  late ChatProvider provider;

  setUp(() async {
    repo = MockChatRepository();
    engine = _FakeTranslationEngine();
    storage = _FakeVoiceStorageService();
    provider = ChatProvider(
      repository: repo,
      translationService: TranslationService(engine: engine),
      voiceStorageService: storage,
      populateSamples: false,
    );
    provider.initializeForUser(
      userId: 'user_alice',
      userName: 'Alice',
      preferredLanguage: 'en',
    );
    await provider.startConversationWithUser(
      peerId: 'user_bob',
      peerName: 'Bob',
      peerLanguage: 'es',
    );
  });

  tearDown(() {
    provider.dispose();
    repo.dispose();
  });

  test('auto-translates incoming foreign text message when enabled', () async {
    provider.setIncomingTranslationConfig(
      targetLanguageCode: 'en',
      autoTranslateIncoming: true,
    );

    await repo.sendMessage(
      message: MessageModel.create(
        id: 'm_in_1',
        chatId: 'user_alice_user_bob',
        senderId: 'user_bob',
        senderName: 'Bob',
        receiverId: 'user_alice',
        originalContent: 'Hola amigo',
        originalLanguage: 'es',
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 50));

    final msg = provider.messages.firstWhere((m) => m.id == 'm_in_1');
    expect(msg.translatedContent, equals('[en] Hola amigo'));
    expect(msg.targetLanguage, equals('en'));
    expect(engine.calls, contains('es->en:Hola amigo'));
  });

  test('skips auto-translation when disabled', () async {
    provider.setIncomingTranslationConfig(
      targetLanguageCode: 'en',
      autoTranslateIncoming: false,
    );

    await repo.sendMessage(
      message: MessageModel.create(
        id: 'm_in_2',
        chatId: 'user_alice_user_bob',
        senderId: 'user_bob',
        senderName: 'Bob',
        receiverId: 'user_alice',
        originalContent: 'Buenos dias',
        originalLanguage: 'es',
      ),
    );

    await Future<void>.delayed(const Duration(milliseconds: 50));
    final msg = provider.messages.firstWhere((m) => m.id == 'm_in_2');
    expect(msg.translatedContent, isNull);
    expect(engine.calls, isEmpty);
  });

  test('sendVoiceMessage uploads audio and persists audio message with transcript',
      () async {
    final ok = await provider.sendVoiceMessage(
      audioBytes: [1, 2, 3, 4],
      durationMs: 2500,
      languageCode: 'en',
      transcript: 'Testing voice note',
    );

    expect(ok, isTrue);
    expect(storage.uploadCalls, equals(1));
    final msg = provider.messages.last;
    expect(msg.type, equals(MessageType.audio));
    expect(msg.audioUrl, startsWith('https://res.cloudinary.com/'));
    expect(msg.audioDurationMs, equals(2500));
    expect(msg.transcript, equals('Testing voice note'));
  });

  test('sendVoiceMessage rolls back optimistic message on upload failure',
      () async {
    storage.shouldThrow = true;
    final ok = await provider.sendVoiceMessage(
      audioBytes: [1, 2, 3],
      durationMs: 1200,
      languageCode: 'en',
    );

    expect(ok, isFalse);
    expect(provider.messages, isEmpty);
    expect(provider.errorMessage, isNotNull);
  });

  test('saveConversationPreferences and loadConversationPreferences round-trip',
      () async {
    final saved = await provider.saveConversationPreferences(
      typingLanguage: 'fr',
      incomingTargetLanguage: 'de',
      autoTranslateIncoming: false,
    );
    expect(saved, isTrue);

    final loaded =
        await provider.loadConversationPreferences('user_alice_user_bob');
    expect(loaded, isNotNull);
    expect(loaded!.myTypingLanguage, equals('fr'));
    expect(loaded.incomingTargetLanguage, equals('de'));
    expect(loaded.autoTranslateIncoming, isFalse);
  });
}
