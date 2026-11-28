import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/localization/supported_languages.dart';
import '../../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/language_provider.dart';
import '../widgets/language_picker_modal.dart';

/// Profile setup screen shown immediately after account creation.
///
/// Collects the user's display name and preferred language, then writes
/// both the public profile and private account documents to Firestore via
/// [AuthProvider.createUserProfile].
///
/// After success, the user is already authenticated (Firebase Auth was
/// created in the previous step), so we manually navigate to whichever
/// screen [MyApp]'s Consumer resolves for authenticated users. Because the
/// Navigator stack is replaced wholesale when auth state changes, we
/// simply call [Navigator.of(context).popUntil] back to root.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  AppLanguage _selectedLanguage = SupportedLanguages.defaultLanguage;

  /// Local in-progress guard to prevent double-submit before [AuthProvider]
  /// notifies listeners of [AuthState.loading].
  bool _isSubmitting = false;

  @override
  void dispose() {
    _displayNameController.dispose();
    super.dispose();
  }

  void _openLanguagePicker() {
    LanguagePickerModal.show(
      context: context,
      title: 'Select Preferred Language',
      currentLanguage: _selectedLanguage,
      onLanguageSelected: (lang) {
        setState(() => _selectedLanguage = lang);
        // Also keep LanguageProvider in sync.
        context.read<LanguageProvider>().setPreferredLanguage(lang);
      },
    );
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final authProvider = context.read<AuthProvider>();
    if (authProvider.isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    var navigated = false;
    try {
      authProvider.clearError();

      final success = await authProvider.createUserProfile(
        displayName: _displayNameController.text.trim(),
        preferredLanguage: _selectedLanguage.code,
      );

      if (!mounted) return;

      if (!success) {
        final message = authProvider.errorMessage ?? 'Profile setup failed.';
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: Theme.of(context).colorScheme.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
      } else {
        navigated = true;
        // Pop back to root; MyApp's Consumer will now show MainPlaceholderScreen.
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } finally {
      if (mounted && (!navigated || (ModalRoute.of(context)?.isCurrent ?? false))) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final isLoading = _isSubmitting || authProvider.isLoading;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Set Up Profile'),
        backgroundColor: AppTheme.darkTeal,
        foregroundColor: Colors.white,
        // No back button — user must complete setup.
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Header ────────────────────────────────────────────────
                const Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: AppTheme.emeraldGreen,
                    child: Icon(Icons.person, size: 44, color: Colors.white),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Tell us about yourself',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose a display name and your preferred language.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),

                const SizedBox(height: 36),

                // ── Display Name field ────────────────────────────────────
                TextFormField(
                  key: const Key('profile_display_name_field'),
                  controller: _displayNameController,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Display Name',
                    hintText: 'e.g. Alex Johnson',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Please enter a display name.';
                    }
                    if (trimmed.length < 2) {
                      return 'Display name must be at least 2 characters.';
                    }
                    if (trimmed.length > 50) {
                      return 'Display name must be 50 characters or fewer.';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 20),

                // ── Language picker tile ───────────────────────────────────
                InkWell(
                  key: const Key('profile_language_picker'),
                  onTap: isLoading ? null : _openLanguagePicker,
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: AppTheme.dividerColor),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.language,
                            color: AppTheme.textSecondary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Preferred Language',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_selectedLanguage.englishName} '
                                '(${_selectedLanguage.nativeName})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right,
                            color: AppTheme.textSecondary),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 36),

                // ── Continue button ───────────────────────────────────────
                ElevatedButton(
                  key: const Key('profile_continue_button'),
                  onPressed: isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.emeraldGreen,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
