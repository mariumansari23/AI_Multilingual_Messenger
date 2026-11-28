import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Text direction representation for international scripts.
enum AppTextDirection {
  ltr,
  rtl,
}

/// Represents a supported language in the AI Multilingual Messenger.
///
/// Holds the ISO 639-1 language code, English display name, native script name,
/// text directionality, and the corresponding Google ML Kit [TranslateLanguage] enum.
class AppLanguage {
  /// The standard ISO 639-1 / BCP-47 language code (e.g. 'en', 'ur', 'ar', 'fr').
  final String code;

  /// Human-readable English name of the language (e.g. 'Urdu', 'Arabic').
  final String englishName;

  /// Native representation of the language name in its own script (e.g. 'اردو', 'العربية').
  final String nativeName;

  /// Script direction: [AppTextDirection.rtl] for Arabic, Urdu, Persian, Hebrew;
  /// [AppTextDirection.ltr] for Latin, Cyrillic, Indic, and East Asian scripts.
  final AppTextDirection direction;

  /// Direct mapping to Google ML Kit's on-device translation enum.
  final TranslateLanguage mlKitLanguage;

  const AppLanguage({
    required this.code,
    required this.englishName,
    required this.nativeName,
    required this.direction,
    required this.mlKitLanguage,
  });

  /// Returns true if this language is written Right-To-Left.
  bool get isRTL => direction == AppTextDirection.rtl;

  @override
  String toString() => '$englishName ($nativeName) [$code]';
}

/// Central registry of all languages supported by Google ML Kit On-Device Translation.
///
/// Note on Translation Quality:
/// - ML Kit supports 59 languages on-device.
/// - Translations between English and any supported language occur directly.
/// - Translations between two non-English languages (e.g. French ⇄ German or Arabic ⇄ Urdu)
///   use English as an intermediate pivot model.
/// - Translation quality is semantic and varies by language pair and training corpus.
class SupportedLanguages {
  SupportedLanguages._();

  /// Default fallback language for the application (references the English entry in [all]).
  static AppLanguage get defaultLanguage =>
      all.firstWhere((lang) => lang.code == 'en');

