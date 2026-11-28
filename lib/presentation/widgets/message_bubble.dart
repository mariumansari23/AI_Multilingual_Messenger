import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/models/message_model.dart';
import '../../services/voice_playback_service.dart';

/// A modern, responsive chat bubble designed for multilingual conversations.
///
/// **Architectural Key Principle:**
/// - **Outer Bubble Alignment:** Outgoing (sent) messages align to the trailing
///   side of the chat; incoming (received) messages align to the leading side.
/// - **Internal Script Directionality:** The text *inside* each bubble respects its
///   own language direction ([message.originalTextDirection]), independent of
///   app-level text direction or outer bubble position.
///
/// Supports sender attribution, language code badges, timestamps, message status,
/// interactive per-message translation triggering, and voice message playback.
class MessageBubble extends StatefulWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.isTranslating = false,
    this.targetLanguageCode,
    this.onTranslate,
  });

  /// The message data to render.
  final MessageModel message;

  /// Whether this message was sent by the currently authenticated user.
  final bool isMe;

  /// Whether this specific message is currently being translated.
  final bool isTranslating;

  /// The target language code for the translate action button label (e.g. 'ur', 'en').
  /// When non-null and the message has no translation yet, a translate button is shown.
  final String? targetLanguageCode;

  /// Callback invoked when the user taps the "Translate" action button.
  final VoidCallback? onTranslate;

  @override
  State<MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<MessageBubble> {
  bool _showTranslation = true;

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isMe = widget.isMe;
    final isTranslating = widget.isTranslating;
    final targetLanguageCode = widget.targetLanguageCode;
    final onTranslate = widget.onTranslate;
    final theme = Theme.of(context);

    // Color definitions adhering to Material 3 scheme
    final bubbleColor = isMe
        ? theme.colorScheme.primary
        : theme.colorScheme.surfaceContainerHighest;

    final textColor = isMe
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;

    final metaColor = isMe
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.75)
        : theme.colorScheme.onSurfaceVariant;

    final badgeBgColor = isMe
        ? theme.colorScheme.onPrimary.withValues(alpha: 0.2)
        : theme.colorScheme.primaryContainer;

    final badgeTextColor = isMe
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onPrimaryContainer;

    // Corner radiuses giving an organic speech-bubble shape
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: isMe ? const Radius.circular(16) : const Radius.circular(4),
      bottomRight: isMe ? const Radius.circular(4) : const Radius.circular(16),
    );

    return Align(
      // Outgoing messages align to trailing side; incoming to leading side
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
          minWidth: 90,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: borderRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 3,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Top Row: Sender Name (if received) & Language Code Badge ──
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isMe && message.senderName.isNotEmpty) ...[
                    Flexible(
                      child: Text(
                        message.senderName,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  // Language Badge — show readable name when available
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: badgeBgColor,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _languageBadgeLabel(message.originalLanguage),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: badgeTextColor,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 4),

              // ── Message Content: audio or text ────────────────────────────
              if (message.isAudio)
                _VoiceBubbleContent(
                  message: message,
                  isMe: isMe,
                  textColor: textColor,
                  metaColor: metaColor,
                )
              else ...[
                // Text bubble with isolated natural script direction
                Directionality(
                  textDirection: message.originalTextDirection,
                  child: Text(
                    message.originalContent,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: textColor,
                      height: 1.35,
                    ),
                  ),
                ),
              ],

              // ── Optional Translation Container ─────────────────────────────
              if (message.hasTranslation) ...[
                const SizedBox(height: 6),
                if (_showTranslation)
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.translate,
                              size: 11,
                              color: metaColor,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _languageBadgeLabel(message.targetLanguage ?? ''),
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: metaColor,
                              ),
                            ),
                            const SizedBox(width: 8),
                            GestureDetector(
                              key: Key('toggle_translation_${message.id}'),
                              onTap: () =>
                                  setState(() => _showTranslation = false),
                              child: Text(
                                'Hide',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 9,
                                  color: metaColor,
                                  decoration: TextDecoration.underline,
                                  decorationColor: metaColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Directionality(
                          textDirection:
                              message.targetTextDirection ?? TextDirection.ltr,
                          child: Text(
                            message.translatedContent!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: textColor.withValues(alpha: 0.9),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  GestureDetector(
                    key: Key('toggle_translation_${message.id}'),
                    onTap: () => setState(() => _showTranslation = true),
                    child: Text(
                      'Show translation',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: metaColor,
                        decoration: TextDecoration.underline,
                        decorationColor: metaColor,
                      ),
                    ),
                  ),
              ],

              // ── Translation Loading Indicator ─────────────────────────────
              if (isTranslating) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      key: const Key('translation_spinner'),
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: metaColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Translating…',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: metaColor,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              ],

              // ── Translate Action Button ───────────────────────────────────
              // Shown only when: not translating, no translation yet (or target
              // language changed), source language differs from target language,
              // and a callback is wired.
              if (!isTranslating &&
                  (!message.hasTranslation ||
                      message.targetLanguage != targetLanguageCode) &&
                  onTranslate != null &&
                  targetLanguageCode != null &&
                  message.originalLanguage != targetLanguageCode) ...[
                const SizedBox(height: 2),
                GestureDetector(
                  key: const Key('translate_button'),
                  onTap: onTranslate,
                  child: Text(
                    'Translate to ${_languageBadgeLabel(targetLanguageCode)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: metaColor,
                      decoration: TextDecoration.underline,
                      decorationColor: metaColor,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 3),

              // ── Bottom Meta Row: Timestamp & Delivery Status ───────────────
              Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    _formatTime(message.timestamp),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: metaColor,
                    ),
                  ),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    _buildStatusIcon(message.status, metaColor),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Returns the uppercase language code badge label (e.g. 'EN', 'UR', 'AR').
  String _languageBadgeLabel(String code) {
    if (code.isEmpty) return '';
    return code.toUpperCase();
  }

  /// Formats a [DateTime] into a standard 12-hour 'h:mm a' string without external dependencies.
  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }

  /// Builds the delivery status icon for outgoing messages.
  Widget _buildStatusIcon(MessageStatus status, Color color) {
    switch (status) {
      case MessageStatus.sending:
        return Icon(
          Icons.access_time,
          size: 12,
          color: color,
        );
      case MessageStatus.sent:
        return Icon(
          Icons.check,
          size: 13,
          color: color,
        );
      case MessageStatus.delivered:
        return Icon(
          Icons.done_all,
          size: 14,
          color: color,
        );
      case MessageStatus.seen:
        return const Icon(
          Icons.done_all,
          size: 14,
          color: Colors.lightBlueAccent,
        );
    }
  }
}

