# 01. Project Requirements

## 1. Executive Summary

**AI Multilingual Messenger** is an Android mobile chat application designed to facilitate cross-lingual communication among speakers of different languages (such as English, Urdu, Arabic, French, German, Spanish, and others supported by the selected on-device translation engine).

The application pairs real-time messaging with on-device machine translation and language-aware voice messaging. Rather than claiming universal, flawless translation or omnipresent offline speech recognition, the system is designed with realistic engineering boundaries appropriate for a rigorous university semester project.

---

## 2. Functional Requirements (FR)

### 2.1 User Authentication & Dynamic Language Configuration
- **FR-01 (Authentication):** Users register and sign in securely via Email/Password using Firebase Authentication.
- **FR-02 (Dynamic Language Selection):** 
  - Users select their preferred primary language from a dynamic list populated from the translation service's supported languages (50+ languages in Google ML Kit).
  - Users can update their language preference at any time in Profile Settings.
- **FR-03 (Translation Display Preferences):**
  - **Auto-Translate:** Automatically translate incoming foreign-language messages into the user's primary language.
  - **On-Demand:** Display original text with a manual "Translate" button.
  - **Dual-View:** Stack both original and translated text simultaneously.
- **FR-04 (User Profile & Presence):** Users manage their display name, optional avatar, status, and public language badge (`[EN]`, `[UR]`, `[AR]`, `[FR]`, etc.).

### 2.2 Contact Discovery & Conversation Management
- **FR-05 (User Search):** Users can search for registered peers by exact email address.
- **FR-06 (Chat List):** The home screen lists active conversations showing the peer's avatar, name, language badge, latest message snippet, unread counter, and timestamp.

### 2.3 Real-Time Messaging & Multilingual Text Delivery
- **FR-07 (One-on-One Messaging):** Real-time text messaging backed by Cloud Firestore snapshot listeners.
- **FR-08 (Delivery Status):** Visual status tracking (`sending`, `sent`, `delivered`, `seen`).
- **FR-09 (Typing Indicators):** Live typing feedback between active participants.

### 2.4 Multi-Language Translation Engine
- **FR-10 (Translation Support for 50+ Languages):** Text translation is powered by Google ML Kit On-Device Translation.
- **FR-11 (Intermediate Pivot Architecture):** 
  - Translations between English and any supported language occur directly.
  - Translations between two non-English languages (e.g., French to German, Arabic to Urdu) utilize English as an intermediate pivot model.
  - Users must be aware that translation quality varies significantly across language pairs.
- **FR-12 (On-Demand Model Download):** The application downloads individual language models (~30 MB each) only when that language is actively required.
- **FR-13 (Dynamic Script & Text-Direction Engine):**
  - Text direction must adjust dynamically:
    - **Right-To-Left (RTL):** For Arabic (`ar`), Urdu (`ur`), Persian (`fa`), Hebrew (`he`).
    - **Left-To-Right (LTR):** For English, French, German, Spanish, Hindi, etc.
  - Appropriate typographic fonts (such as `Noto Sans Arabic` or `Noto Nastaliq Urdu`) must be applied to prevent glyph clipping.

### 2.5 Voice Messaging & Audio Handling
- **FR-14 (Audio Recording):** Users can record voice notes using an in-chat microphone control (saving in compressed `.m4a` format).
- **FR-15 (Audio Playback):** Play, pause, seek, and variable playback speed (1x, 1.5x, 2x).
- **FR-16 (Voice Note Storage Architecture):**
  - Audio files are uploaded to cloud storage to generate a streamable URL.
  - *Billing Consideration:* Firebase Cloud Storage mandates the Blaze (pay-as-you-go) plan with a linked credit card/billing account. Note that Google Cloud budget alerts are **notification triggers only, not hard spending caps**. If a billing account is unavailable or undesirable, an alternative (such as Supabase Storage, pending pre-implementation verification of its current tier) or local demo caching must be used.

### 2.6 Language-Aware Speech Recognition (STT)
- **FR-17 (Audio Recording & Live Speech Recognition Strategy):**
  - Because `speech_to_text` does not transcribe pre-recorded audio files, the proposed strategy is to capture microphone input live while concurrently encoding the audio note to disk.
  - *Real-Device Dependency:* Simultaneous microphone access between an audio recorder and the platform speech recognizer is **not guaranteed to work on every Android device** due to hardware and OS-level microphone sharing constraints. This requires explicit testing on target hardware; if conflicts occur, fallback strategies (e.g., speech-first dictation or voice-only mode) will activate.
- **FR-18 (Runtime Locale Validation):**
  - The app queries available speech recognition locales from the device at runtime (`speechToText.locales()`).
  - If the user's selected language has a matching installed speech locale on the device (e.g., `ur-PK`, `ar-SA`, `en-US`), live transcription proceeds.
  - If the language is not supported by the device's speech recognizer, the app sends the audio note cleanly without transcription, notifying the user accordingly.
- **FR-19 (Transcript Translation):** If live transcription generates text, that text is translated into the recipient's primary language and displayed alongside the audio bubble.

---

## 3. Non-Functional Requirements (NFR)

### 3.1 Performance & Reliability
- **NFR-01 (Chat Responsiveness):** Message synchronization and translation should feel smooth and responsive under normal network conditions.
- **NFR-02 (Storage Footprint):** Language models must be downloaded only when needed, avoiding unnecessary consumption of device storage.
- **NFR-03 (Offline Capabilities & Limits):**
  - Cached text messages and downloaded ML Kit translation models operate offline.
  - Speech recognition is **not guaranteed to work offline** unless the user has manually downloaded offline speech packs in their Android Google Speech settings; otherwise, active internet is required for speech processing.

### 3.2 Usability & Typography
- **NFR-04 (Dual-Direction Consistency):** RTL and LTR message bubbles must coexist in the same conversation thread without alignment glitches or truncated characters.
- **NFR-05 (Transparent User Feedback):** If a model is downloading or speech recognition is unavailable for a given language, the UI must display clear, non-technical status messages.

### 3.3 Security & Data Isolation
- **NFR-06 (Strict Data Access Control):** Firestore and Storage security rules must enforce that users can **only** read and write their own profile and access chats/messages/audio files where their `auth.uid` is explicitly listed as a participant.
- **NFR-07 (Sender Integrity):** Every message write must strictly validate that `request.resource.data.senderId == request.auth.uid`.

---

## 4. Realistic Technical Limitations & Real-Device Testing Needs

| Dimension | Supported Capabilities | Documented Technical Limitations & Testing Needs |
| :--- | :--- | :--- |
| **Text Translation** | 50+ languages supported by Google ML Kit on-device. | • Quality varies significantly by pair.<br>• Uses English as a bridge for non-English pairs.<br>• Slang, idioms, and Romanized scripts are not supported. |
| **Simultaneous Recording & STT** | Attempted concurrent audio capture + live STT. | • **Must be tested on a real physical Android device.** Some OEM devices and Android versions enforce exclusive microphone locking that prevents simultaneous audio recording and speech recognition. |
| **Speech Recognition Availability** | Live speech-to-text via platform SpeechRecognizer during recording. | • Relies on speech engines installed on the user's device.<br>• Locales must be checked at runtime.<br>• Offline STT is not guaranteed on all devices. |
| **Cloud Storage & Billing** | Cloud-hosted `.m4a` voice messages. | • Firebase Cloud Storage requires the **Blaze plan** with a linked credit card.<br>• **Budget alerts are notifications only, not automatic shutdown limits.**<br>• Supabase Storage is a zero-card alternative whose latest free-tier quotas and pausing rules must be verified prior to implementation. |
