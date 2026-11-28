import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

/// Result of a completed voice recording.
class VoiceRecordingResult {
  const VoiceRecordingResult({
    required this.filePath,
    required this.durationMs,
    this.bytes,
  });

  final String filePath;
  final int durationMs;
  final Uint8List? bytes;
}

/// Permission status for microphone access.
enum MicrophonePermissionResult {
  granted,
  denied,
  permanentlyDenied,
}

/// Abstract recording engine enabling deterministic testing without device mic.
abstract class VoiceRecorderEngine {
  Future<MicrophonePermissionResult> requestPermission();
  Future<void> startRecording(String outputPath);
  Future<String?> stopRecording();
  Future<void> cancelRecording();
  Future<void> dispose();
}

/// Production recording engine backed by `record` and `permission_handler`.
class RecordVoiceRecorderEngine implements VoiceRecorderEngine {
  RecordVoiceRecorderEngine({AudioRecorder? recorder})
      : _recorder = recorder ?? AudioRecorder();

  final AudioRecorder _recorder;

  @override
  Future<MicrophonePermissionResult> requestPermission() async {
    final status = await Permission.microphone.request();
    if (status.isGranted || status.isLimited) {
      return MicrophonePermissionResult.granted;
    }
    if (status.isPermanentlyDenied) {
      return MicrophonePermissionResult.permanentlyDenied;
    }
    return MicrophonePermissionResult.denied;
  }

  @override
  Future<void> startRecording(String outputPath) async {
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 22050,
        numChannels: 1,
      ),
      path: outputPath,
    );
  }

  @override
  Future<String?> stopRecording() => _recorder.stop();

  @override
  Future<void> cancelRecording() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Manages voice recording lifecycle, duration tracking, cancellation, and cleanup.
class VoiceRecordingService extends ChangeNotifier {
  VoiceRecordingService({
    VoiceRecorderEngine? engine,
    Future<String> Function()? tempDirProvider,
  })  : _engine = engine ?? RecordVoiceRecorderEngine(),
        _tempDirProvider = tempDirProvider ??
            (() async => (await getTemporaryDirectory()).path);

  final VoiceRecorderEngine _engine;
  final Future<String> Function() _tempDirProvider;

  bool _isDisposed = false;
  bool _isRecording = false;
  int _elapsedMs = 0;
  String? _currentFilePath;
  String? _errorMessage;
  Timer? _timer;
  DateTime? _startedAt;

  bool get isRecording => _isRecording;
  int get elapsedMs => _elapsedMs;
  String? get errorMessage => _errorMessage;

  /// Starts recording after verifying microphone permission.
  ///
  /// Returns `true` if recording started, `false` if permission was denied or
  /// recording failed to start.
  Future<bool> startRecording() async {
    if (_isDisposed || _isRecording) return false;
    _errorMessage = null;

    try {
      final perm = await _engine.requestPermission();
      if (_isDisposed) return false;
      if (perm == MicrophonePermissionResult.permanentlyDenied) {
        _errorMessage =
            'Microphone permission permanently denied. Please enable it in device settings.';
        notifyListeners();
        return false;
      }
      if (perm != MicrophonePermissionResult.granted) {
        _errorMessage = 'Microphone permission is required to record voice messages.';
        notifyListeners();
        return false;
      }

      final dir = await _tempDirProvider();
      if (_isDisposed) return false;

      final path =
          '$dir${Platform.pathSeparator}voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _engine.startRecording(path);
      if (_isDisposed) {
        await _engine.cancelRecording();
        return false;
      }

      _currentFilePath = path;
      _startedAt = DateTime.now();
      _elapsedMs = 0;
      _isRecording = true;
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (_isDisposed || !_isRecording || _startedAt == null) return;
        _elapsedMs = DateTime.now().difference(_startedAt!).inMilliseconds;
        notifyListeners();
      });
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('VoiceRecordingService startRecording error: $e');
      _isRecording = false;
      _timer?.cancel();
      _timer = null;
      _errorMessage = 'Could not start voice recording.';
      notifyListeners();
      return false;
    }
  }

  /// Stops the active recording and returns the recorded file result, or `null`
  /// if no recording was active or an error occurred.
  Future<VoiceRecordingResult?> stopRecording() async {
    if (!_isRecording) return null;
    _timer?.cancel();
    _timer = null;
    final durationMs = _startedAt != null
        ? DateTime.now().difference(_startedAt!).inMilliseconds
        : _elapsedMs;
    _isRecording = false;
    _startedAt = null;
    notifyListeners();

    try {
      final path = await _engine.stopRecording() ?? _currentFilePath;
      _currentFilePath = null;
      if (path == null || path.isEmpty) {
        _errorMessage = 'Recording produced no audio file.';
        notifyListeners();
        return null;
      }
      Uint8List? bytes;
      final file = File(path);
      if (await file.exists()) {
        bytes = await file.readAsBytes();
      }
      return VoiceRecordingResult(
        filePath: path,
        durationMs: durationMs < 200 ? 200 : durationMs,
        bytes: bytes,
      );
    } catch (e) {
      debugPrint('VoiceRecordingService stopRecording error: $e');
      _currentFilePath = null;
      _errorMessage = 'Could not finalize voice recording.';
      notifyListeners();
      return null;
    }
  }

  /// Cancels an active recording and cleans up any temporary file.
  Future<void> cancelRecording() async {
    _timer?.cancel();
    _timer = null;
    final path = _currentFilePath;
    _currentFilePath = null;
    _startedAt = null;
    _elapsedMs = 0;
    if (_isRecording) {
      _isRecording = false;
      notifyListeners();
      try {
        await _engine.cancelRecording();
      } catch (e) {
        debugPrint('VoiceRecordingService cancelRecording error: $e');
      }
    }
    if (path != null) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    _timer = null;
    _engine.dispose();
    super.dispose();
  }
}
