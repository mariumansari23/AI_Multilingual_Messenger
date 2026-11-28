# 02. Main Features and User Roles

## 1. User Roles Matrix

| Role | Description | Access Rights & Privileges |
| :--- | :--- | :--- |
| **Standard User (Primary Actor)** | Registered user communicating with contacts worldwide. | • Authenticate via Email/Password.<br>• Choose primary language dynamically from the 50+ supported by ML Kit.<br>• Search other registered users by email.<br>• Participate only in conversations where they are an authorized member.<br>• Send/receive text messages with on-device translation.<br>• Record voice messages with live speech-to-text (subject to device hardware compatibility).<br>• Play back incoming audio notes and view available transcripts.<br>• Download language packs on-demand. |
| **Academic Evaluator / Demo Persona** | Examiner or instructor evaluating the project viva. | • Instant access to pre-configured demo accounts representing distinct languages (e.g., `alice@en.test`, `omar@ar.test`, `tariq@ur.test`, `claire@fr.test`, `hans@de.test`).<br>• Evaluate RTL vs. LTR text rendering and language-pair translation behaviors.<br>• Test live voice dictation and inspect audio playback on physical test hardware. |
| **Project Administrator (Developer Console)** | Student managing Firebase settings and security rules. | • Review Firestore rules and usage in Firebase Console.<br>• Manage Cloud Storage (Blaze plan configuration or alternative free-tier backend).<br>• Enforce user isolation and data integrity. |

---

## 2. Detailed Feature Breakdown

### Feature 1: Dynamic Language Selection & Onboarding
- **Searchable Language Catalog:** Users select their primary language from 50+ supported languages.
- **Language Metadata:**
  - Language Code (ISO 639-1 / BCP-47, e.g., `en`, `ur`, `ar`, `fr`, `de`, `es`).
  - Script Direction (`RTL` or `LTR`).
  - Runtime STT status (queried dynamically from device speech engine).
- **Translation Display Modes:**
  - *Auto-Translate:* Automatically translates incoming messages that differ from the user's primary language.
  - *On-Demand:* Displays the original message with an explicit "Translate" button.
  - *Dual-View:* Displays original and translated text stacked within the message bubble.

### Feature 2: Contact Discovery & Chat Management
- **Email Search:** Direct lookup of registered users by email to initiate a chat.
- **Recent Chats:** Conversation list showing peer name, avatar, preferred language badge, snippet of last message, unread indicator, and timestamp.

### Feature 3: Multi-Language Text Messaging & Dynamic Typography
- **50+ Language Pairs:** On-device translation using Google ML Kit.
  - *Pair Reality:* English ⇄ Target is direct; Non-English ⇄ Non-English translates through an English pivot. Translation quality varies across languages.
- **On-Demand Model Download:** Models (~30 MB each) download only when needed, with user notification.
- **Dynamic Text Direction (RTL / LTR):**
  - Messages automatically render with `TextDirection.rtl` (Arabic, Urdu, Persian, Hebrew) or `TextDirection.ltr` (English, French, Spanish, German, Hindi).
  - Appropriate fonts (`Noto Sans Arabic`, `Noto Nastaliq Urdu`, `Inter`) ensure correct rendering without broken letter connections.

### Feature 4: Voice Messaging & Live Speech-to-Text Implementation
- **The Microphone Concurrency Approach & Device Caveat:**
  - `speech_to_text` binds to the platform's live speech recognizer and cannot transcribe pre-recorded audio files.
  - *Target Approach:* The app attempts to record microphone audio to `.m4a` while simultaneously streaming input to `speech_to_text`.
  - *Important Real-Device Caveat:* **Simultaneous microphone access is not guaranteed to work on every Android device.** Some OEM hardware and Android HAL versions enforce exclusive microphone locking. This feature must be tested on physical devices. If a hardware conflict occurs, the app falls back gracefully:
    - *Fallback A:* Sequential mode (user dictates live speech first to preview transcript, then confirms sending the audio/text).
    - *Fallback B:* Voice-only mode (audio note is recorded and sent cleanly without automated transcription).
- **Runtime Speech Locale Verification:**
  - Before starting STT, the app checks if the user's language is supported by the device's installed speech recognition engine.
  - If unsupported, the voice note is recorded and sent normally; the user is informed that speech transcription is unavailable for that language on their device.
- **Audio Storage Backend:**
  - Audio files are uploaded to cloud storage to generate a streamable URL.
  - *Firebase Storage Reality:* Requires the Blaze plan (credit card needed). Budget alerts are **email notifications only, not automatic billing caps**.
  - *Zero-Card Alternative:* Supabase Storage free tier (requires verification of current limits prior to implementation) or local-storage demo mode.

---

## 3. End-to-End User Journey Flows

### Flow A: Multi-Language Text Conversation (English ⇄ Arabic)
```mermaid
sequenceDiagram
    autonumber
    actor Alice as Alice (Speaks English - LTR)
    participant AppA as Alice's App
    participant DB as Cloud Firestore
    participant AppB as Omar's App
    actor Omar as Omar (Speaks Arabic - RTL)

    Alice->>AppA: Types: "Can we schedule our meeting for tomorrow?"
    AppA->>DB: Writes message (content, senderId: Alice, lang: 'en')
    DB-->>AppB: Real-time listener delivers message
    AppB->>AppB: Detects Omar's lang is 'ar' != 'en'
    AppB->>AppB: ML Kit translates 'en' -> 'ar' (on-device)
    AppB->>Omar: Renders Arabic text (RTL): "هل يمكننا تحديد موعد اجتماعنا غداً؟"
    Omar->>AppB: Types reply in Arabic (RTL): "نعم، الساعة العاشرة صباحاً تناسبني"
    AppB->>DB: Writes reply (content, senderId: Omar, lang: 'ar')
    DB-->>AppA: Real-time listener delivers message
    AppA->>AppA: ML Kit translates 'ar' -> 'en' (on-device)
    AppA->>Alice: Renders English text (LTR): "Yes, 10:00 AM suits me"
```

### Flow B: Voice Messaging with Live STT (Urdu to English)
```mermaid
sequenceDiagram
    autonumber
    actor Tariq as Tariq (Speaks Urdu)
    participant AppT as Tariq's App
    participant Mic as Device Microphone (Subject to HW concurrency)
    participant Storage as Cloud Storage (Blaze / Free Alt)
    participant ML as On-Device ML Kit
    participant DB as Cloud Firestore
    actor Alice as Alice (Speaks English)

    Tariq->>AppT: Presses and holds Mic button
    AppT->>AppT: Validates device supports 'ur_PK' STT locale
    par Attempted Concurrent Audio & STT (Hardware Dependent)
        AppT->>Mic: Encodes audio stream to 'note.m4a'
        AppT->>Mic: Listens live for speech dictation
    end
    Tariq->>AppT: Releases Mic button
    AppT->>AppT: Yields Urdu transcript: "میں وقت پر پہنچ جاؤں گا"
    AppT->>ML: Translates Urdu transcript to English ('ur' -> 'en')
    ML-->>AppT: Returns English: "I will arrive on time"
    AppT->>Storage: Uploads 'note.m4a'
    Storage-->>AppT: Returns audio download URL
    AppT->>DB: Writes message {audioUrl, origLang: 'ur', transcriptUr, targetLang: 'en', transcriptEn}
    DB-->>Alice: Message delivered
    Alice->>Alice: Sees audio bubble with English transcript: "I will arrive on time"
    Alice->>Alice: Can press Play to hear Tariq's original voice note
```
