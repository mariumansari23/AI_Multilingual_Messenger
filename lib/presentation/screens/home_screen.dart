import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/localization/language_service.dart';
import '../../core/localization/supported_languages.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/conversation_model.dart';
import '../../data/models/user_model.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/language_picker_modal.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

/// WhatsApp-style authenticated home screen for the AI Multilingual Messenger.
///
/// Features:
/// - Real-time list of active 1-to-1 conversations with contact avatars,
///   multilingual snippets, timestamps, and language badges.
/// - Clear, informative empty-state UI when no conversations exist.
/// - Floating Action Button (FAB) to start a new chat with registered Firebase users.
/// - Search bar for filtering active chats by contact name.
/// - Quick access to language preferences and account sign-out.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';
  String? _lastSyncedUid;
  String? _lastSyncedProfileLanguage;
  bool _isLanguageUpdating = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _syncAuthWithProviders();
      }
    });
  }

  void _syncAuthWithProviders() {
    final auth = context.read<AuthProvider>();
    final user = auth.firebaseUser;
    final profile = auth.userProfile;

    if (user == null) {
      _lastSyncedUid = null;
      _lastSyncedProfileLanguage = null;
      return;
    }

    if (_lastSyncedUid != user.uid) {
      _lastSyncedUid = user.uid;
      _lastSyncedProfileLanguage = null;
    }

    final displayName =
        profile?.displayName ?? user.email?.split('@').first ?? 'User';
    context.read<ChatProvider>().initializeForUser(
          userId: user.uid,
          userName: displayName,
          preferredLanguage: profile?.preferredLanguage ?? 'en',
          avatarUrl: profile?.avatarUrl,
        );

    final profileLang = profile?.preferredLanguage;
    if (profileLang != null && profileLang != _lastSyncedProfileLanguage) {
      _lastSyncedProfileLanguage = profileLang;
      context
          .read<LanguageProvider>()
          .setPreferredLanguageFromCode(profileLang);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Handles the language-picker selection from the quick-access button in the
  /// AppBar.
  ///
  /// Applies the selection optimistically, then awaits the backend profile
  /// update. If the update fails, the previous language is restored and an
  /// error snackbar is shown. A concurrent-update guard prevents overlapping
  /// inflight requests.
  Future<void> _onPreferredLanguageSelected(
    AppLanguage newLang,
    LanguageProvider langProvider,
    AuthProvider auth,
  ) async {
    if (_isLanguageUpdating) return;
    if (auth.userProfile == null) {
      langProvider.setPreferredLanguage(newLang);
      return;
    }
    final previousLang = langProvider.preferredLanguage;
    setState(() => _isLanguageUpdating = true);
    langProvider.setPreferredLanguage(newLang);
    try {
      final success = await auth.updateProfile(preferredLanguage: newLang.code);
      if (!mounted) return;
      if (!success) {
        langProvider.setPreferredLanguage(previousLang);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            key: const Key('lang_update_error_snackbar'),
            content: Text(auth.errorMessage ?? 'Failed to update language.'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ));
      }
    } catch (_) {
      if (!mounted) return;
      langProvider.setPreferredLanguage(previousLang);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          key: const Key('lang_update_error_snackbar'),
          content: const Text('Failed to update language.'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ));
    } finally {
      if (mounted) setState(() => _isLanguageUpdating = false);
    }
  }

  /// Opens [conversation] in [ChatScreen] and initialises the [LanguageProvider]
  /// typing & incoming-reading languages from the current user's preferred
  /// language (or saved per-conversation [ChatTranslationPreferences] once loaded).
  void _openChat(BuildContext context, ConversationModel conversation) {
    final chatProvider = context.read<ChatProvider>();
    chatProvider.openConversation(conversation);

    final langProvider = context.read<LanguageProvider>();
    langProvider.applyConversationPreferences(
      typingLanguageCode: chatProvider.currentUserPreferredLanguage,
      incomingTargetLanguageCode: chatProvider.currentUserPreferredLanguage,
      autoTranslateIncoming: chatProvider.autoTranslateIncoming,
    );

    chatProvider.loadConversationPreferences(conversation.id).then((prefs) {
      if (prefs != null &&
          chatProvider.activeConversation?.id == conversation.id) {
        langProvider.applyConversationPreferences(
          typingLanguageCode: prefs.myTypingLanguage,
          incomingTargetLanguageCode: prefs.incomingTargetLanguage,
          autoTranslateIncoming: prefs.autoTranslateIncoming,
        );
      }
    });

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ChatScreen(),
      ),
    );
  }

  void _showNewChatModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _NewChatModal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final chatProvider = context.watch<ChatProvider>();
    final langProvider = context.watch<LanguageProvider>();

    final userDisplayName = authProvider.userProfile?.displayName ??
        authProvider.firebaseUser?.email?.split('@').first ??
        'User';

    // Filter conversations if searching
    final allConversations = chatProvider.conversations;
    final filteredConversations = _searchQuery.isEmpty
        ? allConversations
        : allConversations.where((conv) {
            final peerName = conv.getPeerDisplayName(chatProvider.currentUserId).toLowerCase();
            return peerName.contains(_searchQuery);
          }).toList();

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.darkTeal,
        foregroundColor: Colors.white,
        elevation: 1,
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                cursorColor: Colors.white,
                decoration: const InputDecoration(
                  hintText: 'Search chats...',
                  hintStyle: TextStyle(color: Colors.white70),
                  border: InputBorder.none,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'AI Multilingual Messenger',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    'Logged in as $userDisplayName',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
        actions: [
          // Search toggle button
          IconButton(
            key: const Key('home_search_button'),
            icon: Icon(_isSearching ? Icons.close : Icons.search),
            tooltip: _isSearching ? 'Close Search' : 'Search Chats',
            onPressed: () {
              setState(() {
                _isSearching = !_isSearching;
                if (!_isSearching) {
                  _searchController.clear();
                  _searchQuery = '';
                }
              });
            },
          ),

          // Quick language switcher button
          IconButton(
            key: const Key('home_language_button'),
            icon: const Icon(Icons.language),
            tooltip: 'Language (${langProvider.preferredLanguage.code.toUpperCase()})',
            onPressed: _isLanguageUpdating
                ? null
                : () {
                    final auth = context.read<AuthProvider>();
                    LanguagePickerModal.show(
                      context: context,
                      title: 'Select Preferred Language',
                      currentLanguage: langProvider.preferredLanguage,
                      onLanguageSelected: (newLang) =>
                          _onPreferredLanguageSelected(newLang, langProvider, auth),
                    );
                  },
          ),

          // Overflow menu for settings and sign out
          PopupMenuButton<String>(
            key: const Key('home_menu_button'),
            icon: const Icon(Icons.more_vert),
            onSelected: (value) async {
              if (value == 'profile') {
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ProfileScreen()),
                );
              } else if (value == 'sign_out') {
                final authProvider = context.read<AuthProvider>();
                final chatProvider = context.read<ChatProvider>();
                Navigator.of(context).popUntil((route) => route.isFirst);
                await authProvider.signOut();
                if (authProvider.state == AuthState.unauthenticated) {
                  chatProvider.clearSession();
                }
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                enabled: false,
                child: Text(
                  'Signed in as $userDisplayName',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              PopupMenuItem<String>(
                enabled: false,
                child: Text(
                  'UI Language: ${langProvider.preferredLanguage.englishName}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: 'profile',
                child: Row(
                  children: [
                    Icon(Icons.person_outline_rounded, color: AppTheme.darkTeal, size: 20),
                    SizedBox(width: 8),
                    Text('Edit Profile'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'sign_out',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.redAccent, size: 20),
                    SizedBox(width: 8),
                    Text('Sign Out', style: TextStyle(color: Colors.redAccent)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: chatProvider.isLoadingConversations && chatProvider.conversations.isEmpty
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.emeraldGreen),
            )
          : filteredConversations.isEmpty
              ? _buildEmptyState(context, isSearchActive: _searchQuery.isNotEmpty)
              : ListView.separated(
              key: const Key('conversations_list'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: filteredConversations.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                indent: 80,
                endIndent: 16,
                color: AppTheme.dividerColor,
              ),
              itemBuilder: (context, index) {
                final conv = filteredConversations[index];
                return _buildConversationTile(context, conv, chatProvider.currentUserId);
              },
            ),
      floatingActionButton: FloatingActionButton(
        key: const Key('fab_new_chat'),
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        tooltip: 'New Chat',
        onPressed: () => _showNewChatModal(context),
        child: const Icon(Icons.chat),
      ),
    );
  }

  /// Empty conversation state placeholder.
  Widget _buildEmptyState(BuildContext context, {required bool isSearchActive}) {
    if (isSearchActive) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off_rounded, size: 64, color: AppTheme.textSecondary),
              const SizedBox(height: 16),
              const Text(
                'No conversations found',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'No chats match "$_searchQuery".',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      key: const Key('home_empty_state'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: AppTheme.emeraldGreen.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 48,
                color: AppTheme.emeraldGreen,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No conversations yet',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Start a new conversation to chat across languages with automatic, on-device AI translation.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              key: const Key('btn_start_new_chat'),
              onPressed: () => _showNewChatModal(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldGreen,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              icon: const Icon(Icons.add_comment_rounded),
              label: const Text(
                'Start a Chat',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds a single conversation tile row.
  Widget _buildConversationTile(
    BuildContext context,
    ConversationModel conversation,
    String currentUserId,
  ) {
    final peerName = conversation.getPeerDisplayName(currentUserId);
    final peerLang = conversation.getPeerPreferredLanguage(currentUserId).toUpperCase();
    final lastSnippet = conversation.lastMessageContent;
    final timestamp = _formatTimestamp(conversation.lastMessageTimestamp);
    final unread = conversation.getUnreadCount(currentUserId);
    final peerAvatarUrl = conversation.getPeerAvatarUrl(currentUserId);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        radius: 26,
        backgroundColor: AppTheme.emeraldGreen,
        foregroundColor: Colors.white,
        child: peerAvatarUrl != null && peerAvatarUrl.isNotEmpty
            ? ClipOval(
                child: CachedNetworkImage(
                  imageUrl: peerAvatarUrl,
                  width: 52,
                  height: 52,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => Text(
                    peerName.isNotEmpty ? peerName[0].toUpperCase() : 'U',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
              )
            : Text(
                peerName.isNotEmpty ? peerName[0].toUpperCase() : 'U',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              peerName,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: AppTheme.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.emeraldGreen.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              peerLang,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppTheme.emeraldGreen,
              ),
            ),
          ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4.0),
        child: Text(
          lastSnippet.isNotEmpty ? lastSnippet : 'No messages yet',
          style: TextStyle(
            color: unread > 0 ? AppTheme.textPrimary : AppTheme.textSecondary,
            fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            timestamp,
            style: TextStyle(
              fontSize: 11,
              color: unread > 0 ? AppTheme.emeraldGreen : AppTheme.textSecondary,
              fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          if (unread > 0) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: AppTheme.emeraldGreen,
                shape: BoxShape.circle,
              ),
              child: Text(
                '$unread',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
      onTap: () => _openChat(context, conversation),
    );
  }

  String _formatTimestamp(DateTime timestamp) {
    final now = DateTime.now();
    final diff = now.difference(timestamp);

    if (diff.inDays == 0) {
      final hour = timestamp.hour % 12 == 0 ? 12 : timestamp.hour % 12;
      final minute = timestamp.minute.toString().padLeft(2, '0');
      final period = timestamp.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else {
      return '${timestamp.day}/${timestamp.month}/${timestamp.year}';
    }
  }
}

/// Bottom sheet for selecting or searching contacts to start a new chat.
class _NewChatModal extends StatefulWidget {
  const _NewChatModal();

  @override
  State<_NewChatModal> createState() => _NewChatModalState();
}

class _NewChatModalState extends State<_NewChatModal> {
  final TextEditingController _contactSearchController = TextEditingController();
  List<UserModel> _allUsers = [];
  bool _isLoading = true;
  bool _isStartingChat = false;
  String _filter = '';

  @override
  void initState() {
    super.initState();
    _fetchUsers();
    _contactSearchController.addListener(() {
      setState(() {
        _filter = _contactSearchController.text.trim().toLowerCase();
      });
    });
  }

  Future<void> _fetchUsers() async {
    final auth = context.read<AuthProvider>();
    try {
      final users = await auth.getRegisteredUsers();
      if (mounted) {
        setState(() {
          _allUsers = users;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _contactSearchController.dispose();
    super.dispose();
  }

  Future<void> _startChatWith(
    String peerId,
    String peerName,
    String peerLang, {
    String? avatarUrl,
  }) async {
    if (_isStartingChat) return;
    setState(() => _isStartingChat = true);

    final chatProvider = context.read<ChatProvider>();
    try {
      await chatProvider.startConversationWithUser(
        peerId: peerId,
        peerName: peerName,
        peerLanguage: peerLang,
        avatarUrl: avatarUrl,
      );
    } on StateError {
      // Account switched while starting conversation; discard silently.
      if (mounted) {
        setState(() => _isStartingChat = false);
      }
      return;
    } catch (_) {
      if (mounted) {
        setState(() => _isStartingChat = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              key: const Key('new_chat_error_snackbar'),
              content: Text(
                chatProvider.errorMessage ??
                    'Could not start conversation. Please try again.',
              ),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isStartingChat = false);
    final langProvider = context.read<LanguageProvider>();
    langProvider.applyConversationPreferences(
      typingLanguageCode: chatProvider.currentUserPreferredLanguage,
      incomingTargetLanguageCode: chatProvider.currentUserPreferredLanguage,
      autoTranslateIncoming: chatProvider.autoTranslateIncoming,
    );
    final convId = chatProvider.activeConversation?.id;
    if (convId != null) {
      chatProvider.loadConversationPreferences(convId).then((prefs) {
        if (prefs != null && chatProvider.activeConversation?.id == convId) {
          langProvider.applyConversationPreferences(
            typingLanguageCode: prefs.myTypingLanguage,
            incomingTargetLanguageCode: prefs.incomingTargetLanguage,
            autoTranslateIncoming: prefs.autoTranslateIncoming,
          );
        }
      });
    }
    Navigator.of(context).pop(); // Dismiss bottom sheet
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const ChatScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDemoMode = context.select<ChatProvider, bool>((p) => p.isDemoMode);
    final filtered = _filter.isEmpty
        ? _allUsers
        : _allUsers.where((u) {
            return u.displayNameLowercase.contains(_filter) ||
                u.displayName.toLowerCase().contains(_filter);
          }).toList();

    return Material(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Select Contact',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Search field
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 4.0),
            child: TextField(
              controller: _contactSearchController,
              decoration: InputDecoration(
                hintText: 'Search contacts by name...',
                prefixIcon: const Icon(Icons.search, color: AppTheme.textSecondary),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                filled: true,
                fillColor: AppTheme.scaffoldBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // List of users
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.emeraldGreen))
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      // Section 1: Real Firebase registered contacts (if any)
                      if (filtered.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                          child: Text(
                            'Registered Users (${filtered.length})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        ...filtered.map((user) {
                          final lang = const LanguageService()
                              .validateOrFallback(user.preferredLanguage);
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.emeraldGreen,
                              foregroundColor: Colors.white,
                              child: Text(
                                user.displayName.isNotEmpty
                                    ? user.displayName[0].toUpperCase()
                                    : 'U',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            title: Text(
                              user.displayName,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text('${lang.englishName} (${lang.nativeName})'),
                            trailing: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppTheme.emeraldGreen.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                lang.code.toUpperCase(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.emeraldGreen,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            onTap: () => _startChatWith(
                              user.uid,
                              user.displayName,
                              user.preferredLanguage,
                              avatarUrl: user.avatarUrl,
                            ),
                          );
                        }),
                        const Divider(height: 24),
                      ],

                      if (isDemoMode) ...[
                        // Section 2: AI Multilingual Assistant / Demo Contact (Fatima Zahra)
                        // Available only in local demo mode.
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                          child: Text(
                            filtered.isEmpty
                                ? 'Suggested Multilingual Contact'
                                : 'Multilingual Test Contact',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: AppTheme.darkTeal,
                            foregroundColor: Colors.white,
                            child: Text('F', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                          title: const Row(
                            children: [
                              Text(
                                'Fatima Zahra',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              SizedBox(width: 6),
                              Icon(Icons.verified, size: 16, color: AppTheme.emeraldGreen),
                            ],
                          ),
                          subtitle: const Text('Urdu, Arabic, English • Instant Translation'),
                          trailing: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.emeraldGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              minimumSize: const Size(60, 32),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            onPressed: () => _startChatWith(
                              ChatProvider.defaultPeerUserId,
                              ChatProvider.defaultPeerUserName,
                              'ur',
                            ),
                            child: const Text('Chat', style: TextStyle(fontSize: 12)),
                          ),
                          onTap: () => _startChatWith(
                            ChatProvider.defaultPeerUserId,
                            ChatProvider.defaultPeerUserName,
                            'ur',
                          ),
                        ),
                      ] else if (filtered.isEmpty && _filter.isEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              'No other registered users found yet.',
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          ),
                        ),
                      ],

                      if (filtered.isEmpty && _filter.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              'No registered contacts match this search.',
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
      ),
    );
  }
}
