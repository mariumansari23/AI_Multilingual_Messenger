# 03. Recommended Technology Stack

This document details the recommended technology stack for **AI Multilingual Messenger**, with realistic technical boundaries, platform dependencies, and transparent cost models appropriate for a university semester project.

---

## 1. High-Level Technology Matrix

| Layer | Recommended Technology | Primary Responsibility | Alternatives Considered | Realistic Technical Rationale |
| :--- | :--- | :--- | :--- | :--- |
| **Mobile Framework** | **Flutter (Dart SDK 3.x)** | Cross-platform client for Android. | React Native, Native Kotlin | First-class declarative support for dynamic RTL/LTR directionality, strong animation performance, and rich audio plugin ecosystem. |
| **State Management** | **Provider** or **Flutter Riverpod** | Reactive state, language registry, conversation streams. | BLoC, GetX | Clean separation of business logic and repositories without the excessive boilerplate of BLoC. |
| **Backend Database** | **Google Cloud Firestore** | Real-time NoSQL message syncing and user profile storage. | Firebase Realtime DB, Supabase | High scalability, native offline persistence, sub-second snapshot listeners. Operates on **Spark plan (100% Free)**. |
| **Authentication** | **Firebase Authentication** | User authentication and session tokens. | Custom Auth Server | Free up to 50,000 monthly active users on the **Spark plan (100% Free)**. |
| **Media Storage** | **Firebase Cloud Storage** *(or Supabase Storage / Local Mock)* | Storing voice message audio files (.m4a) and user avatars. | AWS S3, Cloudinary | **Important:** Google requires the **Blaze plan** (credit card required) for Cloud Storage. See Section 3 for billing details and zero-card alternatives. |
| **Multi-Language Translation Engine** | **Google ML Kit Translate (`google_mlkit_translation`)** | On-device translation across **50+ languages**. | Google Cloud Translation API, DeepL | **100% Free**, works offline after model download, zero API billing risk. Quality varies across language pairs; uses English pivot for non-English pairs. |
| **Language-Aware Speech Recognition** | **Android Native Speech Engine (`speech_to_text`)** | Captures **live microphone dictation** during audio recording. | Google Cloud STT, OpenAI Whisper API | Built into Android platform, free. **Does not transcribe pre-recorded files**. Concurrent recording + STT must be tested on physical hardware. |
| **Audio Recording** | **`record` package** | Audio capture encoded to lightweight `.m4a` (AAC format). | `flutter_sound` | Actively maintained, low-latency, and clean permission handling. |
| **Audio Playback** | **`audioplayers`** or **`just_audio`** | In-chat audio streaming, playback speed control, and scrubber. | `soundpool` | High reliability, stream caching, and smooth duration tracking. |
| **Multilingual Typography** | **Google Fonts (`google_fonts`)** | Renders international scripts (Arabic, Urdu, Latin, Devanagari, etc.). | Hardcoded local `.ttf` | Dynamically streams and caches optimized fonts (e.g., `Noto Sans Arabic`, `Noto Nastaliq Urdu`, `Inter`). |

---

## 2. In-Depth: Translation & Speech Capabilities & Limitations

### 2.1 Google ML Kit On-Device Translation
- **Language Scope:** Supports 50+ languages.
- **Pivot Architecture:**
  - Direct translation exists for English ⇄ Any supported language.
  - When translating between two non-English languages (e.g., French ⇄ German or Arabic ⇄ Urdu), ML Kit uses English as an intermediate bridge:
    $$\text{Source Language} \xrightarrow{\text{Model 1}} \text{English} \xrightarrow{\text{Model 2}} \text{Target Language}$$
- **Quality Nuance:** Translation quality **varies significantly**:
  - Major language pairs (e.g., English ⇄ Spanish, English ⇄ French) exhibit high accuracy.
  - Distant or lower-resource pairs (e.g., Urdu ⇄ Finnish) may produce grammatical inaccuracies or awkward phrasing.
  - Colloquial slang, regional dialects, and Romanized scripts (e.g., Roman Urdu) are not supported accurately.
- **Model Storage:** Each model is ~30 MB. Models must be downloaded on-demand, not all at once.

### 2.2 Live Speech-to-Text (`speech_to_text`)
- **Live Dictation vs. File Transcription:**
  - `speech_to_text` binds to the platform's live `SpeechRecognizer` service. It **cannot** accept an existing `.m4a` audio file and transcribe it retroactively.
- **Microphone Concurrency Caveat (Hardware Dependency):**
  - Attempting to record an audio file to disk while simultaneously running `speech_to_text` on the microphone is an implementation strategy that **is not guaranteed to succeed on all Android devices**.
  - Certain Android OEMs, HAL implementations, or older OS versions enforce strict single-client microphone locking, causing one of the audio listeners to fail or throw an `AudioRecord` error.
  - **Required Real-Device Testing:** This feature must be validated across physical Android handsets. If hardware locks prevent simultaneous access, the app will fall back to sequential dictation or voice-only messaging.
- **Device & Locale Dependency:**
  - Supported speech locales must be checked dynamically at runtime via `speechToText.locales()`.
  - Not all 50+ translation languages have speech models on every phone.
