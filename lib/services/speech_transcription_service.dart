import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Abstract contract for live speech-to-text recognition during voice recording.
abstract class SpeechTranscriptionEngine {
  Future<bool> initialize({void Function(String status)? onStatus});
  Future<List<String>> availableLanguageCodes();
  Future<void> startListening({
    required String localeId,
    required void Function(String recognizedText, bool isFinal) onResult,
  });
  Future<void> stopListening();
  Future<void> cancelListening();
}

/// Production speech recognition engine backed by `speech_to_text`.
///
/// Note: `speech_to_text` captures live microphone speech during recording;
/// it does not perform offline transcription of pre-recorded audio files, and
/// supported locales depend on the host OS speech recognizer.
class DeviceSpeechTranscriptionEngine implements SpeechTranscriptionEngine {
  DeviceSpeechTranscriptionEngine({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;
  List<LocaleName> _cachedLocales = const [];

  @override
  Future<bool> initialize({void Function(String status)? onStatus}) async {
    if (_initialized) return true;
    _initialized = await _speech.initialize(
      onStatus: onStatus,
      onError: (e) => debugPrint('SpeechToText error: ${e.errorMsg}'),
    );
    if (_initialized) {
      _cachedLocales = await _speech.locales();
    }
    return _initialized;
  }

  @override
  Future<List<String>> availableLanguageCodes() async {
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) return const [];
    }
    return _cachedLocales
        .map((l) => l.localeId.split(RegExp(r'[_-]')).first.toLowerCase())
        .toSet()
        .toList();
  }

  String _resolveLocaleId(String languageCode) {
    final clean = languageCode.trim().toLowerCase();
    for (final locale in _cachedLocales) {
      final prefix = locale.localeId.split(RegExp(r'[_-]')).first.toLowerCase();
      if (prefix == clean) return locale.localeId;
    }
    return clean;
  }

  @override
  Future<void> startListening({
    required String localeId,
    required void Function(String recognizedText, bool isFinal) onResult,
  }) async {
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) return;
    }
    final resolved = _resolveLocaleId(localeId);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: false,
        localeId: resolved,
      ),
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
  }

  @override
  Future<void> stopListening() => _speech.stop();

  @override
  Future<void> cancelListening() => _speech.cancel();
}

/// Coordinates live speech transcription capability checks and session capture.
class SpeechTranscriptionService {
  SpeechTranscriptionService({SpeechTranscriptionEngine? engine})
      : _engine = engine ?? DeviceSpeechTranscriptionEngine();

  final SpeechTranscriptionEngine _engine;

  String _latestTranscript = '';
  bool _isListening = false;

  String get latestTranscript => _latestTranscript.trim();
  bool get isListening => _isListening;

  /// Checks whether device speech recognition supports [languageCode].
  Future<bool> isLanguageSupported(String languageCode) async {
    try {
      final codes = await _engine.availableLanguageCodes();
      return codes.contains(languageCode.trim().toLowerCase());
    } catch (_) {
      return false;
    }
  }

  /// Attempts to start live transcription for [languageCode].
  ///
  /// Returns `true` if started, `false` if speech recognition is unavailable
  /// for [languageCode] on this device (caller should still allow audio-only
  /// recording without failing).
  Future<bool> startLiveTranscription({required String languageCode}) async {
    _latestTranscript = '';
    try {
      final ok = await _engine.initialize();
      if (!ok) return false;
      final supported = await isLanguageSupported(languageCode);
      if (!supported) return false;
      _isListening = true;
      await _engine.startListening(
        localeId: languageCode,
        onResult: (text, _) {
          if (text.trim().isNotEmpty) {
            _latestTranscript = text.trim();
          }
        },
      );
      return true;
    } catch (e) {
      debugPrint('SpeechTranscriptionService start error: $e');
      _isListening = false;
      return false;
    }
  }

  /// Stops live transcription and returns the captured transcript, or `null`
  /// if nothing was recognized.
  Future<String?> stopLiveTranscription() async {
    if (_isListening) {
      _isListening = false;
      try {
        await _engine.stopListening();
      } catch (_) {}
    }
    final text = _latestTranscript.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> cancelLiveTranscription() async {
    _latestTranscript = '';
    if (_isListening) {
      _isListening = false;
      try {
        await _engine.cancelListening();
      } catch (_) {}
    }
  }
}
