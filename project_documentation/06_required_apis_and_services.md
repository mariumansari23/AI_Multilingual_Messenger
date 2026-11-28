# 06. Required APIs, Services, and Billing Realities

This document details every external service, API, platform dependency, and financial requirement for **AI Multilingual Messenger**, separating no-cost services from components requiring billing setup.

---

## 1. Services & Billing Classification

| Service / API | Provider | Usage in Project | Plan / Billing Requirement | Financial Cost Impact |
| :--- | :--- | :--- | :--- | :--- |
| **Firebase Authentication** | Google Cloud | User registration, password authentication, and session tokens. | **Spark Plan** (No credit card needed). | **$0 (100% Free)** up to 50k monthly active users. |
| **Cloud Firestore** | Google Cloud | Real-time NoSQL message database and user profile storage. | **Spark Plan** (No credit card needed). | **$0 (100% Free)** up to 50k reads / 20k writes daily. |
| **Google ML Kit Translate** | Google Mobile Services (On-Device) | Translates text across **50+ languages** directly on the phone. | Local OS library (No cloud billing account). | **$0 (100% Free)**. Models downloaded on-demand (~30 MB each). |
| **Android Speech Recognizer** | Android OS / Google Play Services | Captures **live microphone dictation** during voice note recording. | Native platform service (`speech_to_text`). | **$0 (100% Free)**. Available locales checked at runtime. |
| **Google Fonts API** | Google | Caches international fonts (Arabic, Urdu, Latin, Devanagari, etc.). | Open-source API. | **$0 (100% Free)**. |
| **Firebase Cloud Storage** | Google Cloud | Hosting `.m4a` voice message recordings and avatar images. | **Blaze Plan Required** (Credit card / billing account mandatory). | Free allowance: 5 GB storage, 1 GB/day transfer. Overages billed to card. |

---

## 2. In-Depth: Cloud Storage Billing Reality & Alternative Solutions

> [!WARNING]
> **Firebase Storage Billing & Budget Alert Facts:**
> - Cloud Storage for Firebase **mandates the Blaze (Pay-as-you-go) plan** with a linked credit card or billing account to create a bucket, even if usage stays within the 5 GB free tier.
> - **Budget alerts are NOT hard spending limits or billing caps.** Google Cloud budget alerts only send notification emails when spending reaches a threshold; they **do not automatically shut down resources or stop billing**.

### Implementation Paths for Voice Storage:

1. **Path A — Firebase Storage under Blaze Plan with Budget Alerts (Standard):**
   - The developer links a billing account and sets email budget alert notifications.
   - For a semester viva demo, voice notes will easily stay well within the 5 GB free allowance. However, developers must actively monitor the console because alerts do not cap spending.
2. **Path B — Zero-Credit-Card Cloud Alternative (Supabase Storage):**
   - If students do not possess a credit card or university policies prevent linking one, **Supabase Storage** provides a free tier without a credit card requirement.
   - > [!IMPORTANT]
     > **Pre-Implementation Verification Required:** Supabase's current free-tier terms (e.g., 1 GB storage limit, project pausing after 7 days of inactivity, and egress quotas) **must be verified immediately before implementation** to confirm they remain active and suitable for the project's semester timeline.
3. **Path C — Local Storage Demonstration Mode (Viva / Lab Only):**
   - Audio notes are stored in the device's local cache directory. Voice recording, local playback, and live speech transcription remain fully testable on a single device without any cloud storage account.

---

## 3. In-Depth: Text Translation Capabilities & Limitations (Google ML Kit)

### 3.1 Scope & Mechanism
- **Languages:** 50+ languages supported by Google ML Kit.
- **English-Pivot Translation:**
  - Direct translation is performed for English ⇄ Any supported language.
  - Non-English to Non-English pairs (e.g., French ⇄ German, Arabic ⇄ Urdu) execute through an intermediate English pivot:
    $$\text{Source} \to \text{English} \to \text{Target}$$
- **Quality Nuance:**
  - Translation quality is **not uniform across all language pairs**.
  - High-resource language pairs with extensive training data (e.g., English-Spanish, English-French) achieve strong semantic accuracy.
  - Lower-resource or linguistically distant pairs (e.g., Urdu-Russian or Hindi-Finnish) may exhibit grammatical imperfections.
  - The app makes no claim of professional human-level translation.
- **Storage Requirement:** Each language pack is ~30 MB. Language models are downloaded strictly on demand to conserve device storage.

---

## 4. In-Depth: Speech Recognition Capabilities & Boundaries (`speech_to_text`)

### 4.1 Live Microphone Streaming vs. Pre-Recorded File Transcription
- `speech_to_text` binds to Android's `SpeechRecognizer` service to capture **live microphone audio in real time**. It **cannot** accept an existing `.m4a` file from disk and generate a transcript after the fact.

### 4.2 Simultaneous Recording & STT Caveat (Real-Device Testing Required)
- **The Approach:** The app attempts to record the audio note to `.m4a` while concurrently feeding live microphone audio to `speech_to_text`.
- **Hardware Limitation:** **Simultaneous microphone access is not guaranteed to work across all Android devices.** Certain Android OEMs, HAL layers, and Android versions enforce exclusive microphone locking.
- **Testing Requirement:** This behavior **must be tested on a physical target Android device**. If hardware locks cause audio recording or STT to fail, the app falls back to sequential dictation or voice-only mode.

### 4.3 Runtime Locale Discovery & Network Reality
- The application queries the device's available speech recognition locales at runtime using `speechToText.locales()`.
- If the language is unsupported on that phone, the user is notified that the audio note will send without transcription.
- **Offline speech recognition is not guaranteed on all Android devices**; active internet connectivity is generally required unless the user has manually downloaded offline speech packs in Android Settings.

---

## 5. Android Permissions (`AndroidManifest.xml`)

```xml
<!-- Network communications (Firestore, Auth, Storage) -->
<uses-permission android:name="android.permission.INTERNET" />
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />

<!-- Microphone capture for voice notes and live STT -->
<uses-permission android:name="android.permission.RECORD_AUDIO" />

<!-- Local audio file management -->
<uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" 
    android:maxSdkVersion="32" />
<uses-permission android:name="android.permission.READ_MEDIA_AUDIO" />
```
