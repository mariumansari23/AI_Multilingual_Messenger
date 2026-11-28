# 04. System Architecture

## 1. High-Level System Architecture

The **AI Multilingual Messenger** employs a **Serverless Mobile Architecture** (Backend-as-a-Service, or BaaS). The client-side Flutter application coordinates directly with Firebase Cloud Services for real-time data sync and handles machine translation and speech recognition via on-device AI engines.

```mermaid
flowchart TB
    subgraph ClientDevice["Android Mobile Client (Flutter)"]
        direction TB
        UI["Presentation Layer\n(Screens, Bilingual Bubbles, RTL/LTR Handlers)"]
        State["State Management Layer\n(ChatProvider, LanguageProvider, VoiceProvider)"]
        
        subgraph CoreAIEngines["On-Device AI & Media Engines"]
            ModelMgr["ML Kit Model Manager\n(On-demand downloads for 50+ languages)"]
            Translator["Translation Engine\n(Direct & English-Pivot Translation)"]
            STTEngine["Live Speech Recognizer\n(Runtime Locale Discovery & Live Dictation)"]
            AudioCore["Audio Engine\n(Record .m4a & AudioPlayers)"]
        end

        Repo["Data & Repository Layer\n(AuthRepo, ChatRepo, StorageRepo)"]
        
        UI --> State
        State --> CoreAIEngines
        State --> Repo
    end

    subgraph FirebaseCloud["Firebase Cloud Infrastructure"]
        direction TB
        FAuth["Firebase Authentication\n(Spark Plan: 100% Free)"]
        FS["Cloud Firestore\n(Spark Plan: 100% Free)"]
        FStore["Cloud Storage for Voice Notes\n(Blaze Plan required / Or Free-Tier Alt)"]
    end

    Repo -->|gRPC / SSL| FAuth
    Repo -->|Live Snapshot Stream| FS
    Repo -->|Binary Upload / Download| FStore
```

---

## 2. Flutter Clean Layered Architecture

To ensure high maintainability, testability, and code readability for university examiners, the Flutter project is structured into four distinct layers:

```
lib/
├── core/
│   ├── constants/             # App colors, dimensions, Firestore collection keys
│   ├── localization/
│   │   ├── language_model.dart       # ISO code, name, nativeName, scriptDirection (RTL/LTR)
│   │   ├── supported_languages.dart  # Registry of 50+ ML Kit languages + STT locale mappings
│   │   └── text_direction_helper.dart# Computes TextDirection (RTL vs LTR) dynamically
│   ├── theme/                 # Bilingual typography (Noto Sans Arabic, Noto Nastaliq, Inter)
│   └── errors/                # Custom failure & exception classes
├── data/
│   ├── models/                # UserModel, MessageModel, ChatModel (JSON serialization)
│   └── repositories/          # AuthRepository, ChatRepository, StorageRepository
├── services/
│   ├── translation_service.dart     # Google ML Kit translator wrapper & model downloader
│   ├── speech_service.dart          # Language-aware live speech-to-text listener
│   ├── audio_recorder_service.dart  # Microphone capture to .m4a
│   └── audio_player_service.dart    # Audio playback streaming with scrubber
├── presentation/
│   ├── providers/             # AuthProvider, ChatProvider, LanguageProvider, VoiceProvider
│   ├── screens/               # AuthScreen, HomeScreen, ChatScreen, LanguageSelectScreen, ProfileScreen
│   └── widgets/               # MessageBubble, AudioBubble, LanguageBadge, TranscriptCard
└── main.dart                  # App initialization, Firebase config, DI setup
```

---

## 3. Dynamic Text-Direction (RTL / LTR) Architecture

Handling mixed scripts seamlessly in the same conversation thread:

```mermaid
flowchart TD
    Msg["Incoming or Outgoing Message\n{content, languageCode: 'ar' | 'ur' | 'en' | 'fr'}"]
    Msg --> Check["DirectionalityHelper.isRTL(languageCode)"]
    Check -->|True: 'ar', 'ur', 'he', 'fa'| RTL["Wrap with Directionality(TextDirection.rtl)\nApply Arabic/Urdu Typography (Noto)"]
    Check -->|False: 'en', 'fr', 'de', 'es'| LTR["Wrap with Directionality(TextDirection.ltr)\nApply Latin/Standard Typography (Inter)"]
    RTL --> Bubble["Render Bubble: Align sender to trailing edge,\ntext flows right-to-left"]
    LTR --> Bubble["Render Bubble: Align sender to trailing edge,\ntext flows left-to-right"]
```

