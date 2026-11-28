import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/conversation_model.dart';

void main() {
  final testTime = DateTime(2026, 11, 14, 12, 0);

  group('ConversationModel canonical ID and helpers', () {
    test('getCanonicalId deterministically orders participant UIDs', () {
      final id1 = ConversationModel.getCanonicalId('user_alice', 'user_bob');
      final id2 = ConversationModel.getCanonicalId('user_bob', 'user_alice');

      expect(id1, equals('user_alice_user_bob'));
      expect(id2, equals('user_alice_user_bob'));
      expect(id1, equals(id2));
    });

    test('ConversationModel.create initializes participantIds, unreadCounts, and details', () {
      final conv = ConversationModel.create(
        currentUserId: 'user_bob',
        peerUserId: 'user_alice',
        currentUserDetails: {
          'displayName': 'Bob',
          'preferredLanguage': 'en',
        },
        peerUserDetails: {
          'displayName': 'Alice',
          'preferredLanguage': 'ur',
        },
        lastMessageContent: 'Hello Alice',
        lastMessageSenderId: 'user_bob',
        timestamp: testTime,
      );

      expect(conv.id, equals('user_alice_user_bob'));
      expect(conv.participantIds, equals(['user_alice', 'user_bob']));
      expect(conv.lastMessageContent, equals('Hello Alice'));
      expect(conv.lastMessageSenderId, equals('user_bob'));

      // Peer retrieval helpers from Bob's perspective
      expect(conv.getPeerId('user_bob'), equals('user_alice'));
      expect(conv.getPeerDisplayName('user_bob'), equals('Alice'));
      expect(conv.getPeerPreferredLanguage('user_bob'), equals('ur'));
      expect(conv.getUnreadCount('user_bob'), equals(0));

      // Peer retrieval helpers from Alice's perspective
      expect(conv.getPeerId('user_alice'), equals('user_bob'));
      expect(conv.getPeerDisplayName('user_alice'), equals('Bob'));
      expect(conv.getPeerPreferredLanguage('user_alice'), equals('en'));
    });

    test('toMap and fromMap roundtrip preserves all fields including lastMessageId', () {
      final original = ConversationModel(
        id: 'user_a_user_b',
        participantIds: ['user_a', 'user_b'],
        participantDetails: {
          'user_a': {'displayName': 'A', 'preferredLanguage': 'en'},
          'user_b': {'displayName': 'B', 'preferredLanguage': 'ar'},
        },
        lastMessageContent: 'Salam',
        lastMessageSenderId: 'user_b',
        lastMessageId: 'msg_test_123',
        lastMessageTimestamp: testTime,
        unreadCounts: {'user_a': 2, 'user_b': 0},
        createdAt: testTime,
        updatedAt: testTime,
      );

      final map = original.toMap();
      expect(map['id'], equals('user_a_user_b'));
      expect(map['lastMessageContent'], equals('Salam'));
      expect(map['lastMessageId'], equals('msg_test_123'));

      final reconstructed = ConversationModel.fromMap(map, id: 'user_a_user_b');
      expect(reconstructed.id, equals(original.id));
      expect(reconstructed.participantIds, equals(original.participantIds));
      expect(reconstructed.lastMessageContent, equals(original.lastMessageContent));
      expect(reconstructed.lastMessageSenderId, equals(original.lastMessageSenderId));
      expect(reconstructed.lastMessageId, equals('msg_test_123'));
      expect(reconstructed.unreadCounts['user_a'], equals(2));
      expect(reconstructed.unreadCounts['user_b'], equals(0));
      expect(reconstructed.getPeerDisplayName('user_a'), equals('B'));
    });

    test('fromMap safely handles backward-compatible documents without lastMessageId', () {
      final mapWithoutLastMsgId = {
        'id': 'user_a_user_b',
        'participantIds': ['user_a', 'user_b'],
        'participantDetails': {},
        'lastMessageContent': 'Legacy snippet',
        'lastMessageSenderId': 'user_a',
        'lastMessageTimestamp': testTime.millisecondsSinceEpoch,
        'unreadCounts': {'user_a': 0, 'user_b': 0},
        'createdAt': testTime.millisecondsSinceEpoch,
        'updatedAt': testTime.millisecondsSinceEpoch,
      };

      final reconstructed = ConversationModel.fromMap(mapWithoutLastMsgId, id: 'user_a_user_b');
      expect(reconstructed.lastMessageId, isNull);
      expect(reconstructed.toMap().containsKey('lastMessageId'), isFalse);
    });

    test('copyWith updates specified fields only', () {
      final conv = ConversationModel.create(
        currentUserId: 'u1',
        peerUserId: 'u2',
        currentUserDetails: {'displayName': 'User 1'},
        peerUserDetails: {'displayName': 'User 2'},
        lastMessageId: 'msg_orig',
      );

      final updated = conv.copyWith(
        lastMessageContent: 'New latest message',
        lastMessageId: 'msg_new',
        unreadCounts: {'u1': 0, 'u2': 1},
      );

      expect(updated.id, equals(conv.id));
      expect(updated.lastMessageContent, equals('New latest message'));
      expect(updated.lastMessageId, equals('msg_new'));
      expect(updated.unreadCounts['u2'], equals(1));
    });
  });

  group('ConversationModel malformed data resilience (Finding #14)', () {
    test('fromMap handles malformed participantIds, participantDetails, and unreadCounts', () {
      final malformed = <String, dynamic>{
        'id': '',
        'participantIds': ['u1', null, '', {'bad': 1}, '  u2  '],
        'participantDetails': {
          'u1': {'displayName': 123, 'avatarUrl': false, 'preferredLanguage': 45},
          'u2': 'not-a-map',
          'u3': null,
        },
        'lastMessageContent': 999,
        'lastMessageSenderId': ['not-a-string'],
        'lastMessageId': 12345,
        'lastMessageTimestamp': 'not-a-date',
        'unreadCounts': {
          'u1': '3',
          'u2': 'invalid',
          'u3': -5,
          'u4': null,
          'u5': 2.0,
        },
        'createdAt': null,
        'updatedAt': double.infinity,
      };

      final conv = ConversationModel.fromMap(malformed, id: 'u1_u2');
      expect(conv.id, equals('u1_u2'));
      expect(conv.participantIds, equals(['u1', 'u2']));
      expect(conv.participantDetails.keys, equals(['u1']));
      expect(conv.lastMessageContent, equals(''));
      expect(conv.lastMessageSenderId, equals(''));
      expect(conv.lastMessageId, isNull);
      expect(conv.unreadCounts['u1'], equals(3));
      expect(conv.unreadCounts['u2'], equals(0));
      expect(conv.unreadCounts['u3'], equals(0));
      expect(conv.unreadCounts['u4'], equals(0));
      expect(conv.unreadCounts['u5'], equals(2));

      // Peer helpers must not throw on malformed nested details
      expect(conv.getPeerDisplayName('u2'), equals('User'));
      expect(conv.getPeerAvatarUrl('u2'), isNull);
      expect(conv.getPeerPreferredLanguage('u2'), equals('en'));
    });

    test('fromMap handles non-collection types for participantIds, participantDetails, and unreadCounts', () {
      final malformed = <String, dynamic>{
        'participantIds': 'not-a-list',
        'participantDetails': ['not-a-map'],
        'unreadCounts': 42,
      };

      final conv = ConversationModel.fromMap(malformed, id: 'conv_safe');
      expect(conv.id, equals('conv_safe'));
      expect(conv.participantIds, isEmpty);
      expect(conv.participantDetails, isEmpty);
      expect(conv.unreadCounts, isEmpty);
    });
  });
}
