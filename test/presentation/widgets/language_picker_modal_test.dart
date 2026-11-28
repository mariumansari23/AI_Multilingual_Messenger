import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ai_multilingual_messenger/core/localization/supported_languages.dart';
import 'package:ai_multilingual_messenger/presentation/widgets/language_picker_modal.dart';

void main() {
  final english = SupportedLanguages.defaultLanguage;
  final arabic = SupportedLanguages.findByCode('ar')!;

  Widget buildTestHarness({
    required String title,
    required AppLanguage currentLanguage,
    required void Function(AppLanguage) onLanguageSelected,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              LanguagePickerModal.show(
                context: context,
                title: title,
                currentLanguage: currentLanguage,
                onLanguageSelected: onLanguageSelected,
              );
            },
            child: const Text('Open Picker'),
          ),
        ),
      ),
    );
  }

  group('LanguagePickerModal display and structure', () {
    testWidgets('renders title, search field, close button, and languages',
        (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: arabic,
          onLanguageSelected: (_) {},
        ),
      );

      // Open the picker
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Title & Close button
      expect(find.text('Select Language'), findsOneWidget);
      expect(find.byKey(const Key('language_picker_close_button')), findsOneWidget);

      // Search field with placeholder
      expect(find.byKey(const Key('language_picker_search_field')), findsOneWidget);
      expect(find.text('Search languages...'), findsOneWidget);

      // Language list is present
      expect(find.byKey(const Key('language_picker_list')), findsOneWidget);

      // Top languages in the list are rendered (e.g. Afrikaans, Arabic)
      expect(find.byKey(const Key('language_tile_af')), findsOneWidget);
      expect(find.byKey(const Key('language_tile_ar')), findsOneWidget);
      expect(find.text('AF'), findsOneWidget);
      expect(find.text('AR'), findsOneWidget);
    });

    testWidgets('shows trailing checkmark only for the currently selected language',
        (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Choose Language',
          currentLanguage: arabic,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Arabic is selected and visible in the initial viewport
      final arTile = find.byKey(const Key('language_tile_ar'));
      final checkmarkInArTile = find.descendant(
        of: arTile,
        matching: find.byIcon(Icons.check_circle),
      );
      expect(checkmarkInArTile, findsOneWidget);

      // Afrikaans is visible in the initial viewport but not selected
      final afTile = find.byKey(const Key('language_tile_af'));
      final checkmarkInAfTile = find.descendant(
        of: afTile,
        matching: find.byIcon(Icons.check_circle),
      );
      expect(checkmarkInAfTile, findsNothing);
    });

    testWidgets('close button dismisses the bottom sheet without callback',
        (tester) async {
      var wasCalled = false;
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (_) => wasCalled = true,
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('language_picker_close_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('language_picker_close_button')));
      await tester.pumpAndSettle();

      // Sheet should be closed
      expect(find.text('Select Language'), findsNothing);
      expect(wasCalled, isFalse);
    });
  });

  group('Language search functionality', () {
    testWidgets('filters language list by query', (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Enter search query 'Urdu'
      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'Urdu',
      );
      await tester.pumpAndSettle();

      // Only Urdu should be displayed
      final urTile = find.byKey(const Key('language_tile_ur'));
      expect(urTile, findsOneWidget);
      expect(
        find.descendant(of: urTile, matching: find.text('Urdu')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: urTile, matching: find.text('اردو')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: urTile, matching: find.text('UR')),
        findsOneWidget,
      );

      // Other languages should not be visible in search results
      expect(find.byKey(const Key('language_tile_af')), findsNothing);
      expect(find.byKey(const Key('language_tile_ar')), findsNothing);
    });

    testWidgets('shows empty state message when no results match',
        (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'xyznotalanguage',
      );
      await tester.pumpAndSettle();

      expect(find.text('No languages found for "xyznotalanguage"'), findsOneWidget);
      expect(find.byIcon(Icons.search_off), findsOneWidget);
    });

    testWidgets('clear button clears query and restores list', (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'Urdu',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('language_tile_af')), findsNothing);

      // Tap clear button in search field
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();

      // Full list restored (top items visible)
      expect(find.byKey(const Key('language_tile_af')), findsOneWidget);
      expect(find.byKey(const Key('language_tile_ar')), findsOneWidget);
    });
  });

  group('Language selection callback', () {
    testWidgets('invokes onLanguageSelected and closes bottom sheet',
        (tester) async {
      AppLanguage? selected;
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (lang) => selected = lang,
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Search for Arabic to make it easy to click without scrolling
      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'Arabic',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('language_tile_ar')));
      await tester.pumpAndSettle();

      // Check callback received Arabic
      expect(selected, isNotNull);
      expect(selected!.code, equals('ar'));
      expect(selected!.englishName, equals('Arabic'));

      // Sheet should now be closed
      expect(find.text('Select Language'), findsNothing);
    });
  });

  group('Text directionality (LTR and RTL)', () {
    testWidgets('applies RTL direction to Arabic native name subtitle',
        (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: arabic,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Filter to Arabic
      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'Arabic',
      );
      await tester.pumpAndSettle();

      final arTile = find.byKey(const Key('language_tile_ar'));
      expect(arTile, findsOneWidget);

      final directionalityFinder = find.descendant(
        of: arTile,
        matching: find.byType(Directionality),
      );
      expect(directionalityFinder, findsOneWidget);

      final directionality = tester.widget<Directionality>(directionalityFinder);
      expect(directionality.textDirection, equals(TextDirection.rtl));
    });

    testWidgets('applies LTR direction to English native name subtitle',
        (tester) async {
      await tester.pumpWidget(
        buildTestHarness(
          title: 'Select Language',
          currentLanguage: english,
          onLanguageSelected: (_) {},
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('language_picker_search_field')),
        'English',
      );
      await tester.pumpAndSettle();

      final enTile = find.byKey(const Key('language_tile_en'));
      expect(enTile, findsOneWidget);

      final directionalityFinder = find.descendant(
        of: enTile,
        matching: find.byType(Directionality),
      );
      expect(directionalityFinder, findsOneWidget);

      final directionality = tester.widget<Directionality>(directionalityFinder);
      expect(directionality.textDirection, equals(TextDirection.ltr));
    });
  });
}
