import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ai_multilingual_messenger/services/voice_recording_service.dart';

class _FakeRecorderEngine implements VoiceRecorderEngine {
  MicrophonePermissionResult permissionResult =
      MicrophonePermissionResult.granted;
  bool shouldThrowOnStart = false;
  bool shouldThrowOnStop = false;
  String? lastStartedPath;
  bool cancelled = false;
  bool disposed = false;
  String? stopResultPath;

  @override
  Future<MicrophonePermissionResult> requestPermission() async =>
      permissionResult;

  @override
  Future<void> startRecording(String outputPath) async {
    if (shouldThrowOnStart) throw Exception('Mic busy');
    lastStartedPath = outputPath;
  }

  @override
  Future<String?> stopRecording() async {
    if (shouldThrowOnStop) throw Exception('Stop failed');
    return stopResultPath ?? lastStartedPath;
  }

  @override
  Future<void> cancelRecording() async {
    cancelled = true;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

void main() {
  late Directory tempDir;
  late _FakeRecorderEngine engine;
  late VoiceRecordingService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('voice_rec_test_');
    engine = _FakeRecorderEngine();
    service = VoiceRecordingService(
      engine: engine,
      tempDirProvider: () async => tempDir.path,
    );
  });

  tearDown(() async {
    service.dispose();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('startRecording returns false when permission denied', () async {
    engine.permissionResult = MicrophonePermissionResult.denied;
    final ok = await service.startRecording();
    expect(ok, isFalse);
    expect(service.isRecording, isFalse);
    expect(service.errorMessage, isNotNull);
  });

  test('startRecording returns false when permanently denied', () async {
    engine.permissionResult = MicrophonePermissionResult.permanentlyDenied;
    final ok = await service.startRecording();
    expect(ok, isFalse);
    expect(service.errorMessage, contains('permanently denied'));
  });

  test('startRecording and stopRecording produce VoiceRecordingResult', () async {
    final ok = await service.startRecording();
    expect(ok, isTrue);
    expect(service.isRecording, isTrue);
    expect(engine.lastStartedPath, isNotNull);

    // Write dummy audio bytes to the started path
    await File(engine.lastStartedPath!).writeAsBytes([1, 2, 3, 4]);

    final result = await service.stopRecording();
    expect(result, isNotNull);
    expect(result!.filePath, equals(engine.lastStartedPath));
    expect(result.bytes, equals([1, 2, 3, 4]));
    expect(result.durationMs, greaterThanOrEqualTo(200));
    expect(service.isRecording, isFalse);
  });

  test('cancelRecording stops recording and deletes temp file', () async {
    await service.startRecording();
    final path = engine.lastStartedPath!;
    await File(path).writeAsBytes([10, 20]);

    await service.cancelRecording();
    expect(service.isRecording, isFalse);
    expect(engine.cancelled, isTrue);
    expect(await File(path).exists(), isFalse);
  });
}