- **Separation of Alignment vs. Text Direction:**
  - **Alignment:** Outgoing messages appear on the user's trailing side; incoming messages appear on the leading side.
  - **Directionality:** Inside the bubble, the text layout respects the *language script*. An Arabic or Urdu translation inside an incoming bubble aligns Right-To-Left cleanly, without disturbing the outer message position.

---

## 4. Multi-Language Data Flow Pipelines

### 4.1 N-Way Text Translation Flow
```mermaid
flowchart TD
    Start["User A types text in Source Language (e.g., French)"] --> Target["Determine User B Target Language (e.g., German)"]
    Target --> Check["Check if ML Kit models are downloaded on device\n('fr' and 'de')"]
    Check -- No --> Download["Download missing language pack (~30 MB)\nDisplay download indicator"]
    Check -- Yes --> Trans["Run On-Device Translation\n('fr' -> Pivot 'en' -> 'de')\n(Quality depends on pair corpus)"]
    Download --> Trans
    Trans --> Payload["Construct Firestore Message Payload\n{originalText, originalLang: 'fr', translatedText, targetLang: 'de'}"]
    Payload --> DB["Write to /chats/{chatId}/messages\n(Validated by Firestore Security Rules)"]
    DB --> Push["Firestore Real-time push to User B"]
    Push --> Render["User B renders German text with correct LTR layout"]
```

### 4.2 Voice Messaging Pipeline & Hardware Concurrency Caveat
```mermaid
flowchart TD
    Rec["1. User presses & holds Mic button\n(Configured language: Urdu)"]
    Rec --> CheckSTT["2. Speech Service checks runtime locales\nDevice has 'ur_PK' locale?"]
    
    subgraph CaptureStrategy["Attempted Live Microphone Capture"]
        CheckSTT -- Supported --> ConcurCheck{"Does device hardware allow\nconcurrent mic access?"}
        ConcurCheck -- Yes --> Dictate["3a. SpeechRecognizer listens live\nYields transcript: 'میں وقت پر پہنچوں گا'"]
        ConcurCheck -- No / Conflict --> Fallback["3b. Audio recorded to .m4a normally;\nSTT skipped or run sequentially"]
        Rec --> AudioRecord["3c. Record audio stream to 'note.m4a' (AAC)"]
    end

    Dictate --> Translate["4. ML Kit translates transcript to recipient's language\n('ur' -> 'en': 'I will arrive on time')"]
    AudioRecord --> Upload["5. Upload 'note.m4a' to Storage\n(Protected by participant-only storage rules)"]
    
    Upload & Translate --> Commit["6. Commit Document to Firestore\n{audioUrl, origLang, transcriptOrig, targetLang, transcriptTrans, sttStatus}"]
    Fallback & Upload --> Commit
    Commit --> Receive["7. Recipient receives live message:\nCan play audio AND read English translation if available"]
```

---

## 5. Offline Capabilities and Real-Device Testing Needs

1. **Firestore Offline Persistence:**
   - Cloud Firestore enables local disk persistence by default on Android.
   - Users can review prior conversations, transcripts, and cached translations offline.
2. **On-Device Translation Offline:**
   - Once a language pack is downloaded by Google ML Kit, translation functions **100% offline**.
3. **Features Requiring Explicit Real-Device Testing:**
   - **Simultaneous Audio Recording & Speech Dictation:** Must be tested across physical Android devices to verify whether the hardware audio HAL permits concurrent access.
   - **Urdu Nastaliq Font Clipping:** Must be checked on physical screens to confirm line-height avoids cutting off tall Arabic/Urdu diacritics.
   - **On-Demand ML Kit Download under Mobile Data:** Must be tested on physical networks with cellular data restrictions.
   - **Device Speech Locale Availability:** Must be verified on real devices with diverse Android OEM skins (e.g., Samsung OneUI, Xiaomi MIUI, Pure Android).
