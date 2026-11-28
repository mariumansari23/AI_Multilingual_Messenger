import 'package:flutter_test/flutter_test.dart';
import 'package:ai_multilingual_messenger/services/speech_transcription_service.dart';

class _FakeSpeechEngine implements SpeechTranscriptionEngine {
  bool initOk = true;
  List<String> codes = ['en', 'ur'];
  String? lastLocale;
  void Function(String, bool)? _onResult;
  bool stopped = false;
  bool cancelled = false;

  @override
  Future<bool> initialize({void Function(String status)? onStatus}) async =>
      initOk;

  @override
  Future<List<String>> availableLanguageCodes() async => codes;

  @override
  Future<void> startListening({
    required String localeId,
    required void Function(String recognizedText, bool isFinal) onResult,
  }) async {
    lastLocale = localeId;
    _onResult = onResult;
  }

  @override
  Future<void> stopListening() async {
    stopped = true;
  }

  @override
  Future<void> cancelListening() async {
    cancelled = true;
  }

  void emitResult(String text, {bool isFinal = false}) {
    _onResult?.call(text, isFinal);
  }
}

void main() {
  late _FakeSpeechEngine engine;
  late SpeechTranscriptionService service;

  setUp(() {
    engine = _FakeSpeechEngine();
    service = SpeechTranscriptionService(engine: engine);
  });

  test('startLiveTranscription returns false for unsupported language', () async {
    final started = await service.startLiveTranscription(languageCode: 'ja');
    expect(started, isFalse);
    expect(service.isListening, isFalse);
  });

  test('startLiveTranscription captures recognized text and stop returns it', () async {
    final started = await service.startLiveTranscription(languageCode: 'en');
    expect(started, isTrue);
    expect(service.isListening, isTrue);

    engine.emitResult('Hello from voice');
    final transcript = await service.stopLiveTranscription();
    expect(transcript, equals('Hello from voice'));
    expect(service.isListening, isFalse);
    expect(engine.stopped, isTrue);
  });

  test('cancelLiveTranscription clears captured transcript', () async {
    await service.startLiveTranscription(languageCode: 'en');
    engine.emitResult('Partial');
    await service.cancelLiveTranscription();
    expect(service.latestTranscript, isEmpty);
    expect(engine.cancelled, isTrue);
  });
}
