# 05. Firebase Database and Storage Structure

This document details the multi-language database schema, indexing strategies, storage considerations, and hardened security rules for **Cloud Firestore** and **Firebase Cloud Storage**.

---

## 1. Cloud Firestore Architecture

All language representations use standard **ISO 639-1** / **BCP-47** two-letter language codes (e.g., `en`, `ur`, `ar`, `fr`, `de`, `es`, `zh`, `hi`, `ru`, `ja`).

```
firestore_root/
├── users/                         (Collection: User accounts & language settings)
│   └── {userId}/                  (Document)
│
└── chats/                         (Collection: 1-on-1 conversations)
    └── {chatId}/                  (Document)
        └── messages/              (Subcollection: Real-time multilingual message stream)
            └── {messageId}/       (Document)
```

---

## 2. Document Schemas & JSON Specifications

### 2.1 `users` Collection
- **Path:** `/users/{userId}` (where `userId` == `auth.uid`)

```json
{
  "uid": "usr_987xyz654",
  "displayName": "Omar Farooq",
  "email": "omar@example.com",
  "photoUrl": "https://...",
  "preferredLanguage": "ar",            // ISO 639-1 code: "ar", "ur", "en", "fr", "de", "es", etc.
  "preferredLanguageName": "Arabic",    // Human-readable language name
  "scriptDirection": "rtl",             // "rtl" or "ltr"
  "translationMode": "auto",            // "auto", "on_demand", "off"
  "isOnline": true,
  "lastSeen": "2026-11-12T16:00:00Z",   // FieldValue.serverTimestamp()
  "createdAt": "2026-11-01T10:00:00Z"
}
```

### 2.2 `chats` Collection
Maintains 1-on-1 conversation metadata between two registered users.
- **Path:** `/chats/{chatId}`
- **Deterministic Chat ID:** `chatId = [uidA, uidB].sort().join('_')`

```json
{
  "chatId": "usr_111_usr_222",
  "participants": ["usr_111", "usr_222"],
  "participantDetails": {
    "usr_111": {
      "displayName": "Claire Dupont",
      "photoUrl": "https://...",
      "languageCode": "fr",
      "languageName": "French",
      "scriptDirection": "ltr"
    },
    "usr_222": {
      "displayName": "Hans Gruber",
      "photoUrl": "https://...",
      "languageCode": "de",
      "languageName": "German",
      "scriptDirection": "ltr"
    }
  },
  "lastMessage": {
    "text": "Das Projekt kommt sehr gut voran",
    "type": "audio",                   // "text" or "audio"
    "senderId": "usr_111",
    "timestamp": "2026-11-12T16:15:30Z"
  },
  "unreadCounts": {
    "usr_111": 0,
    "usr_222": 1
  },
  "typing": {
    "usr_111": false,
    "usr_222": false
  },
  "updatedAt": "2026-11-12T16:15:30Z"
}
```

### 2.3 `messages` Subcollection
- **Path:** `/chats/{chatId}/messages/{messageId}`

#### Document Case A: Multilingual Text Message
```json
{
  "messageId": "msg_text_001",
  "chatId": "usr_111_usr_222",
  "senderId": "usr_111",
  "receiverId": "usr_222",
  "type": "text",
  "originalContent": "Bonjour, pouvez-vous m'envoyer la dernière version du document ?",
  "originalLanguage": "fr",
  "originalDirection": "ltr",
  "translatedContent": "Hallo, können Sie mir die neueste Version des Dokuments senden?",
  "targetLanguage": "de",
  "targetDirection": "ltr",
  "status": "seen",                     // "sending", "sent", "delivered", "seen"
  "timestamp": "2026-11-12T16:10:00Z"
}
```

#### Document Case B: Multilingual Voice Message
```json
{
  "messageId": "msg_audio_002",
  "chatId": "usr_alice_usr_tariq",
  "senderId": "usr_tariq",
  "receiverId": "usr_alice",
  "type": "audio",
  "audioUrl": "https://...",
  "audioDurationSeconds": 6.8,
  "originalLanguage": "ur",
  "originalDirection": "rtl",
  "audioTranscriptOriginal": "میں کل صبح دس بجے یونیورسٹی پہنچوں گا",
  "targetLanguage": "en",
  "targetDirection": "ltr",
  "audioTranscriptTranslated": "I will arrive at the university at 10 AM tomorrow",
  "sttStatus": "transcribed",           // "transcribed", "unsupported_locale", "failed", "none"
  "status": "delivered",
  "timestamp": "2026-11-12T16:15:00Z"
}
```

---

## 3. Firestore Query & Indexing Strategy

