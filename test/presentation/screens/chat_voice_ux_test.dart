import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ai_multilingual_messenger/core/theme/app_theme.dart';
import 'package:ai_multilingual_messenger/data/models/message_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/chat_provider.dart';
import 'package:ai_multilingual_messenger/presentation/providers/language_provider.dart';
import 'package:ai_multilingual_messenger/presentation/screens/chat_screen.dart';
import 'package:ai_multilingual_messenger/services/speech_transcription_service.dart';
import 'package:ai_multilingual_messenger/services/voice_playback_service.dart';
import 'package:ai_multilingual_messenger/services/voice_recording_service.dart';
import 'package:ai_multilingual_messenger/services/voice_storage_service.dart';

import '../../helpers/mock_chat_repository.dart';

class _TestRecorderEngine implements VoiceRecorderEngine {
  String? path;
  @override
  Future<MicrophonePermissionResult> requestPermission() async =>
      MicrophonePermissionResult.granted;

  @override
  Future<void> startRecording(String outputPath) async {
    path = outputPath;
    File(outputPath).writeAsBytesSync([10, 20, 30]);
  }

  @override
  Future<String?> stopRecording() async => path;

  @override
  Future<void> cancelRecording() async {}

  @override
  Future<void> dispose() async {}
}

class _TestPlayerEngine implements VoicePlayerEngine {
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _done = StreamController<void>.broadcast();
  String? playedUrl;

  @override
  Stream<Duration> get onPositionChanged => _pos.stream;
  @override
  Stream<Duration> get onDurationChanged => _dur.stream;
  @override
  Stream<void> get onPlayerComplete => _done.stream;

  @override
  Future<void> playUrl(String url) async {
    playedUrl = url;
  }

  @override
  Future<void> playFile(String filePath) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _pos.close();
    await _dur.close();
    await _done.close();
  }
}

class _TestSpeechEngine implements SpeechTranscriptionEngine {
  @override
  Future<bool> initialize({void Function(String status)? onStatus}) async =>
      true;

  @override
  Future<List<String>> availableLanguageCodes() async => ['en'];

  @override
  Future<void> startListening({
    required String localeId,
    required void Function(String recognizedText, bool isFinal) onResult,
  }) async {
    onResult('Voice transcript sample', true);
  }

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> cancelListening() async {}
}

class _TestVoiceStorage implements VoiceStorageService {
  @override
  Future<String> uploadAudio({
    required List<int> bytes,
    required String filename,
  }) async =>
      'https://example.com/voice/$filename';
}

void main() {
  late Directory tempDir;
  late MockChatRepository repo;
  late ChatProvider chatProvider;
  late LanguageProvider langProvider;
  late VoiceRecordingService recorder;
  late VoicePlaybackService playback;
  late SpeechTranscriptionService transcription;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('chat_voice_ux_');
    repo = MockChatRepository();
    chatProvider = ChatProvider(
      repository: repo,
      voiceStorageService: _TestVoiceStorage(),
      populateSamples: false,
    );
    chatProvider.initializeForUser(userId: 'user_alice', userName: 'Alice');
    await chatProvider.startConversationWithUser(
      peerId: 'user_bob',
      peerName: 'Bob',
    );
    langProvider = LanguageProvider();
    recorder = VoiceRecordingService(
      engine: _TestRecorderEngine(),
      tempDirProvider: () async => tempDir.path,
    );
    playback = VoicePlaybackService(engine: _TestPlayerEngine());
    transcription = SpeechTranscriptionService(engine: _TestSpeechEngine());
  });

  tearDown(() async {
    recorder.dispose();
    playback.dispose();
    chatProvider.dispose();
    repo.dispose();
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
  });

  Widget buildApp() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: langProvider),
        ChangeNotifierProvider.value(value: chatProvider),
        ChangeNotifierProvider.value(value: recorder),
        ChangeNotifierProvider.value(value: playback),
        Provider.value(value: transcription),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ChatScreen(),
      ),
    );
  }

  testWidgets('auto-translate banner and language settings toggle work',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('auto_translate_banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('chat_language_pair_button')));
    await tester.pumpAndSettle();

    expect(find.text('Language & Translation Settings'), findsOneWidget);
    expect(find.byKey(const Key('auto_translate_toggle')), findsOneWidget);

    await tester.tap(find.byKey(const Key('auto_translate_toggle')));
    await tester.pumpAndSettle();

    expect(langProvider.autoTranslateIncoming, isFalse);
    expect(chatProvider.autoTranslateIncoming, isFalse);
  });

  testWidgets('voice recording bar sends voice message and renders voice bubble',
      (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('chat_mic_button')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();

    expect(find.byKey(const Key('voice_recording_bar')), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('voice_send_button')));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('voice_recording_bar')), findsNothing);
    expect(chatProvider.messages.length, equals(1));
    final msg = chatProvider.messages.first;
    expect(msg.type, equals(MessageType.audio));
    expect(find.byKey(Key('voice_play_button_${msg.id}')), findsOneWidget);
    expect(find.text('Voice transcript sample'), findsOneWidget);
  });

  testWidgets('hide and show translation toggle works in MessageBubble',
      (tester) async {
    await repo.sendMessage(
      message: MessageModel.create(
        id: 'm_trans_toggle',
        chatId: 'user_alice_user_bob',
        senderId: 'user_bob',
        senderName: 'Bob',
        receiverId: 'user_alice',
        originalContent: 'Hola',
        originalLanguage: 'es',
        translatedContent: 'Hello',
        targetLanguage: 'en',
      ),
    );

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Hello'), findsOneWidget);
    await tester.tap(find.byKey(const Key('toggle_translation_m_trans_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsNothing);
    expect(find.text('Show translation'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_translation_m_trans_toggle')));
    await tester.pumpAndSettle();
    expect(find.text('Hello'), findsOneWidget);
  });
}
