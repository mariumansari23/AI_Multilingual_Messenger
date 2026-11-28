import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Abstract audio player engine enabling unit/widget testing without native audio.
abstract class VoicePlayerEngine {
  Stream<Duration> get onPositionChanged;
  Stream<Duration> get onDurationChanged;
  Stream<void> get onPlayerComplete;

  Future<void> playUrl(String url);
  Future<void> playFile(String filePath);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

/// Production audio player backed by `audioplayers`.
class AudioPlayersVoiceEngine implements VoicePlayerEngine {
  AudioPlayersVoiceEngine({AudioPlayer? player})
      : _player = player ?? AudioPlayer();

  final AudioPlayer _player;

  @override
  Stream<Duration> get onPositionChanged => _player.onPositionChanged;

  @override
  Stream<Duration> get onDurationChanged => _player.onDurationChanged;

  @override
  Stream<void> get onPlayerComplete => _player.onPlayerComplete;

  @override
  Future<void> playUrl(String url) => _player.play(UrlSource(url));

  @override
  Future<void> playFile(String filePath) => _player.play(DeviceFileSource(filePath));

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Manages single-session voice message playback across the chat screen.
///
/// Starting playback for a new message automatically stops any currently
/// playing message, preventing overlapping audio streams.
class VoicePlaybackService extends ChangeNotifier {
  VoicePlaybackService({VoicePlayerEngine? engine})
      : _engine = engine ?? AudioPlayersVoiceEngine() {
    _posSub = _engine.onPositionChanged.listen((pos) {
      if (_isDisposed) return;
      _position = pos;
      notifyListeners();
    });
    _durSub = _engine.onDurationChanged.listen((dur) {
      if (_isDisposed) return;
      _duration = dur;
      notifyListeners();
    });
    _completeSub = _engine.onPlayerComplete.listen((_) {
      if (_isDisposed) return;
      _isPlaying = false;
      _isLoading = false;
      _position = Duration.zero;
      _activeMessageId = null;
      notifyListeners();
    });
  }

  final VoicePlayerEngine _engine;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<void>? _completeSub;

  bool _isDisposed = false;
  String? _activeMessageId;
  bool _isPlaying = false;
  bool _isLoading = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  String? _errorMessage;

  String? get activeMessageId => _activeMessageId;
  bool get isPlaying => _isPlaying;
  bool get isLoading => _isLoading;
  Duration get position => _position;
  Duration get duration => _duration;
  String? get errorMessage => _errorMessage;

  bool isMessagePlaying(String messageId) =>
      _activeMessageId == messageId && _isPlaying;

  bool isMessageLoading(String messageId) =>
      _activeMessageId == messageId && _isLoading;

  double progressFor(String messageId, {int? fallbackDurationMs}) {
    if (_activeMessageId != messageId) return 0.0;
    final totalMs = _duration.inMilliseconds > 0
        ? _duration.inMilliseconds
        : (fallbackDurationMs ?? 0);
    if (totalMs <= 0) return 0.0;
    return (_position.inMilliseconds / totalMs).clamp(0.0, 1.0);
  }

  /// Toggles play/pause for [messageId] using [source] (HTTPS URL or local path).
  Future<void> togglePlay({
    required String messageId,
    required String source,
    bool isLocalFile = false,
    int? fallbackDurationMs,
  }) async {
    if (_isDisposed) return;
    _errorMessage = null;

    // Pause or resume current message.
    if (_activeMessageId == messageId) {
      if (_isPlaying) {
        try {
          await _engine.pause();
          if (_isDisposed) return;
          _isPlaying = false;
          notifyListeners();
        } catch (e) {
          _setPlayError('Could not pause audio.');
        }
        return;
      } else if (!_isLoading && _position > Duration.zero) {
        try {
          await _engine.resume();
          if (_isDisposed) return;
          _isPlaying = true;
          notifyListeners();
        } catch (e) {
          _setPlayError('Could not resume audio.');
        }
        return;
      }
    }

    // Switch to a different message: stop any active playback first.
    if (_activeMessageId != null && _activeMessageId != messageId) {
      try {
        await _engine.stop();
      } catch (_) {}
    }

    _activeMessageId = messageId;
    _isLoading = true;
    _isPlaying = false;
    _position = Duration.zero;
    _duration = fallbackDurationMs != null
        ? Duration(milliseconds: fallbackDurationMs)
        : Duration.zero;
    notifyListeners();

    try {
      if (isLocalFile) {
        await _engine.playFile(source);
      } else {
        await _engine.playUrl(source);
      }
      if (_isDisposed || _activeMessageId != messageId) return;
      _isLoading = false;
      _isPlaying = true;
      notifyListeners();
    } catch (e) {
      debugPrint('VoicePlaybackService play error: $e');
      if (_isDisposed) return;
      _isLoading = false;
      _isPlaying = false;
      _activeMessageId = null;
      _setPlayError('Could not play voice message.');
    }
  }

  Future<void> stopAll() async {
    if (_activeMessageId == null && !_isPlaying) return;
    _activeMessageId = null;
    _isPlaying = false;
    _isLoading = false;
    _position = Duration.zero;
    notifyListeners();
    try {
      await _engine.stop();
    } catch (_) {}
  }

  void _setPlayError(String message) {
    _errorMessage = message;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _posSub?.cancel();
    _durSub?.cancel();
    _completeSub?.cancel();
    _engine.dispose();
    super.dispose();
  }
}
