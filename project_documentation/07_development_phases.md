# 07. Development Phases and Roadmap

This document outlines the step-by-step engineering roadmap for **AI Multilingual Messenger**, structured to deliver verifiable milestones suitable for a university semester capstone project and final viva defense.

---

## 1. Phased Development Roadmap

```mermaid
flowchart LR
    P1["Phase 1\nSetup & Multilingual Registry"] --> P2["Phase 2\nAuth & Dynamic Lang Selection"]
    P2 --> P3["Phase 3\nReal-time Chat Engine"]
    P3 --> P4["Phase 4\n50+ Lang ML Kit & RTL/LTR"]
    P4 --> P5["Phase 5\nVoice Messaging Pipeline"]
    P5 --> P6["Phase 6\nLive STT Concurrency"]
    P6 --> P7["Phase 7\nReal-Device Testing & Viva"]
```

---

## 2. Detailed Phase Breakdown

### Phase 1: Environment Setup & Foundation
- **Milestone 1.1:** Scaffold Flutter Android project (`minSdkVersion 21`, `targetSdkVersion 34`).
- **Milestone 1.2:** Configure Firebase project on the **Spark Plan** (Authentication and Firestore) and attach `google-services.json`.
- **Milestone 1.3:** Build the **Supported Languages Registry**:
  - Catalog 50+ Google ML Kit supported languages with ISO 639-1 codes, native names, and script directions (`RTL` vs `LTR`).
- **Milestone 1.4:** Configure dynamic typography using `google_fonts` (`Noto Sans Arabic`, `Noto Nastaliq Urdu`, `Inter`).

### Phase 2: Authentication & Dynamic Language Selection Onboarding
- **Milestone 2.1:** Implement Email/Password authentication screens.
- **Milestone 2.2:** Build the **First-Time Language Selection Screen**:
  - Searchable list of supported languages.
  - User picks their primary reading/writing language.
  - Translation display preference (Auto-Translate, On-Demand, Dual-View).
- **Milestone 2.3:** Save user metadata to Firestore (`/users/{uid}`), including `preferredLanguage`, `scriptDirection`, and language name.
- **Milestone 2.4:** Build Profile Settings allowing users to update their language preference at any time.

### Phase 3: Core Real-Time Chat Engine
- **Milestone 3.1:** Implement User Discovery / Search by email, showing peers' avatars and language badges (e.g., `[AR]`, `[UR]`, `[FR]`).
- **Milestone 3.2:** Build Home Screen conversation list with real-time updates and unread count badges.
- **Milestone 3.3:** Build Chat Screen with real-time Firestore stream listener (`/chats/{chatId}/messages`).
- **Milestone 3.4:** Implement message delivery states (`sending`, `sent`, `delivered`, `seen`) and typing indicators.

### Phase 4: Dynamic Multilingual Translation & RTL/LTR Engine
- **Milestone 4.1:** Integrate `google_mlkit_translation`.
- **Milestone 4.2:** Build **On-Demand Model Manager**:
  - Checks if required source and target models exist locally.
  - If missing, downloads model (~30 MB) with clear UI feedback.
- **Milestone 4.3:** Implement N-Way Translation Pipeline:
  - Handles direct pairs (English ⇄ Target) and pivot pairs (e.g., French ⇄ German via English pivot).
- **Milestone 4.4:** Implement **Direction-Adaptive Message Bubble**:
  - Dynamically wraps text in `TextDirection.rtl` or `TextDirection.ltr` based on the message language.
  - Applies Arabic/Urdu typography to RTL messages and clean sans-serif to LTR messages.
  - Includes an original/translated toggle button.

### Phase 5: Voice Messaging & Audio Storage Setup
- **Milestone 5.1:** Configure microphone permissions with `permission_handler`.
- **Milestone 5.2:** Implement in-chat audio recording widget using `record` package (saving compressed `.m4a` with AAC).
- **Milestone 5.3:** Configure audio storage backend:
  - *Option A:* Firebase Storage under Blaze plan with email budget alert notifications (recognizing alerts are notifications only, not hard spending caps).
  - *Option B:* Zero-credit-card alternative (Supabase Storage — requiring pre-implementation verification of its active free-tier quotas and terms) or local device storage cache.
- **Milestone 5.4:** Implement in-chat Audio Player bubble with play/pause, seekbar, duration tracking, and speed toggle (1x, 1.5x, 2x).

### Phase 6: Live Speech-to-Text & Concurrency Strategy
- **Milestone 6.1:** Integrate `speech_to_text` and implement runtime device locale discovery (`speechToText.locales()`).
- **Milestone 6.2:** Implement concurrent audio recording & live dictation pipeline:
  - While user holds the microphone button, audio records to `.m4a` while `speech_to_text` listens on the live microphone stream.
- **Milestone 6.3:** Implement hardware conflict fallback:
  - If concurrent microphone access is rejected by the device audio HAL, gracefully fall back to sequential dictation or voice-only mode.
- **Milestone 6.4:** Pass generated transcript to ML Kit translation to produce translated transcript for the recipient.
- **Milestone 6.5:** Render expandable transcript card inside the audio player bubble showing both original spoken text and translated text.

### Phase 7: Real-Device Testing, Security Hardening & Viva Presentation
- **Milestone 7.1:** Deploy hardened Firestore and Storage Security Rules guaranteeing users can **only** read and write conversations and audio notes they participate in.
- **Milestone 7.2:** Execute explicit **Real-Device Testing Matrix** (see Section 3).
- **Milestone 7.3:** Seed diverse test accounts for examiner evaluation:
  - `alice@en.test` (English)
  - `omar@ar.test` (Arabic)
  - `tariq@ur.test` (Urdu)
  - `claire@fr.test` (French)
  - `hans@de.test` (German)
- **Milestone 7.4:** Assemble final project report, architectural diagrams, viva demonstration script, and presentation slides.

---

## 3. Explicit Real-Device Testing Checklist

Before the final university defense, the following features **must be validated on physical Android hardware**:

| Feature / Behavior | Why a Physical Device is Mandatory | Pass / Fallback Criteria |
| :--- | :--- | :--- |
| **Simultaneous Microphone Access** | Android emulators do not faithfully replicate OEM audio hardware abstraction layers (HAL). Some physical handsets lock microphone access to a single client. | **Pass:** Both `.m4a` audio file and live transcript are captured.<br>**Fallback:** If device HAL throws conflict, activate sequential dictation or send audio note cleanly with notification. |
| **Urdu Nastaliq Typography & Glyph Clipping** | Complex diacritics in Arabic/Urdu can clip along vertical bubble boundaries on varied DPI screens. | **Pass:** Text displays with adequate line height without glyph truncation. |
| **On-Demand ML Kit Model Download over Mobile Data** | Network throttling and background downloading behaviors differ on cellular vs. Wi-Fi. | **Pass:** Progress indicator functions cleanly without freezing the chat UI. |
| **Speech-to-Text Locale Availability across OEMs** | Samsung, Xiaomi, and Google Pixel devices ship with different default speech packs and engines. | **Pass:** App gracefully identifies available locales and provides friendly notices for missing locales. |
| **Storage Security Rule Enforcement** | Validating that a user logged into Device B cannot query or download audio URLs belonging to a chat between User A and User C. | **Pass:** Storage permission denied error generated when unauthorized user attempts access. |
