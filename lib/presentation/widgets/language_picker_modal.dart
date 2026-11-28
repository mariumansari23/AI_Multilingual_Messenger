import 'package:material_ui/material_ui.dart';

import '../../core/localization/language_service.dart';
import '../../core/localization/supported_languages.dart';
import '../../core/localization/text_direction_helper.dart';

/// A reusable bottom-sheet language picker for the AI Multilingual Messenger.
///
/// Opens a modal bottom sheet showing all 59 ML Kit supported languages with
/// a live search field. The caller receives the chosen [AppLanguage] via the
/// [onLanguageSelected] callback — the picker itself does not write to any
/// provider, keeping it fully reusable for preferred, source, and target
/// language selections.
///
/// **Usage:**
/// ```dart
/// LanguagePickerModal.show(
///   context: context,
///   title: 'Select Source Language',
///   currentLanguage: provider.sourceLanguage,
///   onLanguageSelected: (lang) => provider.setSourceLanguage(lang),
/// );
/// ```
class LanguagePickerModal {
  // Prevent instantiation — all functionality is through the static method.
  LanguagePickerModal._();

  /// Opens the language picker as a modal bottom sheet.
  ///
  /// - [title]           : Shown in the sheet header.
  /// - [currentLanguage] : The currently active language (shown with a checkmark).
  /// - [onLanguageSelected] : Called with the tapped [AppLanguage]; the caller
  ///   wires this to the appropriate [LanguageProvider] setter.
  static Future<void> show({
    required BuildContext context,
    required String title,
    required AppLanguage currentLanguage,
    required void Function(AppLanguage) onLanguageSelected,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      // 75 % of the screen height — enough for ~10 rows with comfortable scroll.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _LanguagePickerSheet(
        title: title,
        currentLanguage: currentLanguage,
        onLanguageSelected: onLanguageSelected,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Private implementation — not exported
// ─────────────────────────────────────────────────────────────────────────────

/// Internal stateful sheet that owns search query state.
class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({
    required this.title,
    required this.currentLanguage,
    required this.onLanguageSelected,
  });

  final String title;
  final AppLanguage currentLanguage;
  final void Function(AppLanguage) onLanguageSelected;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  static const _languageService = LanguageService();

  final TextEditingController _searchController = TextEditingController();
  List<AppLanguage> _filtered = SupportedLanguages.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    setState(() {
      _filtered = _languageService.searchLanguages(query);
    });
  }

  void _onLanguageTapped(AppLanguage language) {
    widget.onLanguageSelected(language);
    // Close the sheet after selection.
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Drag handle ────────────────────────────────────────────────────
        const _DragHandle(),

        // ── Header: title + close button ───────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              IconButton(
                key: const Key('language_picker_close_button'),
                icon: const Icon(Icons.close),
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),

        // ── Search field ────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            key: const Key('language_picker_search_field'),
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search languages...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        _onSearchChanged('');
                      },
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),

        const Divider(height: 1),

        // ── Language list ───────────────────────────────────────────────────
        Flexible(
          child: _filtered.isEmpty
              ? _NoResultsMessage(query: _searchController.text)
              : ListView.builder(
                  key: const Key('language_picker_list'),
                  itemCount: _filtered.length,
                  itemBuilder: (_, index) {
                    final language = _filtered[index];
                    return _LanguageTile(
                      language: language,
                      isSelected:
                          language.code == widget.currentLanguage.code,
                      onTap: () => _onLanguageTapped(language),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// A single language row inside the picker list.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.language,
    required this.isSelected,
    required this.onTap,
  });

  final AppLanguage language;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final nativeDirection =
        TextDirectionHelper.getDirection(language.code);

    return ListTile(
      key: Key('language_tile_${language.code}'),
      onTap: onTap,
      // ── Leading: ISO code badge ────────────────────────────────────────
      leading: _CodeBadge(code: language.code.toUpperCase()),
      // ── Title: English name (always LTR) ──────────────────────────────
      title: Text(
        language.englishName,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
          color: isSelected ? theme.colorScheme.primary : null,
        ),
      ),
      // ── Subtitle: native name in its own script direction ──────────────
      subtitle: Directionality(
        textDirection: nativeDirection,
        child: Text(
          language.nativeName,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      // ── Trailing: checkmark for selected language ──────────────────────
      trailing: isSelected
          ? Icon(
              Icons.check_circle,
              color: theme.colorScheme.primary,
              semanticLabel: 'Selected',
            )
          : null,
    );
  }
}

/// Small grey badge displaying the ISO 639-1 language code (e.g. 'EN', 'AR').
class _CodeBadge extends StatelessWidget {
  const _CodeBadge({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        // Show at most 3 characters to handle codes like 'ZH', 'PT' etc.
        code.length > 3 ? code.substring(0, 3) : code,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/// Shown when the search query returns no matching languages.
class _NoResultsMessage extends StatelessWidget {
  const _NoResultsMessage({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off,
            size: 48,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            'No languages found for "$query"',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.outline,
                ),
          ),
        ],
      ),
    );
  }
}

/// Thin rounded drag handle shown at the top of the sheet.
class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Container(
        width: 40,
        height: 4,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.outlineVariant,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