/// Voice message bubble content — play/pause button, duration, progress bar,
/// and optional transcript display with translation support.
class _VoiceBubbleContent extends StatelessWidget {
  const _VoiceBubbleContent({
    required this.message,
    required this.isMe,
    required this.textColor,
    required this.metaColor,
  });

  final MessageModel message;
  final bool isMe;
  final Color textColor;
  final Color metaColor;

  @override
  Widget build(BuildContext context) {
    VoicePlaybackService? playback;
    try {
      playback = context.watch<VoicePlaybackService>();
    } on ProviderNotFoundException {
      playback = null;
    }
    final msgId = message.id;
    final audioUrl = message.audioUrl ?? '';

    final isPlaying = playback?.isMessagePlaying(msgId) ?? false;
    final isLoading = playback?.isMessageLoading(msgId) ?? false;
    final progress = playback?.progressFor(
          msgId,
          fallbackDurationMs: message.audioDurationMs,
        ) ??
        0.0;

    // Determine display duration
    final durationMs = playback != null &&
            playback.activeMessageId == msgId &&
            playback.duration.inMilliseconds > 0
        ? playback.duration.inMilliseconds
        : (message.audioDurationMs ?? 0);
    final posMs = playback != null && playback.activeMessageId == msgId
        ? playback.position.inMilliseconds
        : 0;

    return Column(
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Play / Pause / Loading button
            SizedBox(
              width: 36,
              height: 36,
              child: isLoading
                  ? Padding(
                      padding: const EdgeInsets.all(6),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: textColor.withValues(alpha: 0.8),
                      ),
                    )
                  : IconButton(
                      key: Key('voice_play_button_$msgId'),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                        size: 32,
                        color: textColor,
                      ),
                      onPressed: (audioUrl.isEmpty || playback == null)
                          ? null
                          : () => playback!.togglePlay(
                                messageId: msgId,
                                source: audioUrl,
                                fallbackDurationMs: message.audioDurationMs,
                              ),
                    ),
            ),
            const SizedBox(width: 6),
            // Waveform progress + duration
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    key: Key('voice_progress_$msgId'),
                    value: progress,
                    backgroundColor: textColor.withValues(alpha: 0.2),
                    color: textColor.withValues(alpha: 0.8),
                    minHeight: 3,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_fmtDuration(posMs)} / ${_fmtDuration(durationMs)}',
                    style: TextStyle(
                      fontSize: 10,
                      color: metaColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // ── Transcript section ─────────────────────────────────────────────
        if (message.hasTranscript) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.mic, size: 11, color: metaColor),
                    const SizedBox(width: 3),
                    Text(
                      'Transcript',
                      style: TextStyle(
                        fontSize: 9,
                        color: metaColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Directionality(
                  textDirection: message.originalTextDirection,
                  child: Text(
                    message.transcript!,
                    style: TextStyle(
                      fontSize: 12,
                      color: textColor.withValues(alpha: 0.9),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _fmtDuration(int ms) {
    if (ms <= 0) return '0:00';
    final totalSec = ms ~/ 1000;
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }
}
