import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/user_model.dart';

void main() {
  final testTime = DateTime(2026, 11, 14, 10, 0);

  group('UserModel creation and normalization', () {
    test('UserModel.create derives displayNameLowercase and defaults', () {
      final user = UserModel.create(
        uid: 'user_123',
        displayName: '  Fatima Zahra  ',
        preferredLanguage: 'UR',
      );

      expect(user.uid, equals('user_123'));
      expect(user.displayName, equals('Fatima Zahra'));
      expect(user.displayNameLowercase, equals('fatima zahra'));
      expect(user.preferredLanguage, equals('ur'));
      expect(user.isOnline, isFalse);
      expect(user.avatarUrl, isNull);
    });

    test('serialization toMap and fromMap roundtrip preserves all fields', () {
      final original = UserModel(
        uid: 'user_abc',
        displayName: 'Ahmed Ali',
        displayNameLowercase: 'ahmed ali',
        preferredLanguage: 'ar',
        avatarUrl: 'https://example.com/avatar.png',
        isOnline: true,
        lastSeen: testTime,
        createdAt: testTime,
        updatedAt: testTime,
      );

      final map = original.toMap();
      expect(map['uid'], equals('user_abc'));
      expect(map['displayName'], equals('Ahmed Ali'));
      expect(map['displayNameLowercase'], equals('ahmed ali'));
      expect(map['preferredLanguage'], equals('ar'));
      expect(map['avatarUrl'], equals('https://example.com/avatar.png'));
      expect(map['isOnline'], isTrue);

      final reconstructed = UserModel.fromMap(map, uid: 'user_abc');
      expect(reconstructed.uid, equals(original.uid));
      expect(reconstructed.displayName, equals(original.displayName));
      expect(reconstructed.displayNameLowercase, equals(original.displayNameLowercase));
      expect(reconstructed.preferredLanguage, equals(original.preferredLanguage));
      expect(reconstructed.avatarUrl, equals(original.avatarUrl));
      expect(reconstructed.isOnline, equals(original.isOnline));
      expect(reconstructed.lastSeen.millisecondsSinceEpoch, equals(testTime.millisecondsSinceEpoch));
    });

    test('fromMap provides safe fallbacks for missing values', () {
      final emptyMap = <String, dynamic>{};
      final fallback = UserModel.fromMap(emptyMap, uid: 'fallback_uid');

      expect(fallback.uid, equals('fallback_uid'));
      expect(fallback.displayName, equals('User'));
      expect(fallback.displayNameLowercase, equals('user'));
      expect(fallback.preferredLanguage, equals('en'));
      expect(fallback.isOnline, isFalse);
      expect(fallback.avatarUrl, isNull);
    });

    test('copyWith updates specified fields only and recalculates lowercase name', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Sara',
        preferredLanguage: 'en',
      );

      final updated = user.copyWith(
        displayName: 'Sara Khan',
        preferredLanguage: 'ur',
        isOnline: true,
      );

      expect(updated.uid, equals('u1'));
      expect(updated.displayName, equals('Sara Khan'));
      expect(updated.displayNameLowercase, equals('sara khan'));
      expect(updated.preferredLanguage, equals('ur'));
      expect(updated.isOnline, isTrue);
    });

    test('equality and hashCode support structural value comparison', () {
      final user1 = UserModel.create(
        uid: 'same_uid',
        displayName: 'Zaid',
        preferredLanguage: 'ar',
      );
      final user2 = UserModel.create(
        uid: 'same_uid',
        displayName: 'Zaid',
        preferredLanguage: 'ar',
      );

      expect(user1, equals(user2));
      expect(user1.hashCode, equals(user2.hashCode));
    });
  });

  // ── Finding #13: avatar normalization ───────────────────────────────────────

  group('UserModel avatar URL normalization (Finding #13)', () {
    test('UserModel.create with empty string avatarUrl stores null', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
        avatarUrl: '',
      );
      expect(user.avatarUrl, isNull);
    });

    test('UserModel.create with whitespace-only avatarUrl stores null', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
        avatarUrl: '   ',
      );
      expect(user.avatarUrl, isNull);
    });

    test('UserModel.fromMap with empty string avatarUrl stores null', () {
      final map = <String, dynamic>{
        'displayName': 'Ali',
        'preferredLanguage': 'en',
        'avatarUrl': '',
        'isOnline': false,
        'lastSeen': 0,
        'createdAt': 0,
        'updatedAt': 0,
      };
      final user = UserModel.fromMap(map, uid: 'u1');
      expect(user.avatarUrl, isNull);
    });

    test('UserModel.fromMap with whitespace avatarUrl stores null', () {
      final map = <String, dynamic>{
        'displayName': 'Ali',
        'preferredLanguage': 'en',
        'avatarUrl': '   ',
        'isOnline': false,
        'lastSeen': 0,
        'createdAt': 0,
        'updatedAt': 0,
      };
      final user = UserModel.fromMap(map, uid: 'u1');
      expect(user.avatarUrl, isNull);
    });

    test('UserModel.copyWith(clearAvatarUrl: true) removes existing avatarUrl', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
        avatarUrl: 'https://example.com/avatar.png',
      );
      expect(user.avatarUrl, isNotNull);

      final cleared = user.copyWith(clearAvatarUrl: true);
      expect(cleared.avatarUrl, isNull);
    });

    test('UserModel.copyWith(avatarUrl: empty string) normalizes to null', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
        avatarUrl: 'https://example.com/avatar.png',
      );
      final updated = user.copyWith(avatarUrl: '');
      expect(updated.avatarUrl, isNull);
    });

    test('UserModel.copyWith(avatarUrl: null) preserves existing avatarUrl', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
        avatarUrl: 'https://example.com/avatar.png',
      );
      final preserved = user.copyWith(displayName: 'Ali Updated');
      expect(preserved.avatarUrl, equals('https://example.com/avatar.png'));
    });

    test('UserModel.copyWith with valid avatarUrl preserves the URL', () {
      final user = UserModel.create(
        uid: 'u1',
        displayName: 'Ali',
        preferredLanguage: 'en',
      );
      const newUrl = 'https://res.cloudinary.com/test/image/upload/v1/avatar.jpg';
      final updated = user.copyWith(avatarUrl: newUrl);
      expect(updated.avatarUrl, equals(newUrl));
    });
  });

  // ── Finding #14: malformed data resilience ──────────────────────────────────

  group('UserModel malformed data resilience (Finding #14)', () {
    test('fromMap handles unexpected field types without throwing', () {
      final malformed = <String, dynamic>{
        'uid': 12345,
        'displayName': ['not', 'a', 'string'],
        'displayNameLowercase': {'bad': true},
        'preferredLanguage': 99,
        'avatarUrl': 42,
        'isOnline': 'not_a_bool',
        'lastSeen': {'invalid': 'timestamp'},
        'createdAt': 'not-an-iso-date',
        'updatedAt': 999999999999999999, // out-of-range epoch ms
      };

      final user = UserModel.fromMap(malformed, uid: 'fallback_u1');
      expect(user.uid, equals('fallback_u1'));
      expect(user.displayName, equals('User'));
      expect(user.displayNameLowercase, equals('user'));
      expect(user.preferredLanguage, equals('en'));
      expect(user.avatarUrl, isNull);
      expect(user.isOnline, isFalse);
      expect(user.lastSeen, isA<DateTime>());
      expect(user.createdAt, isA<DateTime>());
      expect(user.updatedAt, isA<DateTime>());
    });

    test('fromMap falls back when uid or displayName are empty/whitespace', () {
      final map = <String, dynamic>{
        'uid': '   ',
        'displayName': '   ',
        'displayNameLowercase': '',
        'preferredLanguage': '   ',
      };

      final user = UserModel.fromMap(map, uid: 'doc_uid');
      expect(user.uid, equals('doc_uid'));
      expect(user.displayName, equals('User'));
      expect(user.displayNameLowercase, equals('user'));
      expect(user.preferredLanguage, equals('en'));
    });

    test('fromMap parses ISO timestamp strings and finite double epoch ms', () {
      final map = <String, dynamic>{
        'displayName': 'Nadia',
        'preferredLanguage': 'UR',
        'lastSeen': '2026-11-14T10:00:00.000Z',
        'createdAt': 1700000000000.0,
        'updatedAt': double.nan,
      };

      final user = UserModel.fromMap(map, uid: 'u_nadia');
      expect(user.preferredLanguage, equals('ur'));
      expect(user.lastSeen.year, equals(2026));
      expect(user.createdAt.millisecondsSinceEpoch, equals(1700000000000));
      expect(user.updatedAt, isA<DateTime>());
    });
  });
}