  /// Complete list of all 59 languages supported by Google ML Kit On-Device Translation.
  static const List<AppLanguage> all = [
    AppLanguage(
      code: 'af',
      englishName: 'Afrikaans',
      nativeName: 'Afrikaans',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.afrikaans,
    ),
    AppLanguage(
      code: 'sq',
      englishName: 'Albanian',
      nativeName: 'Shqip',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.albanian,
    ),
    AppLanguage(
      code: 'ar',
      englishName: 'Arabic',
      nativeName: 'العربية',
      direction: AppTextDirection.rtl,
      mlKitLanguage: TranslateLanguage.arabic,
    ),
    AppLanguage(
      code: 'be',
      englishName: 'Belarusian',
      nativeName: 'Беларуская',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.belarusian,
    ),
    AppLanguage(
      code: 'bn',
      englishName: 'Bengali',
      nativeName: 'বাংলা',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.bengali,
    ),
    AppLanguage(
      code: 'bg',
      englishName: 'Bulgarian',
      nativeName: 'Български',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.bulgarian,
    ),
    AppLanguage(
      code: 'ca',
      englishName: 'Catalan',
      nativeName: 'Català',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.catalan,
    ),
    AppLanguage(
      code: 'zh',
      englishName: 'Chinese',
      nativeName: '中文',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.chinese,
    ),
    AppLanguage(
      code: 'hr',
      englishName: 'Croatian',
      nativeName: 'Hrvatski',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.croatian,
    ),
    AppLanguage(
      code: 'cs',
      englishName: 'Czech',
      nativeName: 'Čeština',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.czech,
    ),
    AppLanguage(
      code: 'da',
      englishName: 'Danish',
      nativeName: 'Dansk',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.danish,
    ),
    AppLanguage(
      code: 'nl',
      englishName: 'Dutch',
      nativeName: 'Nederlands',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.dutch,
    ),
    AppLanguage(
      code: 'en',
      englishName: 'English',
      nativeName: 'English',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.english,
    ),
    AppLanguage(
      code: 'eo',
      englishName: 'Esperanto',
      nativeName: 'Esperanto',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.esperanto,
    ),
    AppLanguage(
      code: 'et',
      englishName: 'Estonian',
      nativeName: 'Eesti',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.estonian,
    ),
    AppLanguage(
      code: 'fi',
      englishName: 'Finnish',
      nativeName: 'Suomi',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.finnish,
    ),
    AppLanguage(
      code: 'fr',
      englishName: 'French',
      nativeName: 'Français',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.french,
    ),
    AppLanguage(
      code: 'gl',
      englishName: 'Galician',
      nativeName: 'Galego',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.galician,
    ),
    AppLanguage(
      code: 'ka',
      englishName: 'Georgian',
      nativeName: 'ქართული',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.georgian,
    ),
    AppLanguage(
      code: 'de',
      englishName: 'German',
      nativeName: 'Deutsch',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.german,
    ),
    AppLanguage(
      code: 'el',
      englishName: 'Greek',
      nativeName: 'Ελληνικά',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.greek,
    ),
    AppLanguage(
      code: 'gu',
      englishName: 'Gujarati',
      nativeName: 'ગુજરાતી',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.gujarati,
    ),
    AppLanguage(
      code: 'ht',
      englishName: 'Haitian',
      nativeName: 'Kreyòl Ayisyen',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.haitian,
    ),
    AppLanguage(
      code: 'he',
      englishName: 'Hebrew',
      nativeName: 'עברית',
      direction: AppTextDirection.rtl,
      mlKitLanguage: TranslateLanguage.hebrew,
    ),
    AppLanguage(
      code: 'hi',
      englishName: 'Hindi',
      nativeName: 'हिन्दी',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.hindi,
    ),
    AppLanguage(
      code: 'hu',
      englishName: 'Hungarian',
      nativeName: 'Magyar',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.hungarian,
    ),
    AppLanguage(
      code: 'is',
      englishName: 'Icelandic',
      nativeName: 'Íslenska',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.icelandic,
    ),
    AppLanguage(
      code: 'id',
      englishName: 'Indonesian',
      nativeName: 'Bahasa Indonesia',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.indonesian,
    ),
    AppLanguage(
      code: 'ga',
      englishName: 'Irish',
      nativeName: 'Gaeilge',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.irish,
    ),
    AppLanguage(
      code: 'it',
      englishName: 'Italian',
      nativeName: 'Italiano',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.italian,
    ),
    AppLanguage(
      code: 'ja',
      englishName: 'Japanese',
      nativeName: '日本語',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.japanese,
    ),
    AppLanguage(
      code: 'kn',
      englishName: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.kannada,
    ),
    AppLanguage(
      code: 'ko',
      englishName: 'Korean',
      nativeName: '한국어',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.korean,
    ),
    AppLanguage(
      code: 'lv',
      englishName: 'Latvian',
      nativeName: 'Latviešu',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.latvian,
    ),
    AppLanguage(
      code: 'lt',
      englishName: 'Lithuanian',
      nativeName: 'Lietuvių',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.lithuanian,
    ),
    AppLanguage(
      code: 'mk',
      englishName: 'Macedonian',
      nativeName: 'Македонски',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.macedonian,
    ),
    AppLanguage(
      code: 'ms',
      englishName: 'Malay',
      nativeName: 'Bahasa Melayu',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.malay,
    ),
    AppLanguage(
      code: 'mt',
      englishName: 'Maltese',
      nativeName: 'Malti',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.maltese,
    ),
    AppLanguage(
      code: 'mr',
      englishName: 'Marathi',
      nativeName: 'मराठी',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.marathi,
    ),
    AppLanguage(
      code: 'no',
      englishName: 'Norwegian',
      nativeName: 'Norsk',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.norwegian,
    ),
    AppLanguage(
      code: 'fa',
      englishName: 'Persian',
      nativeName: 'فارسی',
      direction: AppTextDirection.rtl,
      mlKitLanguage: TranslateLanguage.persian,
    ),
    AppLanguage(
      code: 'pl',
      englishName: 'Polish',
      nativeName: 'Polski',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.polish,
    ),
    AppLanguage(
      code: 'pt',
      englishName: 'Portuguese',
      nativeName: 'Português',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.portuguese,
    ),
    AppLanguage(
      code: 'ro',
      englishName: 'Romanian',
      nativeName: 'Română',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.romanian,
    ),
    AppLanguage(
      code: 'ru',
      englishName: 'Russian',
      nativeName: 'Русский',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.russian,
    ),
    AppLanguage(
      code: 'sk',
      englishName: 'Slovak',
      nativeName: 'Slovenčina',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.slovak,
    ),
    AppLanguage(
      code: 'sl',
      englishName: 'Slovenian',
      nativeName: 'Slovenščina',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.slovenian,
    ),
    AppLanguage(
      code: 'es',
      englishName: 'Spanish',
      nativeName: 'Español',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.spanish,
    ),
    AppLanguage(
      code: 'sw',
      englishName: 'Swahili',
      nativeName: 'Kiswahili',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.swahili,
    ),
    AppLanguage(
      code: 'sv',
      englishName: 'Swedish',
      nativeName: 'Svenska',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.swedish,
    ),
    AppLanguage(
      code: 'tl',
      englishName: 'Tagalog',
      nativeName: 'Tagalog',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.tagalog,
    ),
    AppLanguage(
      code: 'ta',
      englishName: 'Tamil',
      nativeName: 'தமிழ்',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.tamil,
    ),
    AppLanguage(
      code: 'te',
      englishName: 'Telugu',
      nativeName: 'తెలుగు',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.telugu,
    ),
    AppLanguage(
      code: 'th',
      englishName: 'Thai',
      nativeName: 'ไทย',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.thai,
    ),
    AppLanguage(
      code: 'tr',
      englishName: 'Turkish',
      nativeName: 'Türkçe',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.turkish,
    ),
    AppLanguage(
      code: 'uk',
      englishName: 'Ukrainian',
      nativeName: 'Українська',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.ukrainian,
    ),
    AppLanguage(
      code: 'ur',
      englishName: 'Urdu',
      nativeName: 'اردو',
      direction: AppTextDirection.rtl,
      mlKitLanguage: TranslateLanguage.urdu,
    ),
    AppLanguage(
      code: 'vi',
      englishName: 'Vietnamese',
      nativeName: 'Tiếng Việt',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.vietnamese,
    ),
    AppLanguage(
      code: 'cy',
      englishName: 'Welsh',
      nativeName: 'Cymraeg',
      direction: AppTextDirection.ltr,
      mlKitLanguage: TranslateLanguage.welsh,
    ),
  ];

  /// Finds an [AppLanguage] by its ISO 639-1 / BCP-47 code (e.g. 'en', 'ur', 'ar').
  /// Case-insensitive. Returns null if not found.
  static AppLanguage? findByCode(String code) {
    final cleanCode = code.trim().toLowerCase();
    for (final lang in all) {
      if (lang.code == cleanCode) {
        return lang;
      }
    }
    return null;
  }

  /// Determines whether the given language code represents a Right-To-Left script.
  static bool isRTL(String code) {
    final lang = findByCode(code);
    return lang?.isRTL ?? false;
  }

  /// Filters supported languages by a search query matching English or native names.
  static List<AppLanguage> search(String query) {
    final cleanQuery = query.trim().toLowerCase();
    if (cleanQuery.isEmpty) return all;
    return all.where((lang) {
      return lang.englishName.toLowerCase().contains(cleanQuery) ||
          lang.nativeName.toLowerCase().contains(cleanQuery) ||
          lang.code.toLowerCase().contains(cleanQuery);
    }).toList();
  }
}
