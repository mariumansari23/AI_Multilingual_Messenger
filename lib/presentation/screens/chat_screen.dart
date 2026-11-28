import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/chat_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/language_picker_modal.dart';
import '../widgets/message_bubble.dart';
import '../../services/voice_recording_service.dart';
import '../../services/speech_transcription_service.dart';

/// The main chat conversation screen for the AI Multilingual Messenger.
///
/// Features:
/// - Peer participant header with translation pair shortcut.
/// - Scrollable message stream displaying [MessageBubble] widgets with
///   isolated per-message script directionality (RTL/LTR).
/// - Empty conversation state when no messages exist.
/// - Voice recording via mic button with live duration display.
/// - Language settings panel: typing language, incoming target, auto-translate.
/// - Dynamic input bar adapting to the active source language in [LanguageProvider].
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  ChatProvider? _chatProvider;
  bool _isSending = false;
  String? _lastShownError;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<ChatProvider>();
    if (_chatProvider != provider) {
      _chatProvider?.removeListener(_onChatProviderChanged);
      _chatProvider = provider;
      _chatProvider?.addListener(_onChatProviderChanged);
      _scheduleErrorCheckIfNeeded();
    }
  }

  @override
  void dispose() {
    _chatProvider?.removeListener(_onChatProviderChanged);
    _chatProvider?.closeActiveConversation();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onChatProviderChanged() {
    if (!mounted) return;
    _scheduleErrorCheckIfNeeded();
  }

  void _scheduleErrorCheckIfNeeded() {
    final error = _chatProvider?.errorMessage;
    if (error == null) {
      _lastShownError = null;
      return;
    }
    if (error == _lastShownError || _isSending) return;
    _lastShownError = error;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showErrorSnackBar(error);
    });
  }

  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('chat_error_snackbar'),
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(
    ChatProvider chatProvider,
    String sourceLangCode,
  ) async {
    if (_isSending) return;
    final rawText = _textController.text;
    final text = rawText.trim();
    if (text.isEmpty) return;

    setState(() => _isSending = true);
    _scrollToBottom();

    final success = await chatProvider.sendMessage(
      text,
      languageCode: sourceLangCode,
    );

    if (!mounted) return;
    setState(() => _isSending = false);

    if (success) {
      if (_textController.text == rawText) {
        _textController.clear();
      }
      _scrollToBottom();
    } else {
      if (_textController.text.isEmpty) {
        _textController.text = rawText;
        _textController.selection =
            TextSelection.collapsed(offset: rawText.length);
      }
      final errorText =
          chatProvider.errorMessage ?? 'Failed to send message.';
      _lastShownError = errorText;
      _showErrorSnackBar(errorText);
    }
  }

  // ── Voice recording ───────────────────────────────────────────────────────

  Future<void> _startVoiceRecording(
    VoiceRecordingService recorder,
    SpeechTranscriptionService? transcription,
    String sourceLangCode,
  ) async {
    final started = await recorder.startRecording();
    if (!started) {
      if (!mounted) return;
      final error = recorder.errorMessage ?? 'Could not start voice recording.';
      _showErrorSnackBar(error);
      return;
    }
    // Try live transcription (best-effort; recording continues even if unavailable)
    await transcription?.startLiveTranscription(languageCode: sourceLangCode);
  }

  Future<void> _stopAndSendVoice(
    ChatProvider chatProvider,
    VoiceRecordingService recorder,
    SpeechTranscriptionService? transcription,
    String sourceLangCode,
  ) async {
    final transcript = await transcription?.stopLiveTranscription();
    final result = await recorder.stopRecording();
    if (!mounted) return;
    if (result == null) {
      final error = recorder.errorMessage ?? 'Recording failed — no audio captured.';
      _showErrorSnackBar(error);
      return;
    }
    // Prefer bytes already captured by VoiceRecordingService; fallback to reading file
    List<int> audioBytes = result.bytes ?? const [];
    if (audioBytes.isEmpty) {
      try {
        final file = File(result.filePath);
        if (await file.exists()) {
          audioBytes = await file.readAsBytes();
        }
      } catch (_) {}
    }
    if (audioBytes.isEmpty) {
      _showErrorSnackBar('Recording produced no audio data.');
      return;
    }
    final success = await chatProvider.sendVoiceMessage(
      audioBytes: audioBytes,
      durationMs: result.durationMs,
      languageCode: sourceLangCode,
      transcript: transcript,
      localFilePath: result.filePath,
    );
    if (!mounted) return;
    if (!success) {
      final error = chatProvider.errorMessage ?? 'Failed to send voice message.';
      _showErrorSnackBar(error);
    } else {
      _scrollToBottom();
    }
  }

  Future<void> _cancelVoiceRecording(
    VoiceRecordingService recorder,
    SpeechTranscriptionService? transcription,
  ) async {
    await transcription?.cancelLiveTranscription();
    await recorder.cancelRecording();
  }

  // ── Language pickers ──────────────────────────────────────────────────────

  void _openSourceLanguagePicker(LanguageProvider langProvider) {
    LanguagePickerModal.show(
      context: context,
      title: 'My Typing Language',
      currentLanguage: langProvider.sourceLanguage,
      onLanguageSelected: (newLang) {
        langProvider.setSourceLanguage(newLang);
        _persistLanguagePreferences(langProvider);
      },
    );
  }

  void _openTargetLanguagePicker(LanguageProvider langProvider) {
    LanguagePickerModal.show(
      context: context,
      title: 'Translate Incoming Messages To',
      currentLanguage: langProvider.targetLanguage,
      onLanguageSelected: (newLang) {
        langProvider.setTargetLanguage(newLang);
        _persistLanguagePreferences(langProvider);
      },
    );
  }

  void _persistLanguagePreferences(LanguageProvider langProvider) {
    final chat = context.read<ChatProvider>();
    chat.saveConversationPreferences(
      typingLanguage: langProvider.sourceLanguage.code,
      incomingTargetLanguage: langProvider.targetLanguage.code,
      autoTranslateIncoming: langProvider.autoTranslateIncoming,
    );
  }

  void _showLanguagePairSheet(
    LanguageProvider langProvider,
    ChatProvider chatProvider,
  ) {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return _LanguageSettingsSheet(
          langProvider: langProvider,
          chatProvider: chatProvider,
          onSourceTap: () {
            Navigator.of(sheetCtx).pop();
            _openSourceLanguagePicker(langProvider);
          },
          onTargetTap: () {
            Navigator.of(sheetCtx).pop();
            _openTargetLanguagePicker(langProvider);
          },
          onSwap: () {
            langProvider.swapTranslationLanguages();
            _persistLanguagePreferences(langProvider);
            Navigator.of(sheetCtx).pop();
          },
          onAutoTranslateToggle: (val) {
            langProvider.setAutoTranslateIncoming(val);
            chatProvider.setIncomingTranslationConfig(
              autoTranslateIncoming: val,
              targetLanguageCode: langProvider.targetLanguage.code,
            );
            _persistLanguagePreferences(langProvider);
          },
        );
      },
    );
  }

  T? _maybeWatch<T>(BuildContext context) {
    try {
      return context.watch<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  T? _maybeRead<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final langProvider = context.watch<LanguageProvider>();
    final recorder = _maybeWatch<VoiceRecordingService>(context);
    final transcription = _maybeRead<SpeechTranscriptionService>(context);
    final theme = Theme.of(context);

    final sourceLang = langProvider.sourceLanguage;
    final targetLang = langProvider.targetLanguage;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        backgroundColor: theme.colorScheme.inversePrimary,
        leading: IconButton(
          key: const Key('chat_back_button'),
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: theme.colorScheme.onPrimary,
              child: Text(
                chatProvider.peerUserName.isNotEmpty
                    ? chatProvider.peerUserName[0].toUpperCase()
                    : 'P',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chatProvider.peerUserName,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Online • ${sourceLang.englishName} ⇄ ',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      GestureDetector(
                        key: const Key('chat_target_language_button'),
                        onTap: () => _openTargetLanguagePicker(langProvider),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${targetLang.englishName} ',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                              Text(
                                targetLang.code.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: theme.colorScheme.onPrimaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          // Translate entire conversation button
          IconButton(
            key: const Key('chat_translate_all_button'),
            icon: const Icon(Icons.g_translate),
            tooltip: 'Translate all to ${targetLang.englishName}',
            onPressed: () async {
              final count = await chatProvider.translateConversation(
                targetLanguageCode: targetLang.code,
              );
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    count > 0
                        ? 'Translated $count message${count == 1 ? '' : 's'} to ${targetLang.englishName}'
                        : 'All messages already in or translated to ${targetLang.englishName}',
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
          // Quick language pair picker button
          IconButton(
            key: const Key('chat_language_pair_button'),
            icon: const Icon(Icons.translate),
            tooltip: 'Language & Translation Settings',
            onPressed: () => _showLanguagePairSheet(langProvider, chatProvider),
          ),
          // Demo-only menu to clear or reload sample messages
          if (chatProvider.isDemoMode)
            PopupMenuButton<String>(
              key: const Key('chat_menu_button'),
              onSelected: (value) {
                if (value == 'load_samples') {
                  chatProvider.loadSampleMessages();
                  _scrollToBottom();
                } else if (value == 'clear_chat') {
                  chatProvider.clearMessages();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'load_samples',
                  child: Text('Load Sample Messages'),
                ),
                const PopupMenuItem(
                  value: 'clear_chat',
                  child: Text('Clear Conversation'),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Auto-translate status banner ──────────────────────────────────
          if (langProvider.autoTranslateIncoming)
            _AutoTranslateBanner(
              targetName: targetLang.englishName,
              onTap: () => _showLanguagePairSheet(langProvider, chatProvider),
            ),

          // ── Conversation Stream / Empty State ─────────────────────────────
          Expanded(
            child: chatProvider.isLoadingMessages && chatProvider.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : chatProvider.isEmpty
                    ? _buildEmptyState(theme, chatProvider)
                    : ListView.builder(
                        key: const Key('chat_message_list'),
                        controller: _scrollController,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount: chatProvider.messages.length,
                        itemBuilder: (context, index) {
                          final message = chatProvider.messages[index];
                          return MessageBubble(
                            key: Key('message_bubble_${message.id}'),
                            message: message,
                            isMe: message.isMe(chatProvider.currentUserId),
                            isTranslating:
                                chatProvider.isMessageTranslating(message.id),
                            targetLanguageCode: targetLang.code,
                            onTranslate: () async {
                              final success = await chatProvider.translateMessage(
                                message.id,
                                targetLanguageCode: targetLang.code,
                              );
                              if (!context.mounted) return;
                              if (!success) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Failed to translate message to ${targetLang.englishName}',
                                    ),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              }
                            },
                          );
                        },
                      ),
          ),

          // ── Voice Recording Overlay (shown while recording) ───────────────
          if (recorder != null && recorder.isRecording)
            _VoiceRecordingBar(
              elapsedMs: recorder.elapsedMs,
              onCancel: () => _cancelVoiceRecording(recorder, transcription),
              onSend: () => _stopAndSendVoice(
                chatProvider,
                recorder,
                transcription,
                sourceLang.code,
              ),
            )
          else
            // ── Bottom Message Input Bar ──────────────────────────────────────
            _buildInputBar(
              theme,
              chatProvider,
              recorder,
              transcription,
              sourceLang.code,
              sourceLang.englishName,
            ),
        ],
      ),
    );
  }

  /// Empty conversation state placeholder.
  Widget _buildEmptyState(ThemeData theme, ChatProvider chatProvider) {
    return Center(
      key: const Key('chat_empty_state'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 56,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No messages yet',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Send a text or voice message in any supported language. '
              'Each message automatically adapts to its script direction (LTR or RTL).',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (chatProvider.isDemoMode) ...[
              const SizedBox(height: 18),
              FilledButton.tonal(
                key: const Key('btn_load_sample_messages'),
                onPressed: () {
                  chatProvider.loadSampleMessages();
                  _scrollToBottom();
                },
                child: const Text('Load Sample Messages'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Input bar with language badge, text field, mic button, and send button.
  Widget _buildInputBar(
    ThemeData theme,
    ChatProvider chatProvider,
    VoiceRecordingService? recorder,
    SpeechTranscriptionService? transcription,
    String sourceLangCode,
    String sourceLangName,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Active typing language badge (tappable to open language settings)
            GestureDetector(
              key: const Key('chat_source_lang_badge'),
              onTap: () => _openSourceLanguagePicker(
                context.read<LanguageProvider>(),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  sourceLangCode.toUpperCase(),
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Message text input field
            Expanded(
              child: TextField(
                key: const Key('chat_input_field'),
                controller: _textController,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(chatProvider, sourceLangCode),
                decoration: InputDecoration(
                  hintText: 'Type in $sourceLangName...',
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),

            // Mic button for voice recording
            IconButton(
              key: const Key('chat_mic_button'),
              icon: const Icon(Icons.mic),
              tooltip: 'Send voice message',
              color: theme.colorScheme.primary,
              onPressed: (chatProvider.isUploadingVoice || recorder == null)
                  ? null
                  : () => _startVoiceRecording(
                        recorder,
                        transcription,
                        sourceLangCode,
                      ),
            ),

            // Send button
            IconButton.filled(
              key: const Key('chat_send_button'),
              icon: const Icon(Icons.send),
              tooltip: 'Send message',
              onPressed: _isSending
                  ? null
                  : () => _sendMessage(chatProvider, sourceLangCode),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Language settings bottom sheet ────────────────────────────────────────────

class _LanguageSettingsSheet extends StatefulWidget {
  const _LanguageSettingsSheet({
    required this.langProvider,
    required this.chatProvider,
    required this.onSourceTap,
    required this.onTargetTap,
    required this.onSwap,
    required this.onAutoTranslateToggle,
  });

  final LanguageProvider langProvider;
  final ChatProvider chatProvider;
  final VoidCallback onSourceTap;
  final VoidCallback onTargetTap;
  final VoidCallback onSwap;
  final void Function(bool) onAutoTranslateToggle;

  @override
  State<_LanguageSettingsSheet> createState() => _LanguageSettingsSheetState();
}

class _LanguageSettingsSheetState extends State<_LanguageSettingsSheet> {
  late bool _autoTranslate;

  @override
  void initState() {
    super.initState();
    _autoTranslate = widget.langProvider.autoTranslateIncoming;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = widget.langProvider.sourceLanguage;
    final target = widget.langProvider.targetLanguage;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              'Language & Translation Settings',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            ListTile(
              key: const Key('source_language_option'),
              leading: const Icon(Icons.edit_note),
              title: const Text('My Typing Language'),
              subtitle: Text('${source.englishName} (${source.code.toUpperCase()})'),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.onSourceTap,
            ),
            ListTile(
              key: const Key('target_language_option'),
              leading: const Icon(Icons.translate),
              title: const Text('Translate Incoming To'),
              subtitle: Text('${target.englishName} (${target.code.toUpperCase()})'),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.onTargetTap,
            ),
            ListTile(
              key: const Key('swap_languages_button'),
              leading: const Icon(Icons.swap_horiz),
              title: const Text('Swap Typing & Incoming'),
              onTap: widget.onSwap,
            ),
            SwitchListTile(
              key: const Key('auto_translate_toggle'),
              secondary: const Icon(Icons.auto_awesome),
              title: const Text('Auto-translate incoming messages'),
              subtitle: Text(
                _autoTranslate
                    ? 'New messages translated to ${target.englishName} automatically'
                    : 'Manual translation only',
              ),
              value: _autoTranslate,
              onChanged: (val) {
                setState(() => _autoTranslate = val);
                widget.onAutoTranslateToggle(val);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Auto-translate status banner ──────────────────────────────────────────────

class _AutoTranslateBanner extends StatelessWidget {
  const _AutoTranslateBanner({
    required this.targetName,
    required this.onTap,
  });

  final String targetName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        key: const Key('auto_translate_banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        color: theme.colorScheme.secondaryContainer,
        child: Row(
          children: [
            Icon(
              Icons.auto_awesome,
              size: 14,
              color: theme.colorScheme.onSecondaryContainer,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Auto-translating incoming messages to $targetName',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.settings,
              size: 14,
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Voice recording overlay bar ───────────────────────────────────────────────

class _VoiceRecordingBar extends StatelessWidget {
  const _VoiceRecordingBar({
    required this.elapsedMs,
    required this.onCancel,
    required this.onSend,
  });

  final int elapsedMs;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seconds = (elapsedMs / 1000).floor();
    final ms = ((elapsedMs % 1000) / 10).floor();
    final display =
        '${seconds.toString().padLeft(2, '0')}:${ms.toString().padLeft(2, '0')}';

    return Container(
      key: const Key('voice_recording_bar'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 4,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Icon(Icons.mic, color: theme.colorScheme.error, size: 20),
            const SizedBox(width: 8),
            Text(
              'Recording  $display',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            TextButton(
              key: const Key('voice_cancel_button'),
              onPressed: onCancel,
              child: Text(
                'Cancel',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
            const SizedBox(width: 4),
            FilledButton.icon(
              key: const Key('voice_send_button'),
              icon: const Icon(Icons.send, size: 16),
              label: const Text('Send'),
              onPressed: onSend,
            ),
          ],
        ),
      ),
    );
  }
}