1. **User Email Search:**
   - Single-field index on `users.email` (Ascending) for user lookup.
2. **Recent Conversations Stream:**
   - Query: `chats` collection where `participants array-contains auth.uid` ordered by `updatedAt DESC`.
   - Requires composite index: `participants` (Array Contains) + `updatedAt` (Descending).
3. **Chat Messages Stream:**
   - Query: `/chats/{chatId}/messages` ordered by `timestamp ASC` (or `DESC` with limit for pagination).
   - Handled by single-field index on `timestamp`.

---

## 4. Cloud Storage Layout & Backend Options

```
storage_root/
├── profile_images/
│   └── {userId}.jpg                 # User avatar images
│
└── chat_audio/
    └── {chatId}/
        ├── {messageId_1}.m4a        # Compressed voice message audio (AAC)
        └── {messageId_2}.m4a
```

### Storage Backend Strategy:
- **Primary:** Firebase Cloud Storage. Requires upgrading the project to the **Blaze plan** (requiring a linked credit card/billing account). Note that Google Cloud budget alerts are **notification triggers only and do not automatically stop charges or act as a billing cap**.
- **Alternative (Zero-Credit-Card):** Supabase Storage free tier. **Note:** Its current free-tier allowances, inactivity pausing rules, and egress terms must be verified immediately prior to implementation.
- **Demo Fallback:** Local device storage cache for single-device viva demonstrations.

---

## 5. Hardened Security Rules

### 5.1 Cloud Firestore Security Rules
These rules strictly isolate data: users can **only read/write their own profile and access chats and messages in which they are an explicit participant**.

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {

    function isAuthenticated() {
      return request.auth != null;
    }
    
    function isOwner(userId) {
      return isAuthenticated() && request.auth.uid == userId;
    }

    // 1. Users Collection
    match /users/{userId} {
      // Authenticated users can view public profiles (to discover peers by email)
      allow read: if isAuthenticated();
      // Only the profile owner can write or modify their own data
      allow create, update: if isOwner(userId);
      allow delete: if false;
    }

    // 2. Chats Collection
    match /chats/{chatId} {
      // Users can ONLY read a chat if their UID is explicitly in the participants array
      allow read: if isAuthenticated() && (request.auth.uid in resource.data.participants);

      // Users can ONLY create a chat if they include themselves as one of the 2 participants
      allow create: if isAuthenticated() && 
        (request.auth.uid in request.resource.data.participants) &&
        request.resource.data.participants.size() == 2;

      // Users can ONLY update metadata if they are an active participant
      allow update: if isAuthenticated() && (request.auth.uid in resource.data.participants);
      
      allow delete: if false;

      // 3. Messages Subcollection
      match /messages/{messageId} {
        // Users can ONLY read messages if they are an active participant in the parent chat
        allow read: if isAuthenticated() && 
          request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants;

        // Users can ONLY create a message if:
        // 1. They are an active participant in the parent chat
        // 2. The senderId field matches their authenticated UID
        allow create: if isAuthenticated() && 
          request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants &&
          request.resource.data.senderId == request.auth.uid;

        // Users can ONLY update status (e.g., mark message as seen) if they are a chat participant
        allow update: if isAuthenticated() && 
          request.auth.uid in get(/databases/$(database)/documents/chats/$(chatId)).data.participants;

        allow delete: if false;
      }
    }
  }
}
```

### 5.2 Firebase Cloud Storage Security Rules
These rules ensure that **users cannot access private audio files of conversations they do not participate in**:

```javascript
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {

    function isAuthenticated() {
      return request.auth != null;
    }

    // Profile Avatars: Any authenticated user can read; only the owner can upload (max 5MB)
    match /profile_images/{userId}.jpg {
      allow read: if isAuthenticated();
      allow write: if isAuthenticated() && 
        request.auth.uid == userId &&
        request.resource.size < 5 * 1024 * 1024 &&
        request.resource.contentType.matches('image/.*');
    }

    // Voice Notes: Enforce that only participants of the corresponding Firestore chat can read or write!
    match /chat_audio/{chatId}/{messageId} {
      // Query Firestore to verify that the requesting user's UID is in the chat's participants list
      allow read: if isAuthenticated() && 
        request.auth.uid in firestore.get(/databases/(default)/documents/chats/$(chatId)).data.participants;
      
      allow write: if isAuthenticated() && 
        request.auth.uid in firestore.get(/databases/(default)/documents/chats/$(chatId)).data.participants &&
        request.resource.size < 10 * 1024 * 1024 &&
        request.resource.contentType.matches('audio/.*');
    }
  }
}
```
