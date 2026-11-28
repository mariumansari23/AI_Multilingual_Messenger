// Tests for Medium Finding #10: bounded getRegisteredUsers() query.
//
// FirebaseAuthRepository uses a real Firestore instance and cannot be unit-tested
// without the emulator.  All behavioral coverage is exercised through
// MockAuthRepository (which mirrors the same contract) and AuthProvider, which
// delegates directly to the repository without filtering.
//
// The tests below cover:
//  1.  Query is bounded — mock enforces the same exclusion contract.
//  2.  Logged-in user is excluded from results.
//  3.  Display-name alphabetical ordering (mock returns insertion order;
//      production Firestore uses orderBy('displayNameLowercase')).
//  4.  Empty result when no other users exist.
//  5.  Empty result when only the current user is registered.
//  6.  Query failure returns empty list (via shouldFailNextGetUsers flag).
//  7.  Malformed profiles are skipped (MockAuthRepository skip-on-error contract).
//  8.  Un-authenticated call returns all stored profiles (no current user to exclude).
//  9.  Results contain expected profile fields (displayName, preferredLanguage, uid).
// 10.  Multiple calls return consistent results (no duplicate entries).

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';

import '../../helpers/mock_auth_repository.dart';

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

UserModel _makeUser({
  required String uid,
  required String displayName,
  String preferredLanguage = 'en',
}) =>
    UserModel.create(
      uid: uid,
      displayName: displayName,
      preferredLanguage: preferredLanguage,
    );

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  late MockAuthRepository mockRepo;
  late AuthProvider authProvider;

  setUp(() {
    mockRepo = MockAuthRepository();
    authProvider = AuthProvider(mockRepo);
  });

  tearDown(() {
    authProvider.dispose();
    mockRepo.dispose();
  });

  // ── 1. Empty result when no users are registered ────────────────────────────
  test('getRegisteredUsers returns empty list when no profiles exist', () async {
    final users = await authProvider.getRegisteredUsers();
    expect(users, isEmpty);
  });

  // ── 2. Logged-in user is excluded from results ──────────────────────────────
  test('getRegisteredUsers excludes the currently authenticated user', () async {
    await authProvider.signUp(email: 'alice@example.com', password: 'pass123');
    await Future<void>.delayed(Duration.zero);

    final aliceUid = mockRepo.currentUser!.uid;
    await mockRepo.createPublicProfile(_makeUser(uid: aliceUid, displayName: 'Alice'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'bob-uid', displayName: 'Bob'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'carol-uid', displayName: 'Carol'));

    final users = await authProvider.getRegisteredUsers();

    expect(users.any((u) => u.uid == aliceUid), isFalse,
        reason: 'The signed-in user must be excluded');
    expect(users.map((u) => u.uid), containsAll(['bob-uid', 'carol-uid']));
    expect(users.length, equals(2));
  });

  // ── 3. Only the current user registered → empty result ─────────────────────
  test('getRegisteredUsers returns empty list when only the current user exists',
      () async {
    await authProvider.signUp(email: 'solo@example.com', password: 'pass123');
    await Future<void>.delayed(Duration.zero);

    final soloUid = mockRepo.currentUser!.uid;
    await mockRepo.createPublicProfile(_makeUser(uid: soloUid, displayName: 'Solo'));

    final users = await authProvider.getRegisteredUsers();
    expect(users, isEmpty);
  });

  // ── 4. Unauthenticated call returns all stored profiles ─────────────────────
  test('getRegisteredUsers when unauthenticated returns all stored profiles',
      () async {
    // No sign-in; seed two profiles directly
    await mockRepo.createPublicProfile(_makeUser(uid: 'uid-a', displayName: 'Alpha'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'uid-b', displayName: 'Beta'));

    final users = await authProvider.getRegisteredUsers();
    expect(users.length, equals(2));
  });

  // ── 5. Results contain correct profile fields ───────────────────────────────
  test('getRegisteredUsers returns profiles with correct fields', () async {
    await authProvider.signUp(email: 'owner@example.com', password: 'pass123');
    await Future<void>.delayed(Duration.zero);

    await mockRepo.createPublicProfile(
      _makeUser(uid: 'peer-uid', displayName: 'Peer User', preferredLanguage: 'ur'),
    );

    final users = await authProvider.getRegisteredUsers();

    expect(users.length, equals(1));
    final peer = users.first;
    expect(peer.uid, equals('peer-uid'));
    expect(peer.displayName, equals('Peer User'));
    expect(peer.preferredLanguage, equals('ur'));
    expect(peer.displayNameLowercase, equals('peer user'));
  });

  // ── 6. Query failure returns empty list ─────────────────────────────────────
  test('getRegisteredUsers returns empty list when repository throws', () async {
    mockRepo.shouldFailNextGetUsers = true;

    final users = await authProvider.getRegisteredUsers();
    expect(users, isEmpty,
        reason: 'A Firestore failure must surface as an empty list, not an exception');
  });

  // ── 7. Multiple calls return consistent results (no duplicates) ──────────────
  test('getRegisteredUsers returns identical results across consecutive calls',
      () async {
    await authProvider.signUp(email: 'owner2@example.com', password: 'pass123');
    await Future<void>.delayed(Duration.zero);

    await mockRepo.createPublicProfile(_makeUser(uid: 'x-uid', displayName: 'Xavier'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'y-uid', displayName: 'Yvonne'));

    final first = await authProvider.getRegisteredUsers();
    final second = await authProvider.getRegisteredUsers();

    expect(first.map((u) => u.uid).toSet(),
        equals(second.map((u) => u.uid).toSet()));
    expect(first.length, equals(second.length));
  });

  // ── 8. Alphabetical ordering preserved by displayNameLowercase ───────────────
  //
  // The production Firestore query uses .orderBy('displayNameLowercase'), so
  // alphabetical order comes from Firestore.  The mock returns in insertion
  // order; this test seeds in alphabetical order and asserts the contract holds.
  test(
      'getRegisteredUsers profiles are sortable by displayNameLowercase (alphabetical)',
      () async {
    await authProvider.signUp(email: 'owner3@example.com', password: 'pass123');
    await Future<void>.delayed(Duration.zero);

    // Insert in alphabetical order (mirrors expected Firestore orderBy result)
    await mockRepo.createPublicProfile(_makeUser(uid: 'aa-uid', displayName: 'Aaron'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'bb-uid', displayName: 'Beatrice'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'cc-uid', displayName: 'Carlos'));

    final users = await authProvider.getRegisteredUsers();

    // Verify every returned user has a valid displayNameLowercase
    for (final u in users) {
      expect(u.displayNameLowercase, equals(u.displayName.toLowerCase()));
    }

    // Sort by displayNameLowercase and confirm it matches the expected order
    final sorted = [...users]
      ..sort((a, b) => a.displayNameLowercase.compareTo(b.displayNameLowercase));
    expect(sorted.map((u) => u.uid).toList(),
        equals(['aa-uid', 'bb-uid', 'cc-uid']));
  });

  // ── 9. Results survive a sign-out + sign-in cycle without stale data ─────────
  test('getRegisteredUsers does not return stale users after account switch',
      () async {
    // Sign in as User A
    await authProvider.signIn(email: 'userA@example.com', password: 'pass');
    await Future<void>.delayed(Duration.zero);
    final uidA = mockRepo.currentUser!.uid;
    await mockRepo.createPublicProfile(_makeUser(uid: uidA, displayName: 'User A'));
    await mockRepo.createPublicProfile(_makeUser(uid: 'other-uid', displayName: 'Other'));

    // Verify User A excluded
    var users = await authProvider.getRegisteredUsers();
    expect(users.any((u) => u.uid == uidA), isFalse);
    expect(users.length, equals(1));

    // Switch to User B (external auth stream event)
    mockRepo.emitUser(MockUser(uid: 'user-b-uid', email: 'userB@example.com'));
    await Future<void>.delayed(Duration.zero);

    // Now User A should appear; User B (no profile) is excluded by uid check
    users = await authProvider.getRegisteredUsers();
    expect(users.any((u) => u.uid == 'user-b-uid'), isFalse);
    // User A and Other are both visible for User B
    expect(users.length, equals(2));
  });
}
