import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/localization/language_service.dart';
import '../../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/language_picker_modal.dart';

/// WhatsApp-style editable profile screen.
///
/// Allows the authenticated user to:
/// - View and update their avatar (take photo, pick from gallery, remove).
/// - Edit their display name.
/// - Change their preferred translation language.
/// - View their UID and registration date (read-only).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late TextEditingController _nameController;
  bool _isSaving = false;
  String? _errorMessage;
  String? _loadedProfileUid;
  bool _hasUserEditedName = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<AuthProvider>().userProfile;
    _loadedProfileUid = profile?.uid;
    _nameController = TextEditingController(text: profile?.displayName ?? '');
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final profile = context.watch<AuthProvider>().userProfile;
    if (profile == null) {
      if (_loadedProfileUid != null) {
        _loadedProfileUid = null;
        _hasUserEditedName = false;
        _nameController.clear();
      }
      return;
    }

    if (profile.uid != _loadedProfileUid) {
      // Late profile load or account switch: populate only if user hasn't
      // started editing (or if the user account itself changed).
      final accountSwitched = _loadedProfileUid != null;
      _loadedProfileUid = profile.uid;
      if (accountSwitched || !_hasUserEditedName) {
        _hasUserEditedName = false;
        _nameController.text = profile.displayName;
      }
    } else if (!_hasUserEditedName &&
        _nameController.text != profile.displayName) {
      _nameController.text = profile.displayName;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // ── Avatar actions ───────────────────────────────────────────────────────

  Future<void> _pickAvatar(ImageSource source) async {
    Navigator.of(context).pop(); // Close bottom sheet
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (!mounted || picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      await _uploadAvatar(bytes);
    } catch (e) {
      _showSnack('Could not access image: ${e.toString()}');
    }
  }

  Future<void> _uploadAvatar(Uint8List bytes) async {
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    final auth = context.read<AuthProvider>();
    final url = await auth.uploadAvatar(bytes);
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (url != null) {
      _showSnack('Avatar updated successfully!');
    } else {
      _showSnack(auth.errorMessage ?? 'Failed to upload avatar.');
    }
  }

  Future<void> _removeAvatar() async {
    Navigator.of(context).pop();
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    final auth = context.read<AuthProvider>();
    final success = await auth.updateProfile(clearAvatar: true);
    if (!mounted) return;
    setState(() => _isSaving = false);
    _showSnack(success ? 'Avatar removed.' : (auth.errorMessage ?? 'Failed to remove avatar.'));
  }

  void _showAvatarOptions() {
    final hasAvatar = (context.read<AuthProvider>().userProfile?.avatarUrl ?? '').isNotEmpty;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded, color: AppTheme.darkTeal),
              title: const Text('Take Photo'),
              onTap: () => _pickAvatar(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: AppTheme.darkTeal),
              title: const Text('Choose from Gallery'),
              onTap: () => _pickAvatar(ImageSource.gallery),
            ),
            if (hasAvatar)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                title: const Text('Remove Photo', style: TextStyle(color: Colors.redAccent)),
                onTap: _removeAvatar,
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ── Save profile changes ─────────────────────────────────────────────────

  Future<void> _saveProfile() async {
    if (_isSaving) return;
    final newName = _nameController.text.trim();
    if (newName.isEmpty) {
      setState(() => _errorMessage = 'Display name cannot be empty.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final auth = context.read<AuthProvider>();
    final success = await auth.updateProfile(displayName: newName);
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      _hasUserEditedName = false;
      _showSnack('Profile updated!');
    } else {
      setState(() => _errorMessage = auth.errorMessage ?? 'Failed to update profile.');
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final langProvider = context.watch<LanguageProvider>();
    final profile = auth.userProfile;
    final avatarUrl = profile?.avatarUrl ?? '';
    final displayName = profile?.displayName ?? 'User';
    final preferredLang = const LanguageService().validateOrFallback(
      profile?.preferredLanguage ?? 'en',
    );

    return Scaffold(
      backgroundColor: AppTheme.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.darkTeal,
        foregroundColor: Colors.white,
        title: const Text(
          'Profile',
          style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.all(16.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
            )
          else
            TextButton(
              onPressed: _saveProfile,
              child: const Text(
                'Save',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Avatar section ──────────────────────────────────────────────
            Container(
              color: AppTheme.darkTeal.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    GestureDetector(
                      onTap: _isSaving ? null : _showAvatarOptions,
                      child: CircleAvatar(
                        radius: 56,
                        backgroundColor: AppTheme.emeraldGreen,
                        foregroundColor: Colors.white,
                        child: avatarUrl.isNotEmpty
                            ? ClipOval(
                                child: CachedNetworkImage(
                                  imageUrl: avatarUrl,
                                  width: 112,
                                  height: 112,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => const CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                  errorWidget: (_, _, _) => Text(
                                    displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U',
                                    style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                            : Text(
                                displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U',
                                style: const TextStyle(fontSize: 44, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                    // Camera edit button overlay
                    GestureDetector(
                      onTap: _isSaving ? null : _showAvatarOptions,
                      child: Container(
                        decoration: const BoxDecoration(
                          color: AppTheme.emeraldGreen,
                          shape: BoxShape.circle,
                        ),
                        padding: const EdgeInsets.all(8),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // ── Editable fields ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Display name field
                  _SectionLabel('Display Name'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _nameController,
                    enabled: !_isSaving,
                    maxLength: 40,
                    decoration: InputDecoration(
                      hintText: 'Your display name',
                      prefixIcon: const Icon(Icons.person_outline_rounded, color: AppTheme.darkTeal),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.dividerColor),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppTheme.dividerColor),
                      ),
                      errorText: _errorMessage,
                    ),
                    onChanged: (_) {
                      _hasUserEditedName = true;
                      if (_errorMessage != null) {
                        setState(() => _errorMessage = null);
                      }
                    },
                  ),

                  const SizedBox(height: 20),

                  // Preferred language selector
                  _SectionLabel('Preferred Language'),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: _isSaving
                        ? null
                        : () {
                            LanguagePickerModal.show(
                              context: context,
                              title: 'Select Preferred Language',
                              currentLanguage: preferredLang,
                              onLanguageSelected: (newLang) async {
                                final auth = context.read<AuthProvider>();
                                if (_isSaving || auth.isLoading) return;
                                if (newLang.code == preferredLang.code) return;

                                final previousLang =
                                    langProvider.preferredLanguage;
                                setState(() => _isSaving = true);
                                langProvider.setPreferredLanguage(newLang);

                                final success = await auth.updateProfile(
                                  preferredLanguage: newLang.code,
                                );

                                if (!success) {
                                  langProvider
                                      .setPreferredLanguage(previousLang);
                                }
                                if (!mounted) return;
                                setState(() => _isSaving = false);
                                if (!success) {
                                  _showSnack(
                                    auth.errorMessage ??
                                        'Failed to update preferred language.',
                                  );
                                }
                              },
                            );
                          },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.dividerColor),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.language_rounded, color: AppTheme.darkTeal),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  preferredLang.englishName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  preferredLang.nativeName,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.emeraldGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              preferredLang.code.toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.emeraldGreen,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: AppTheme.textSecondary),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),
                  const Divider(color: AppTheme.dividerColor),
                  const SizedBox(height: 20),

                  // Read-only info section
                  _SectionLabel('Account Info'),
                  const SizedBox(height: 12),
                  _InfoRow(
                    icon: Icons.badge_outlined,
                    label: 'User ID',
                    value: profile?.uid ?? '—',
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(
                    icon: Icons.calendar_today_outlined,
                    label: 'Member Since',
                    value: profile != null
                        ? _formatDate(profile.createdAt)
                        : '—',
                  ),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

// ── Helper widgets ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.bold,
        color: AppTheme.textSecondary,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppTheme.textSecondary),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
