import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/user_account_model.dart';

void main() {
  final testTime = DateTime(2026, 11, 14, 11, 0);

  group('UserAccountModel creation and serialization', () {
    test('UserAccountModel.create normalizes email', () {
      final account = UserAccountModel.create(
        uid: 'user_xyz',
        email: '  User@Example.COM  ',
      );

      expect(account.uid, equals('user_xyz'));
      expect(account.email, equals('user@example.com'));
    });

    test('toMap and fromMap roundtrip preserves all fields', () {
      final original = UserAccountModel(
        uid: 'user_xyz',
        email: 'user@example.com',
        createdAt: testTime,
        updatedAt: testTime,
      );

      final map = original.toMap();
      expect(map['uid'], equals('user_xyz'));
      expect(map['email'], equals('user@example.com'));

      final reconstructed = UserAccountModel.fromMap(map, uid: 'user_xyz');
      expect(reconstructed.uid, equals(original.uid));
      expect(reconstructed.email, equals(original.email));
      expect(reconstructed.createdAt.millisecondsSinceEpoch, equals(testTime.millisecondsSinceEpoch));
    });

    test('copyWith updates specified fields only', () {
      final account = UserAccountModel.create(
        uid: 'acc1',
        email: 'first@test.com',
      );

      final updated = account.copyWith(email: 'second@test.com');
      expect(updated.uid, equals('acc1'));
      expect(updated.email, equals('second@test.com'));
    });

    test('equality and hashCode compare structural identity', () {
      final a1 = UserAccountModel.create(uid: 'u', email: 'test@mail.com');
      final a2 = UserAccountModel.create(uid: 'u', email: 'test@mail.com');
      expect(a1, equals(a2));
      expect(a1.hashCode, equals(a2.hashCode));
    });

    test('fromMap handles missing, null, and malformed field types safely', () {
      final malformed = <String, dynamic>{
        'uid': 404,
        'email': {'unexpected': 'map'},
        'createdAt': 'invalid-date',
        'updatedAt': -99999999999999999,
      };

      final account = UserAccountModel.fromMap(malformed, uid: 'acc_fallback');
      expect(account.uid, equals('acc_fallback'));
      expect(account.email, equals(''));
      expect(account.createdAt, isA<DateTime>());
      expect(account.updatedAt, isA<DateTime>());
    });
  });
}
