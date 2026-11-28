import { describe, it, before, after, beforeEach } from 'node:test';
import assert from 'node:assert';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');
const { doc, getDoc, setDoc, updateDoc, deleteDoc, writeBatch, runTransaction } = require('firebase/firestore');

const PROJECT_ID = 'ai-multilingual-messenger';

describe('Firestore Security Rules', () => {
  let testEnv;

  before(async () => {
    testEnv = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {
        rules: readFileSync('firestore.rules', 'utf8'),
        host: '127.0.0.1',
        port: 8080,
      },
    });
  });

  after(async () => {
    if (testEnv) {
      await testEnv.cleanup();
    }
  });

  beforeEach(async () => {
    await testEnv.clearFirestore();
  });

  // ── 1. Public user profiles ────────────────────────────────────────────────
  describe('Public Profiles (/users/{uid})', () => {
    const validProfile = (uid) => ({
      uid,
      displayName: 'Alice Johnson',
      displayNameLowercase: 'alice johnson',
      preferredLanguage: 'en',
      avatarUrl: 'https://example.com/avatar.png',
      isOnline: true,
      lastSeen: Date.now(),
      createdAt: Date.now(),
      updatedAt: Date.now(),
    });

    it('Unauthenticated users cannot read public profiles', async () => {
      const unauthedDb = testEnv.unauthenticatedContext().firestore();
      await assertFails(getDoc(doc(unauthedDb, 'users', 'user_1')));
    });

    it('Unauthenticated users cannot write public profiles', async () => {
      const unauthedDb = testEnv.unauthenticatedContext().firestore();
      await assertFails(
        setDoc(doc(unauthedDb, 'users', 'user_1'), validProfile('user_1'))
      );
    });

    it('Authenticated users can read public profiles', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1'),
          validProfile('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_2').firestore();
      await assertSucceeds(getDoc(doc(authedDb, 'users', 'user_1')));
    });

    it('Users can create their own public profile with valid fields', async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      await assertSucceeds(
        setDoc(doc(authedDb, 'users', 'user_1'), validProfile('user_1'))
      );
    });

    it("Users cannot create another user's profile", async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      await assertFails(
        setDoc(doc(authedDb, 'users', 'user_2'), validProfile('user_2'))
      );
    });

    it('Public profiles cannot contain email fields on create', async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      const profileWithEmail = {
        ...validProfile('user_1'),
        email: 'user1@example.com',
      };
      await assertFails(
        setDoc(doc(authedDb, 'users', 'user_1'), profileWithEmail)
      );
    });

    it('Users cannot update another user profile', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1'),
          validProfile('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_2').firestore();
      await assertFails(
        updateDoc(doc(authedDb, 'users', 'user_1'), {
          displayName: 'Hacked Name',
        })
      );
    });

    it('Public profiles cannot contain email fields on update', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1'),
          validProfile('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      await assertFails(
        updateDoc(doc(authedDb, 'users', 'user_1'), {
          email: 'alice@example.com',
        })
      );
    });

    it('Users cannot delete public profiles', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1'),
          validProfile('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      await assertFails(deleteDoc(doc(authedDb, 'users', 'user_1')));
    });

    it('Immutable fields (uid, createdAt) cannot be changed on update', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1'),
          validProfile('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      await assertFails(
        updateDoc(doc(authedDb, 'users', 'user_1'), {
          uid: 'different_uid',
        })
      );
      await assertFails(
        updateDoc(doc(authedDb, 'users', 'user_1'), {
          createdAt: 12345,
        })
      );
    });
  });

  // ── 2. Private account documents ───────────────────────────────────────────
  describe('Private Account Documents (/users/{uid}/private/account)', () => {
    const validAccount = (uid) => ({
      uid,
      email: `${uid}@example.com`,
      createdAt: Date.now(),
      updatedAt: Date.now(),
    });

    it('Owners can create and read their own private account', async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      const accountRef = doc(authedDb, 'users', 'user_1', 'private', 'account');

      await assertSucceeds(setDoc(accountRef, validAccount('user_1')));
      await assertSucceeds(getDoc(accountRef));
    });

    it("Users cannot access another user's private account", async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'users', 'user_1', 'private', 'account'),
          validAccount('user_1')
        );
      });

      const authedDb = testEnv.authenticatedContext('user_2').firestore();
      const foreignAccountRef = doc(
        authedDb,
        'users',
        'user_1',
        'private',
        'account'
      );

      await assertFails(getDoc(foreignAccountRef));
      await assertFails(
        setDoc(foreignAccountRef, validAccount('user_1'))
      );
      await assertFails(
        updateDoc(foreignAccountRef, { email: 'malicious@example.com' })
      );
    });

    it('Private account rejects arbitrary fields on create', async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      const accountRef = doc(authedDb, 'users', 'user_1', 'private', 'account');

      await assertFails(
        setDoc(accountRef, {
          ...validAccount('user_1'),
          arbitraryField: 'not_allowed',
        })
      );
    });
  });

  // ── 3. Conversations (/conversations/{conversationId}) ──────────────────────
  describe('Conversations Security Rules', () => {
    const validConversation = (uidA, uidB) => {
      const participants = [uidA, uidB].sort();
      const id = `${participants[0]}_${participants[1]}`;
      const now = Date.now();
      return {
        id,
        participantIds: participants,
        participantDetails: {
          [uidA]: { displayName: 'User A', preferredLanguage: 'en' },
          [uidB]: { displayName: 'User B', preferredLanguage: 'ur' },
        },
        lastMessageContent: '',
        lastMessageSenderId: '',
        lastMessageTimestamp: now,
        unreadCounts: {
          [uidA]: 0,
          [uidB]: 0,
        },
        createdAt: now,
        updatedAt: now,
      };
    };

    it('Authenticated participant can create conversation with valid canonical ID', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const convData = validConversation('user_a', 'user_b');
      const convRef = doc(authedDb, 'conversations', convData.id);

      await assertSucceeds(setDoc(convRef, convData));
    });

    it('Non-participant cannot create a conversation', async () => {
      const authedDb = testEnv.authenticatedContext('user_intruder').firestore();
      const convData = validConversation('user_a', 'user_b');
      const convRef = doc(authedDb, 'conversations', convData.id);

      await assertFails(setDoc(convRef, convData));
    });

    it('Creation fails if canonical ID does not match alphabetical sort', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const convData = validConversation('user_a', 'user_b');
      // Intentionally invert doc id
      const invertedRef = doc(authedDb, 'conversations', 'user_b_user_a');

      await assertFails(setDoc(invertedRef, { ...convData, id: 'user_b_user_a' }));
    });

    it('Creation fails with duplicate or non-distinct participants', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const now = Date.now();
      const invalidData = {
        id: 'user_a_user_a',
        participantIds: ['user_a', 'user_a'],
        participantDetails: {},
        lastMessageContent: '',
        lastMessageSenderId: '',
        lastMessageTimestamp: now,
        unreadCounts: { user_a: 0 },
        createdAt: now,
        updatedAt: now,
      };
      await assertFails(
        setDoc(doc(authedDb, 'conversations', 'user_a_user_a'), invalidData)
      );
    });

    it('Participant can read their conversation, non-participant cannot', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const participantDb = testEnv.authenticatedContext('user_b').firestore();
      await assertSucceeds(getDoc(doc(participantDb, 'conversations', convData.id)));

      const nonParticipantDb = testEnv.authenticatedContext('user_other').firestore();
      await assertFails(getDoc(doc(nonParticipantDb, 'conversations', convData.id)));
    });

    it('Authenticated user can transactionally get-or-create a non-existent canonical conversation', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const convData = validConversation('user_a', 'user_b');
      const convRef = doc(authedDb, 'conversations', convData.id);

      await assertSucceeds(
        runTransaction(authedDb, async (tx) => {
          const snap = await tx.get(convRef);
          assert.strictEqual(snap.exists(), false);
          tx.set(convRef, convData);
        })
      );
    });

    it('Unauthenticated user cannot read a non-existent or existing conversation', async () => {
      const convData = validConversation('user_a', 'user_b');
      const unauthedDb = testEnv.unauthenticatedContext().firestore();
      await assertFails(getDoc(doc(unauthedDb, 'conversations', convData.id)));

      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });
      await assertFails(getDoc(doc(unauthedDb, 'conversations', convData.id)));
    });

    it('Legitimate atomic batch containing a message creation and matching conversation update succeeds', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const senderDb = testEnv.authenticatedContext('user_a').firestore();
      const batch = writeBatch(senderDb);
      const msgRef = doc(senderDb, 'conversations', convData.id, 'messages', 'msg_101');
      const convRef = doc(senderDb, 'conversations', convData.id);

      batch.set(msgRef, {
        messageId: 'msg_101',
        chatId: convData.id,
        senderId: 'user_a',
        senderName: 'User A',
        receiverId: 'user_b',
        type: 'text',
        originalContent: 'Hello from A',
        originalLanguage: 'en',
        originalDirection: 'ltr',
        status: 'sent',
        timestamp: new Date().toISOString(),
      });
      batch.update(convRef, {
        lastMessageContent: 'Hello from A',
        lastMessageSenderId: 'user_a',
        lastMessageTimestamp: Date.now(),
        lastMessageId: 'msg_101',
        updatedAt: Date.now(),
        'unreadCounts.user_b': 1,
      });

      await assertSucceeds(batch.commit());
    });

    it('Conversation metadata-only update without a message fails', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const senderDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(
        updateDoc(doc(senderDb, 'conversations', convData.id), {
          lastMessageContent: 'Hello from A',
          lastMessageSenderId: 'user_a',
          lastMessageTimestamp: Date.now(),
          lastMessageId: 'msg_orphan',
          updatedAt: Date.now(),
          'unreadCounts.user_b': 1,
        })
      );
    });

    it('Message with mismatched content or sender fails to authorize conversation update', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const senderDb = testEnv.authenticatedContext('user_a').firestore();

      // Mismatched content
      const batch1 = writeBatch(senderDb);
      batch1.set(doc(senderDb, 'conversations', convData.id, 'messages', 'msg_mis1'), {
        messageId: 'msg_mis1',
        chatId: convData.id,
        senderId: 'user_a',
        senderName: 'User A',
        receiverId: 'user_b',
        type: 'text',
        originalContent: 'Actual Content',
        originalLanguage: 'en',
        originalDirection: 'ltr',
        status: 'sent',
        timestamp: new Date().toISOString(),
      });
      batch1.update(doc(senderDb, 'conversations', convData.id), {
        lastMessageContent: 'Forged Content',
        lastMessageSenderId: 'user_a',
        lastMessageTimestamp: Date.now(),
        lastMessageId: 'msg_mis1',
        updatedAt: Date.now(),
        'unreadCounts.user_b': 1,
      });
      await assertFails(batch1.commit());

      // Mismatched sender (claim user_b is sender while authenticated as user_a)
      const batch2 = writeBatch(senderDb);
      batch2.set(doc(senderDb, 'conversations', convData.id, 'messages', 'msg_mis2'), {
        messageId: 'msg_mis2',
        chatId: convData.id,
        senderId: 'user_a',
        senderName: 'User A',
        receiverId: 'user_b',
        type: 'text',
        originalContent: 'Hello from A',
        originalLanguage: 'en',
        originalDirection: 'ltr',
        status: 'sent',
        timestamp: new Date().toISOString(),
      });
      batch2.update(doc(senderDb, 'conversations', convData.id), {
        lastMessageContent: 'Hello from A',
        lastMessageSenderId: 'user_b',
        lastMessageTimestamp: Date.now(),
        lastMessageId: 'msg_mis2',
        updatedAt: Date.now(),
        'unreadCounts.user_b': 1,
      });
      await assertFails(batch2.commit());
    });

    it('A new conversation and its first message created in the same batch succeed', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const convData = validConversation('user_a', 'user_b');
      convData.lastMessageContent = 'First message';
      convData.lastMessageSenderId = 'user_a';
      convData.lastMessageId = 'msg_init';
      convData.unreadCounts = { user_a: 0, user_b: 1 };

      const batch = writeBatch(authedDb);
      batch.set(doc(authedDb, 'conversations', convData.id), convData);
      batch.set(doc(authedDb, 'conversations', convData.id, 'messages', 'msg_init'), {
        messageId: 'msg_init',
        chatId: convData.id,
        senderId: 'user_a',
        senderName: 'User A',
        receiverId: 'user_b',
        type: 'text',
        originalContent: 'First message',
        originalLanguage: 'en',
        originalDirection: 'ltr',
        status: 'sent',
        timestamp: new Date().toISOString(),
      });
      await assertSucceeds(batch.commit());
    });

    it('Non-participant cannot update a conversation', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const intruderDb = testEnv.authenticatedContext('user_intruder').firestore();
      await assertFails(
        updateDoc(doc(intruderDb, 'conversations', convData.id), {
          'unreadCounts.user_b': 0,
        })
      );
    });

    it('Participant can update conversation on markConversationAsRead (resets own count)', async () => {
      const convData = validConversation('user_a', 'user_b');
      convData.unreadCounts.user_b = 3;
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const receiverDb = testEnv.authenticatedContext('user_b').firestore();
      await assertSucceeds(
        updateDoc(doc(receiverDb, 'conversations', convData.id), {
          'unreadCounts.user_b': 0,
        })
      );
    });

    it('Participant CANNOT arbitrarily tamper with peer unread count', async () => {
      const convData = validConversation('user_a', 'user_b');
      convData.unreadCounts.user_b = 3;
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const senderDb = testEnv.authenticatedContext('user_a').firestore();
      // user_a tries to reset user_b's unread count without authorization
      await assertFails(
        updateDoc(doc(senderDb, 'conversations', convData.id), {
          'unreadCounts.user_b': 0,
        })
      );
    });

    it('Participant CANNOT alter immutable fields (participantIds, id, createdAt)', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(
        updateDoc(doc(participantDb, 'conversations', convData.id), {
          participantIds: ['user_a', 'user_c'],
        })
      );
      await assertFails(
        updateDoc(doc(participantDb, 'conversations', convData.id), {
          createdAt: 9999999,
        })
      );
    });

    it('Participant can update their own participantDetails', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertSucceeds(
        updateDoc(doc(participantDb, 'conversations', convData.id), {
          'participantDetails.user_a': { displayName: 'Alice Updated', preferredLanguage: 'en' },
        })
      );
    });

    it('Participant CANNOT alter peer participantDetails', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(
        updateDoc(doc(participantDb, 'conversations', convData.id), {
          'participantDetails.user_b': { displayName: 'Hacked Name', preferredLanguage: 'fr' },
        })
      );
    });

    it('Conversation deletion is disabled for all users', async () => {
      const convData = validConversation('user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convData.id), convData);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(deleteDoc(doc(participantDb, 'conversations', convData.id)));
    });
  });

  // ── 4. Messages (/conversations/{conversationId}/messages/{messageId}) ─────
  describe('Messages Security Rules', () => {
    const convId = 'user_a_user_b';
    const convData = {
      id: convId,
      participantIds: ['user_a', 'user_b'],
      participantDetails: {},
      lastMessageContent: '',
      lastMessageSenderId: '',
      lastMessageTimestamp: Date.now(),
      unreadCounts: { user_a: 0, user_b: 0 },
      createdAt: Date.now(),
      updatedAt: Date.now(),
    };

    const validMessage = (msgId, senderId, receiverId) => ({
      messageId: msgId,
      chatId: convId,
      senderId,
      senderName: 'Sender Name',
      receiverId,
      type: 'text',
      originalContent: 'Hello friend',
      originalLanguage: 'en',
      originalDirection: 'ltr',
      status: 'sent',
      timestamp: new Date().toISOString(),
    });

    beforeEach(async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId), convData);
      });
    });

    it('Participant can create message with matching senderId and receiverId', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const msgRef = doc(authedDb, 'conversations', convId, 'messages', 'msg_1');
      await assertSucceeds(setDoc(msgRef, validMessage('msg_1', 'user_a', 'user_b')));
    });

    it('Message creation fails if sender attempts to spoof another senderId', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const msgRef = doc(authedDb, 'conversations', convId, 'messages', 'msg_spoof');
      // authed as user_a, but claims senderId is user_b
      await assertFails(setDoc(msgRef, validMessage('msg_spoof', 'user_b', 'user_a')));
    });

    it('Message creation fails if receiverId is not the other participant', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const msgRef = doc(authedDb, 'conversations', convId, 'messages', 'msg_wrong_recv');
      // receiverId is user_stranger, not user_b
      await assertFails(setDoc(msgRef, validMessage('msg_wrong_recv', 'user_a', 'user_stranger')));
    });

    it('Non-participant cannot create messages in conversation', async () => {
      const authedDb = testEnv.authenticatedContext('user_intruder').firestore();
      const msgRef = doc(authedDb, 'conversations', convId, 'messages', 'msg_intruder');
      await assertFails(setDoc(msgRef, validMessage('msg_intruder', 'user_intruder', 'user_b')));
    });

    it('Participant can read messages, non-participant cannot', async () => {
      const msg = validMessage('msg_1', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_1'), msg);
      });

      const participantDb = testEnv.authenticatedContext('user_b').firestore();
      await assertSucceeds(getDoc(doc(participantDb, 'conversations', convId, 'messages', 'msg_1')));

      const intruderDb = testEnv.authenticatedContext('user_other').firestore();
      await assertFails(getDoc(doc(intruderDb, 'conversations', convId, 'messages', 'msg_1')));
    });

    it('Participant can update translation fields on a message', async () => {
      const msg = validMessage('msg_trans', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_trans'), msg);
      });

      const participantDb = testEnv.authenticatedContext('user_b').firestore();
      await assertSucceeds(
        updateDoc(doc(participantDb, 'conversations', convId, 'messages', 'msg_trans'), {
          translatedContent: 'مرحبا يا صديقي',
          targetLanguage: 'ar',
          targetDirection: 'rtl',
        })
      );
    });

    it('Participant CANNOT modify originalContent, senderId, or timestamp', async () => {
      const msg = validMessage('msg_tamper', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_tamper'), msg);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(
        updateDoc(doc(participantDb, 'conversations', convId, 'messages', 'msg_tamper'), {
          originalContent: 'Altered content',
        })
      );
      await assertFails(
        updateDoc(doc(participantDb, 'conversations', convId, 'messages', 'msg_tamper'), {
          senderId: 'user_b',
        })
      );
    });

    it('Creating a message without a valid parent conversation fails', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const orphanMsgRef = doc(authedDb, 'conversations', 'non_existent_conv', 'messages', 'msg_orphan');
      await assertFails(
        setDoc(orphanMsgRef, {
          messageId: 'msg_orphan',
          chatId: 'non_existent_conv',
          senderId: 'user_a',
          senderName: 'User A',
          receiverId: 'user_b',
          type: 'text',
          originalContent: 'Orphan message',
          originalLanguage: 'en',
          originalDirection: 'ltr',
          status: 'sent',
          timestamp: new Date().toISOString(),
        })
      );
    });

    it('Creating a message with status "sending" is rejected', async () => {
      const authedDb = testEnv.authenticatedContext('user_a').firestore();
      const msgRef = doc(authedDb, 'conversations', convId, 'messages', 'msg_sending');
      await assertFails(
        setDoc(msgRef, {
          ...validMessage('msg_sending', 'user_a', 'user_b'),
          status: 'sending',
        })
      );
    });

    it('Receiver can advance message status sequentially: sent -> delivered -> seen', async () => {
      const msg = validMessage('msg_status_seq', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_status_seq'), msg);
      });

      const receiverDb = testEnv.authenticatedContext('user_b').firestore();
      const msgRef = doc(receiverDb, 'conversations', convId, 'messages', 'msg_status_seq');

      await assertSucceeds(updateDoc(msgRef, { status: 'delivered' }));
      await assertSucceeds(updateDoc(msgRef, { status: 'seen' }));
    });

    it('Receiver CANNOT skip delivered (sent -> seen is rejected)', async () => {
      const msg = validMessage('msg_status_skip', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_status_skip'), msg);
      });

      const receiverDb = testEnv.authenticatedContext('user_b').firestore();
      await assertFails(
        updateDoc(doc(receiverDb, 'conversations', convId, 'messages', 'msg_status_skip'), {
          status: 'seen',
        })
      );
    });

    it('Sender CANNOT advance or modify message status', async () => {
      const msg = validMessage('msg_sender_status', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_sender_status'), msg);
      });

      const senderDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(
        updateDoc(doc(senderDb, 'conversations', convId, 'messages', 'msg_sender_status'), {
          status: 'delivered',
        })
      );
    });

    it('Non-participant CANNOT update message status', async () => {
      const msg = validMessage('msg_intruder_status', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_intruder_status'), msg);
      });

      const intruderDb = testEnv.authenticatedContext('user_intruder').firestore();
      await assertFails(
        updateDoc(doc(intruderDb, 'conversations', convId, 'messages', 'msg_intruder_status'), {
          status: 'delivered',
        })
      );
    });

    it('Status regression (delivered -> sent, seen -> delivered) is rejected', async () => {
      const deliveredMsg = {
        ...validMessage('msg_reg_1', 'user_a', 'user_b'),
        status: 'delivered',
      };
      const seenMsg = {
        ...validMessage('msg_reg_2', 'user_a', 'user_b'),
        status: 'seen',
      };
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const adminDb = context.firestore();
        await setDoc(doc(adminDb, 'conversations', convId, 'messages', 'msg_reg_1'), deliveredMsg);
        await setDoc(doc(adminDb, 'conversations', convId, 'messages', 'msg_reg_2'), seenMsg);
      });

      const receiverDb = testEnv.authenticatedContext('user_b').firestore();
      await assertFails(
        updateDoc(doc(receiverDb, 'conversations', convId, 'messages', 'msg_reg_1'), {
          status: 'sent',
        })
      );
      await assertFails(
        updateDoc(doc(receiverDb, 'conversations', convId, 'messages', 'msg_reg_2'), {
          status: 'delivered',
        })
      );
      await assertFails(
        updateDoc(doc(receiverDb, 'conversations', convId, 'messages', 'msg_reg_2'), {
          status: 'sent',
        })
      );
    });

    it('Receiver CANNOT alter immutable fields or translation fields while updating status', async () => {
      const msg = validMessage('msg_status_tamper', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_status_tamper'), msg);
      });

      const receiverDb = testEnv.authenticatedContext('user_b').firestore();
      const msgRef = doc(receiverDb, 'conversations', convId, 'messages', 'msg_status_tamper');

      await assertFails(
        updateDoc(msgRef, {
          status: 'delivered',
          originalContent: 'Tampered',
        })
      );
      await assertFails(
        updateDoc(msgRef, {
          status: 'delivered',
          translatedContent: 'Combined',
          targetLanguage: 'ur',
          targetDirection: 'rtl',
        })
      );
    });

    it('Message deletion is disabled for everyone', async () => {
      const msg = validMessage('msg_del', 'user_a', 'user_b');
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(doc(context.firestore(), 'conversations', convId, 'messages', 'msg_del'), msg);
      });

      const participantDb = testEnv.authenticatedContext('user_a').firestore();
      await assertFails(deleteDoc(doc(participantDb, 'conversations', convId, 'messages', 'msg_del')));
    });
  });

  // ── 5. Default Catch-All Rule ──────────────────────────────────────────────
  describe('Default Catch-All Rule', () => {
    it('Unspecified root collections are denied', async () => {
      const authedDb = testEnv.authenticatedContext('user_1').firestore();
      const randomDocRef = doc(authedDb, 'admin_settings', 'config');

      await assertFails(getDoc(randomDocRef));
      await assertFails(setDoc(randomDocRef, { key: 'value' }));
    });
  });
});