- **Network / Offline Reality:**
  - Offline speech recognition is **not guaranteed** on all Android devices. Most devices require an active internet connection to Google Speech Services unless the user has manually downloaded offline speech packs in Android Settings.

---

## 3. Storage Pricing Reality: Spark vs. Blaze Plans

```
+-------------------------------------------------------------------------+
| Firebase Spark Plan (No Credit Card Required)                           |
|  - Firebase Authentication: Up to 50,000 monthly active users           |
|  - Cloud Firestore: 50,000 reads, 20,000 writes, 20,000 deletes / day   |
|  - Google ML Kit: Local on-device execution (No Google Cloud billing)   |
|  - Android Speech Services: Local OS platform service                   |
+-------------------------------------------------------------------------+
                                    |
            Cloud Storage for audio files requires:
                                    v
+-------------------------------------------------------------------------+
| Firebase Blaze Plan (Pay-as-you-go - Credit Card Required)              |
|  - Cloud Storage: Requires linked billing account to create a bucket    |
|  - No-Cost Allowance: 5 GB storage, 1 GB/day download bandwidth         |
|  - IMPORTANT: Budget alerts are notification triggers only, NOT a hard  |
|    spending cap. They will not automatically stop billing.              |
+-------------------------------------------------------------------------+
```

### Storage Implementation Options for Students:

1. **Option A (Firebase Cloud Storage on Blaze Plan):**
   - The student links a billing account and configures budget alert emails.
   - > [!WARNING]
     > **Budget Alerts are Not Hard Caps:** Google Cloud budget alerts only send notification emails when estimated spending reaches a set amount (e.g., $1.00). **They do not automatically stop resources or cap charges.** Student developers must monitor usage or set up programmatic Cloud Function billing caps if strict hard cutoffs are needed.
   - For a semester viva demo, voice notes will easily stay well within the 5 GB free allowance, but the developer must remain aware of project quotas.
2. **Option B (Zero-Credit-Card Cloud Alternative — Supabase Storage):**
   - If university students do not possess a credit card or university policy forbids linking one, **Supabase Storage** provides a free tier without requiring a credit card.
   - > [!IMPORTANT]
     > **Verification Requirement:** Supabase's current free-tier allowances (e.g., 1 GB storage limit, project pausing rules after 7 days of inactivity, and egress quotas) **must be verified immediately before implementation** to confirm they remain active and suitable for the project's semester timeline.
3. **Option C (Local-Storage Demonstration Mode):**
   - For single-device evaluation, audio files are saved in the device's local cache directory (`getTemporaryDirectory()`), allowing full audio playback and transcription without any cloud storage account.

---

## 4. Typography & Script Handling

| Script Family | Example Languages | Text Direction | Recommended Font Family |
| :--- | :--- | :--- | :--- |
| **Arabic** | Arabic (`ar`), Persian (`fa`) | `TextDirection.rtl` | `GoogleFonts.notoSansArabic()` |
| **Nastaliq** | Urdu (`ur`) | `TextDirection.rtl` | `GoogleFonts.notoNastaliqUrdu()` |
| **Hebrew** | Hebrew (`he`) | `TextDirection.rtl` | `GoogleFonts.notoSansHebrew()` |
| **Latin** | English (`en`), French (`fr`), German (`de`), Spanish (`es`) | `TextDirection.ltr` | `GoogleFonts.inter()` or `GoogleFonts.roboto()` |
| **Devanagari** | Hindi (`hi`), Marathi (`mr`) | `TextDirection.ltr` | `GoogleFonts.notoSansDevanagari()` |
| **CJK** | Chinese (`zh`), Japanese (`ja`), Korean (`ko`) | `TextDirection.ltr` | `GoogleFonts.notoSans()` (CJK variants) |

---

## 5. Flutter Dependencies (`pubspec.yaml`)

```yaml
dependencies:
  flutter:
    sdk: flutter

  # State Management
  provider: ^6.1.2                # or flutter_riverpod: ^2.5.1

  # Firebase Suite (Auth & Firestore run on Spark Plan)
  firebase_core: ^3.1.0
  firebase_auth: ^5.1.0
  cloud_firestore: ^5.0.1
  firebase_storage: ^12.0.1       # Requires Blaze plan (or use Supabase/local fallback)

  # AI Translation & Live Speech
  google_mlkit_translation: ^0.12.0   # 50+ languages on-device translation
  speech_to_text: ^6.6.1               # Live speech-to-text (runtime locale checks)

  # Audio Capture & Playback
  record: ^5.1.2                       # Microphone recording to .m4a (AAC)
  audioplayers: ^6.0.0                 # Audio streaming with duration/seek
  path_provider: ^2.1.3                # Local storage path management
  permission_handler: ^11.3.1          # Android permissions

  # Multilingual UI & Typography
  google_fonts: ^6.2.1                 # Dynamic RTL/LTR font rendering
  intl: ^0.19.0                        # BCP-47 formatting and dates
  uuid: ^4.4.0                         # Unique message IDs
```
