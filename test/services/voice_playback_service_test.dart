import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ai_multilingual_messenger/services/voice_playback_service.dart';

class _FakePlayerEngine implements VoicePlayerEngine {
  final _posController = StreamController<Duration>.broadcast();
  final _durController = StreamController<Duration>.broadcast();
  final _completeController = StreamController<void>.broadcast();

  String? lastUrl;
  String? lastFile;
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  bool throwOnPlay = false;

  @override
  Stream<Duration> get onPositionChanged => _posController.stream;

  @override
  Stream<Duration> get onDurationChanged => _durController.stream;

  @override
  Stream<void> get onPlayerComplete => _completeController.stream;

  @override
  Future<void> playUrl(String url) async {
    if (throwOnPlay) throw Exception('Network error');
    lastUrl = url;
  }

  @override
  Future<void> playFile(String filePath) async {
    if (throwOnPlay) throw Exception('File error');
    lastFile = filePath;
  }

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    await _posController.close();
    await _durController.close();
    await _completeController.close();
  }

  void emitPosition(Duration d) => _posController.add(d);
  void emitDuration(Duration d) => _durController.add(d);
  void emitComplete() => _completeController.add(null);
}

void main() {
  late _FakePlayerEngine engine;
  late VoicePlaybackService service;

  setUp(() {
    engine = _FakePlayerEngine();
    service = VoicePlaybackService(engine: engine);
  });

  tearDown(() {
    service.dispose();
  });

  test('togglePlay starts playback, pauses, and resumes', () async {
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/a.m4a',
      fallbackDurationMs: 4000,
    );
    expect(service.isMessagePlaying('m1'), isTrue);
    expect(engine.lastUrl, equals('https://example.com/a.m4a'));

    // Emit progress
    engine.emitPosition(const Duration(seconds: 2));
    await Future<void>.delayed(Duration.zero);
    expect(service.progressFor('m1', fallbackDurationMs: 4000), closeTo(0.5, 0.01));

    // Pause
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/a.m4a',
    );
    expect(service.isMessagePlaying('m1'), isFalse);
    expect(engine.pauseCount, equals(1));

    // Resume
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/a.m4a',
    );
    expect(service.isMessagePlaying('m1'), isTrue);
    expect(engine.resumeCount, equals(1));
  });

  test('switching to another message stops previous playback', () async {
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/1.m4a',
    );
    await service.togglePlay(
      messageId: 'm2',
      source: 'https://example.com/2.m4a',
    );
    expect(engine.stopCount, equals(1));
    expect(service.activeMessageId, equals('m2'));
    expect(service.isMessagePlaying('m2'), isTrue);
  });

  test('completion resets active message and playing state', () async {
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/1.m4a',
    );
    engine.emitComplete();
    await Future<void>.delayed(Duration.zero);
    expect(service.isPlaying, isFalse);
    expect(service.activeMessageId, isNull);
  });

  test('play error clears state and sets errorMessage', () async {
    engine.throwOnPlay = true;
    await service.togglePlay(
      messageId: 'm1',
      source: 'https://example.com/bad.m4a',
    );
    expect(service.isPlaying, isFalse);
    expect(service.activeMessageId, isNull);
    expect(service.errorMessage, isNotNull);
  });
}
