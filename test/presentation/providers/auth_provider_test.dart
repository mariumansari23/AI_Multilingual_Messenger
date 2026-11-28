import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/presentation/providers/auth_provider.dart';

import '../../helpers/mock_auth_repository.dart';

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

  // ── 1. Initial state ────────────────────────────────────────────────────────
  test('AuthProvider starts in initial state', () {
    expect(authProvider.state, AuthState.initial);
    expect(authProvider.firebaseUser, isNull);
    expect(authProvider.userProfile, isNull);
    expect(authProvider.errorMessage, isNull);
    expect(authProvider.isAuthenticated, isFalse);
    expect(authProvider.isLoading, isFalse);
  });

  // ── 2. signUp success ───────────────────────────────────────────────────────
  test('signUp success transitions to authenticated state', () async {
    final result = await authProvider.signUp(
      email: 'test@example.com',
      password: 'password123',
    );

    // Allow the stream event to propagate.
    await Future<void>.delayed(Duration.zero);

    expect(result, isTrue);
    expect(authProvider.state, AuthState.authenticated);
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.firebaseUser, isNotNull);
    expect(authProvider.firebaseUser!.email, equals('test@example.com'));
    expect(authProvider.errorMessage, isNull);
  });

  // ── 3. signIn success ───────────────────────────────────────────────────────
  test('signIn success transitions to authenticated state', () async {
    final result = await authProvider.signIn(
      email: 'user@example.com',
      password: 'securepass',
    );

    await Future<void>.delayed(Duration.zero);

    expect(result, isTrue);
    expect(authProvider.state, AuthState.authenticated);
    expect(authProvider.firebaseUser!.email, equals('user@example.com'));
  });

  // ── 4. signOut ──────────────────────────────────────────────────────────────
  test('signOut transitions to unauthenticated state', () async {
    // First sign in.
    await authProvider.signIn(
      email: 'user@example.com',
      password: 'password',
    );
    await Future<void>.delayed(Duration.zero);

    expect(authProvider.isAuthenticated, isTrue);

    await authProvider.signOut();
    await Future<void>.delayed(Duration.zero);

    expect(authProvider.state, AuthState.unauthenticated);
    expect(authProvider.isAuthenticated, isFalse);
    expect(authProvider.firebaseUser, isNull);
  });

  // ── 5. signUp failure ───────────────────────────────────────────────────────
  test('signUp failure sets error state and errorMessage', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'email-already-in-use';

    final result = await authProvider.signUp(
      email: 'taken@example.com',
      password: 'password123',
    );

    expect(result, isFalse);
    expect(authProvider.state, AuthState.error);
    expect(authProvider.errorMessage, isNotNull);
    expect(authProvider.errorMessage, isNotEmpty);
    expect(authProvider.isAuthenticated, isFalse);
  });

  // ── 6. signIn failure ───────────────────────────────────────────────────────
  test('signIn failure sets error state and errorMessage', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'wrong-password';

    final result = await authProvider.signIn(
      email: 'user@example.com',
      password: 'wrongpass',
    );

    expect(result, isFalse);
    expect(authProvider.state, AuthState.error);
    expect(authProvider.errorMessage, isNotNull);
    expect(authProvider.errorMessage, isNotEmpty);
  });

  // ── 7. createUserProfile ─────────────────────────────────────────────────────
  test(
      'createUserProfile creates public and private docs correctly (no email in public)',
      () async {
    // Sign up first so there is a currentUser.
    await authProvider.signUp(
      email: 'alice@example.com',
      password: 'password123',
    );
    await Future<void>.delayed(Duration.zero);

    final uid = mockRepo.currentUser!.uid;

    final success = await authProvider.createUserProfile(
      displayName: 'Alice',
      preferredLanguage: 'en',
    );

    expect(success, isTrue);

    // Inspect stored public profile.
    final profile = mockRepo.storedProfile(uid);
    expect(profile, isNotNull);
    expect(profile!.displayName, equals('Alice'));
    expect(profile.preferredLanguage, equals('en'));
    expect(profile.uid, equals(uid));
    // Confirm public map has no email field.
    final publicMap = profile.toMap();
    expect(publicMap.containsKey('email'), isFalse);

    // Inspect stored private account.
    final account = mockRepo.storedAccount(uid);
    expect(account, isNotNull);
    expect(account!.email, equals('alice@example.com'));

    // AuthProvider should expose the loaded profile.
    expect(authProvider.userProfile, isNotNull);
    expect(authProvider.userProfile!.displayName, equals('Alice'));
  });

  // ── 8. clearError ───────────────────────────────────────────────────────────
  test('clearError resets error', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'wrong-password';

    await authProvider.signIn(email: 'a@b.com', password: 'x');

    expect(authProvider.state, AuthState.error);
    expect(authProvider.errorMessage, isNotNull);

    authProvider.clearError();

    expect(authProvider.errorMessage, isNull);
    // State remains error — clearError only clears the message, not the state,
    // but the message is what drove UI feedback.
  });

  // ── 9. duplicate email signUp ────────────────────────────────────────────────
  test('duplicate email signUp sets emailAlreadyInUse error message', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'email-already-in-use';

    final result = await authProvider.signUp(
      email: 'duplicate@example.com',
      password: 'password123',
    );

    expect(result, isFalse);
    expect(authProvider.state, AuthState.error);
    expect(
      authProvider.errorMessage,
      contains('account with this email already exists'),
    );
  });

  // ── 10. loadUserProfile ──────────────────────────────────────────────────────
  test('loadUserProfile loads profile from repository', () async {
    // Sign up and create profile.
    await authProvider.signUp(
      email: 'bob@example.com',
      password: 'password123',
    );
    await Future<void>.delayed(Duration.zero);

    await authProvider.createUserProfile(
      displayName: 'Bob',
      preferredLanguage: 'fr',
    );

    // Reset the in-memory profile on the provider to simulate re-loading.
    // We do this by calling loadUserProfile which reads from the repository.
    await authProvider.loadUserProfile();

    expect(authProvider.userProfile, isNotNull);
    expect(authProvider.userProfile!.displayName, equals('Bob'));
    expect(authProvider.userProfile!.preferredLanguage, equals('fr'));
  });

  // ── 11. login -> logout -> login with same credentials ───────────────────────
  test('login -> logout -> login with same credentials completes and authenticates',
      () async {
    // 1. Initial login
    final firstLogin = await authProvider.signIn(
      email: 'repeat@example.com',
      password: 'password123',
    );
    expect(firstLogin, isTrue);
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.isLoading, isFalse);

    // 2. Sign out
    await authProvider.signOut();
    expect(authProvider.isAuthenticated, isFalse);
    expect(authProvider.state, equals(AuthState.unauthenticated));
    expect(authProvider.firebaseUser, isNull);
    expect(authProvider.isLoading, isFalse);

    // 3. Re-login with same credentials
    final secondLogin = await authProvider.signIn(
      email: 'repeat@example.com',
      password: 'password123',
    );
    expect(secondLogin, isTrue);
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.state, equals(AuthState.authenticated));
    expect(authProvider.firebaseUser?.email, equals('repeat@example.com'));
    expect(authProvider.isLoading, isFalse);
  });

  // ── 12. signIn prevents duplicate concurrent requests ────────────────────────
  test('signIn ignores secondary concurrent invocation while loading', () async {
    // Start first sign in
    final firstFuture = authProvider.signIn(
      email: 'concurrent@example.com',
      password: 'password123',
    );

    // While loading, attempt second sign in immediately
    final secondResult = await authProvider.signIn(
      email: 'concurrent@example.com',
      password: 'password123',
    );

    expect(secondResult, isFalse); // Rejected because loading
    final firstResult = await firstFuture;
    expect(firstResult, isTrue);
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.isLoading, isFalse);
  });

  // ── 13. signIn failure with invalid credentials clears loading ───────────────
  test('signIn failure with wrong password resets loading and sets error', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'wrong-password';

    final result = await authProvider.signIn(
      email: 'user@example.com',
      password: 'badpassword',
    );

    expect(result, isFalse);
    expect(authProvider.isLoading, isFalse);
    expect(authProvider.state, equals(AuthState.error));
    expect(authProvider.errorMessage, equals('Incorrect email or password.'));
  });

  // ── 14. signIn with nonexistent email sets user-not-found error ──────────────
  test('signIn with nonexistent email resets loading and sets error', () async {
    mockRepo.shouldFailNextAuth = true;
    mockRepo.failureCode = 'user-not-found';

    final result = await authProvider.signIn(
      email: 'notfound@example.com',
      password: 'password123',
    );

    expect(result, isFalse);
    expect(authProvider.isLoading, isFalse);
    expect(authProvider.state, equals(AuthState.error));
    expect(authProvider.errorMessage, equals('No account found with this email.'));
  });

  // ── 15. signIn succeeds even if Firestore profile is missing ────────────────
  test('signIn succeeds gracefully when no Firestore profile exists', () async {
    final result = await authProvider.signIn(
      email: 'noprofile@example.com',
      password: 'password123',
    );

    expect(result, isTrue);
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.isLoading, isFalse);
    expect(authProvider.userProfile, isNull); // Graceful fallback
  });

  // ── 16. updateProfile updates profile fields ────────────────────────────────
  test('updateProfile updates displayName and preferredLanguage', () async {
    await authProvider.signUp(
      email: 'user@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Original Name',
      preferredLanguage: 'en',
    );

    final success = await authProvider.updateProfile(
      displayName: 'Updated Name',
      preferredLanguage: 'ur',
    );

    expect(success, isTrue);
    expect(authProvider.userProfile?.displayName, equals('Updated Name'));
    expect(authProvider.userProfile?.preferredLanguage, equals('ur'));
    expect(mockRepo.storedProfile(authProvider.firebaseUser!.uid)?.displayName,
        equals('Updated Name'));
  });

  // ── 17. uploadAvatar uploads bytes and sets avatarUrl ───────────────────────
  test('uploadAvatar uploads bytes and updates profile avatarUrl', () async {
    await authProvider.signUp(
      email: 'avatar@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Avatar User',
      preferredLanguage: 'en',
    );

    final url = await authProvider.uploadAvatar(Uint8List.fromList([1, 2, 3, 4]));

    expect(url, isNotNull);
    expect(url, contains('avatars/'));
    expect(authProvider.userProfile?.avatarUrl, equals(url));
  });

  // ── 18. unauthenticated updateProfile returns false ─────────────────────────
  test('updateProfile returns false when unauthenticated', () async {
    final success = await authProvider.updateProfile(displayName: 'Test');
    expect(success, isFalse);
    expect(authProvider.errorMessage, equals('No authenticated user found.'));
  });

  // ── 19. unauthenticated uploadAvatar returns null ───────────────────────────
  test('uploadAvatar returns null when unauthenticated', () async {
    final url = await authProvider.uploadAvatar(Uint8List.fromList([1, 2]));
    expect(url, isNull);
    expect(authProvider.errorMessage, equals('No authenticated user found.'));
  });

  // ── 20. uploadAvatar rejects empty bytes ────────────────────────────────────
  test('uploadAvatar returns null for empty bytes', () async {
    await authProvider.signUp(
      email: 'empty@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Empty Bytes User',
      preferredLanguage: 'en',
    );

    final url = await authProvider.uploadAvatar(Uint8List(0));

    expect(url, isNull);
    expect(authProvider.errorMessage, equals('Selected image is empty. Please try again.'));
  });

  // ── 21. uploadAvatar rejects oversized image ─────────────────────────────────
  test('uploadAvatar returns null for image over 5 MB', () async {
    await authProvider.signUp(
      email: 'big@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Big Image User',
      preferredLanguage: 'en',
    );

    // 5 MB + 1 byte → exceeds the limit
    final oversized = Uint8List(5 * 1024 * 1024 + 1);
    final url = await authProvider.uploadAvatar(oversized);

    expect(url, isNull);
    expect(authProvider.errorMessage,
        equals('Image too large. Please select an image under 5 MB.'));
  });

  // ── 22. uploadAvatar handles CloudinaryException ───────────────────────────
  test('uploadAvatar surfaces error when Cloudinary upload fails', () async {
    await authProvider.signUp(
      email: 'cloudinary@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Cloudinary User',
      preferredLanguage: 'en',
    );

    mockRepo.shouldFailNextUpload = true;
    mockRepo.uploadFailureMessage = 'Upload preset invalid';

    final url = await authProvider.uploadAvatar(Uint8List.fromList([1, 2, 3]));

    expect(url, isNull);
    expect(authProvider.state, equals(AuthState.error));
    expect(authProvider.errorMessage,
        equals('Upload failed: Upload preset invalid'));
  });

  // ── 23. uploadAvatar handles unexpected exception ───────────────────────────
  test('uploadAvatar surfaces friendly error for unexpected exceptions', () async {
    await authProvider.signUp(
      email: 'unexpected@example.com',
      password: 'password123',
    );
    await authProvider.createUserProfile(
      displayName: 'Unexpected User',
      preferredLanguage: 'en',
    );

    mockRepo.shouldFailNextUpload = true;
    mockRepo.uploadFailureMessage = 'Network unreachable';

    final url = await authProvider.uploadAvatar(Uint8List.fromList([1, 2, 3]));

    expect(url, isNull);
    expect(authProvider.state, equals(AuthState.error));
    expect(authProvider.errorMessage,
        contains('Upload failed'));
  });

  // ── 24. Auth stream subscription lifecycle & dispose ────────────────────────
  test('AuthProvider cancels auth subscription on dispose without leaks', () async {
    final localRepo = MockAuthRepository();
    final localProvider = AuthProvider(localRepo);

    expect(localProvider.state, equals(AuthState.initial));
    localProvider.dispose();

    // Emitting on the repo stream after disposal should not throw or notify
    localRepo.emitUser(MockUser(uid: 'post_dispose_uid', email: 'p@test.com'));
    await Future<void>.delayed(Duration.zero);

    // No exception thrown, provider remains disposed
    localRepo.dispose();
  });

  // ── 25. Account switching clears stale user profile ─────────────────────────
  test('Account switching clears previous user profile and prevents stale data', () async {
    // 1. Sign in as User A
    await authProvider.signIn(email: 'userA@test.com', password: 'password123');
    await authProvider.createUserProfile(displayName: 'User A', preferredLanguage: 'en');
    expect(authProvider.userProfile?.displayName, equals('User A'));

    // 2. Stream emits User B (account switched externally)
    mockRepo.emitUser(MockUser(uid: 'user_b_uid', email: 'userB@test.com'));
    await Future<void>.delayed(Duration.zero);

    // Stale profile of User A must NOT be retained for User B
    expect(authProvider.firebaseUser?.uid, equals('user_b_uid'));
    expect(authProvider.userProfile, isNull);
  });

  // ── 26. Stream emission of null clears profile even when not loading ────────
  test('Stream emission of null clears userProfile even when idle', () async {
    await authProvider.signIn(email: 'active@test.com', password: 'password123');
    await authProvider.createUserProfile(displayName: 'Active', preferredLanguage: 'en');
    expect(authProvider.userProfile, isNotNull);

    // External logout
    mockRepo.emitUser(null);
    await Future<void>.delayed(Duration.zero);

    expect(authProvider.state, equals(AuthState.unauthenticated));
    expect(authProvider.firebaseUser, isNull);
    expect(authProvider.userProfile, isNull);
  });

  // ── 27. Failed signOut preserves authenticated state consistency ────────────
  test('Failed signOut preserves authenticated state and exposes error message', () async {
    await authProvider.signIn(email: 'keep@test.com', password: 'password123');
    expect(authProvider.isAuthenticated, isTrue);

    // Force sign-out failure
    mockRepo.shouldFailSignOut = true;
    await authProvider.signOut();

    // Since Firebase session is still active, state must NOT be unauthenticated
    expect(authProvider.isAuthenticated, isTrue);
    expect(authProvider.state, equals(AuthState.authenticated));
    expect(authProvider.firebaseUser, isNotNull);
    expect(authProvider.errorMessage, equals('Failed to sign out. Please try again.'));
  });

  // ── 28. Concurrent operations are rejected while loading ────────────────────
  test('Concurrent mutating operations return failure while loading', () async {
    // Start long-running sign-in
    final future = authProvider.signIn(email: 'first@test.com', password: 'password123');
    expect(authProvider.isLoading, isTrue);

    // Concurrent signUp
    final signUpResult = await authProvider.signUp(email: 'second@test.com', password: 'password123');
    expect(signUpResult, isFalse);

    // Concurrent createUserProfile
    final createResult = await authProvider.createUserProfile(displayName: 'Test', preferredLanguage: 'en');
    expect(createResult, isFalse);

    // Concurrent updateProfile
    final updateResult = await authProvider.updateProfile(displayName: 'Test');
    expect(updateResult, isFalse);

    // Concurrent uploadAvatar
    final uploadResult = await authProvider.uploadAvatar(Uint8List.fromList([1, 2]));
    expect(uploadResult, isNull);

    await future;
    expect(authProvider.isLoading, isFalse);
  });

  // ── 29. clearError restores state to authenticated when signed in ───────────
  test('clearError restores state to authenticated when user is signed in', () async {
    await authProvider.signIn(email: 'logged@test.com', password: 'password123');
    await authProvider.createUserProfile(displayName: 'Logged User', preferredLanguage: 'en');
    expect(authProvider.state, equals(AuthState.authenticated));

    // Cause an error on avatar upload
    mockRepo.shouldFailNextUpload = true;
    await authProvider.uploadAvatar(Uint8List.fromList([1, 2, 3]));
    expect(authProvider.state, equals(AuthState.error));
    expect(authProvider.errorMessage, isNotNull);

    // Clear error
    authProvider.clearError();
    expect(authProvider.errorMessage, isNull);
    expect(authProvider.state, equals(AuthState.authenticated));
    expect(authProvider.isAuthenticated, isTrue);
  });

  // ── 30. createUserProfile validates display name length ─────────────────────
  test('createUserProfile rejects display name under 2 or over 50 characters', () async {
    await authProvider.signUp(email: 'bounds@test.com', password: 'password123');

    // Too short (1 char)
    final shortResult = await authProvider.createUserProfile(displayName: 'A', preferredLanguage: 'en');
    expect(shortResult, isFalse);
    expect(authProvider.errorMessage, contains('between 2 and 50 characters'));

    // Too long (51 chars)
    final longName = 'A' * 51;
    final longResult = await authProvider.createUserProfile(displayName: longName, preferredLanguage: 'en');
    expect(longResult, isFalse);
    expect(authProvider.errorMessage, contains('between 2 and 50 characters'));
  });

  // ── 31. getRegisteredUsers — bounded query contract (Medium Finding #10) ─────
  group('getRegisteredUsers bounded query (Medium #10)', () {
    test('returns empty list when no profiles exist', () async {
      final users = await authProvider.getRegisteredUsers();
      expect(users, isEmpty);
    });

    test('excludes the signed-in user from results', () async {
      await authProvider.signUp(email: 'owner@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      final ownerUid = mockRepo.currentUser!.uid;
      await mockRepo.createPublicProfile(
        UserModel.create(uid: ownerUid, displayName: 'Owner', preferredLanguage: 'en'),
      );
      await mockRepo.createPublicProfile(
        UserModel.create(uid: 'peer-uid', displayName: 'Peer', preferredLanguage: 'fr'),
      );

      final users = await authProvider.getRegisteredUsers();

      expect(users.any((u) => u.uid == ownerUid), isFalse);
      expect(users.length, equals(1));
      expect(users.first.uid, equals('peer-uid'));
    });

    test('returns empty list when only the current user is registered', () async {
      await authProvider.signUp(email: 'solo@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      final soloUid = mockRepo.currentUser!.uid;
      await mockRepo.createPublicProfile(
        UserModel.create(uid: soloUid, displayName: 'Solo', preferredLanguage: 'en'),
      );

      final users = await authProvider.getRegisteredUsers();
      expect(users, isEmpty);
    });

    test('returns empty list when repository throws (failure safety)', () async {
      mockRepo.shouldFailNextGetUsers = true;

      final users = await authProvider.getRegisteredUsers();
      expect(users, isEmpty);
    });

    test('preserves profile fields: displayName, preferredLanguage, uid', () async {
      await authProvider.signUp(email: 'host@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await mockRepo.createPublicProfile(
        UserModel.create(uid: 'z-uid', displayName: 'Zara', preferredLanguage: 'ur'),
      );

      final users = await authProvider.getRegisteredUsers();
      expect(users.length, equals(1));
      expect(users.first.uid, equals('z-uid'));
      expect(users.first.displayName, equals('Zara'));
      expect(users.first.preferredLanguage, equals('ur'));
      expect(users.first.displayNameLowercase, equals('zara'));
    });
  });

  // ── Finding #13: profile version guard & avatar normalization ───────────────

  group('Finding #13 — ProfileVersion guard and avatar management', () {
    Future<void> signInWithProfile({
      required String email,
      required String displayName,
      required String preferredLanguage,
      String? avatarUrl,
    }) async {
      await authProvider.signUp(email: email, password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await authProvider.createUserProfile(
        displayName: displayName,
        preferredLanguage: preferredLanguage,
      );
      if (avatarUrl != null) {
        final updated = authProvider.userProfile!.copyWith(avatarUrl: avatarUrl);
        await mockRepo.updatePublicProfile(updated);
        await authProvider.loadUserProfile();
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('loadUserProfile stale result is ignored when updateProfile has already written newer data',
        () async {
      // Arrange: sign in and create profile
      await authProvider.signUp(email: 'stale@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await authProvider.createUserProfile(
        displayName: 'Original Name',
        preferredLanguage: 'en',
      );
      expect(authProvider.userProfile?.displayName, equals('Original Name'));

      // Store the stale profile in mock (what a slow Firestore fetch would return)
      final uid = mockRepo.currentUser!.uid;
      await mockRepo.createPublicProfile(
        UserModel.create(uid: uid, displayName: 'Stale Name from Slow Fetch', preferredLanguage: 'en'),
      );

      // Block getPublicProfile until we explicitly complete it
      final completer = mockRepo.blockNextGetPublicProfile();

      // Start a slow loadUserProfile — it blocks on the completer
      final loadFuture = authProvider.loadUserProfile();

      // While load is blocked, update the profile to bump _profileVersion
      await authProvider.updateProfile(displayName: 'New Name from Update');
      expect(authProvider.userProfile?.displayName, equals('New Name from Update'));

      // Now unblock the slow fetch — it will find _profileVersion != versionAtStart
      completer.complete();
      await loadFuture;
      await Future<void>.delayed(Duration.zero);

      // The stale load should NOT overwrite the newer updateProfile result
      expect(authProvider.userProfile?.displayName, equals('New Name from Update'));
    });

    test('updateProfile with clearAvatar=true sets avatarUrl to null', () async {
      await signInWithProfile(
        email: 'avatar_clear@example.com',
        displayName: 'Avatar User',
        preferredLanguage: 'en',
        avatarUrl: 'https://example.com/avatar.png',
      );
      expect(authProvider.userProfile?.avatarUrl, equals('https://example.com/avatar.png'));

      final success = await authProvider.updateProfile(clearAvatar: true);
      await Future<void>.delayed(Duration.zero);

      expect(success, isTrue);
      expect(authProvider.userProfile?.avatarUrl, isNull);
    });

    test('updateProfile with avatarUrl empty string normalizes to null (clearAvatar)', () async {
      await signInWithProfile(
        email: 'avatar_empty@example.com',
        displayName: 'Empty Avatar User',
        preferredLanguage: 'en',
        avatarUrl: 'https://example.com/avatar.png',
      );
      expect(authProvider.userProfile?.avatarUrl, isNotNull);

      final success = await authProvider.updateProfile(avatarUrl: '');
      await Future<void>.delayed(Duration.zero);

      expect(success, isTrue);
      expect(authProvider.userProfile?.avatarUrl, isNull);
    });

    test('updateProfile with valid avatarUrl updates the URL', () async {
      await authProvider.signUp(email: 'newavatar@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await authProvider.createUserProfile(
        displayName: 'No Avatar User',
        preferredLanguage: 'en',
      );
      expect(authProvider.userProfile?.avatarUrl, isNull);

      const newUrl = 'https://res.cloudinary.com/test/image/upload/v1/avatar.jpg';
      final success = await authProvider.updateProfile(avatarUrl: newUrl);
      await Future<void>.delayed(Duration.zero);

      expect(success, isTrue);
      expect(authProvider.userProfile?.avatarUrl, equals(newUrl));
    });

    test('updateProfile returns false and sets error when repository throws', () async {
      await authProvider.signUp(email: 'fail_update@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await authProvider.createUserProfile(
        displayName: 'Fail User',
        preferredLanguage: 'en',
      );

      mockRepo.shouldFailNextUpdateProfile = true;
      final success = await authProvider.updateProfile(displayName: 'New Name');
      await Future<void>.delayed(Duration.zero);

      expect(success, isFalse);
      expect(authProvider.errorMessage, isNotNull);
      // Name should NOT have changed
      expect(authProvider.userProfile?.displayName, equals('Fail User'));
    });

    test('_onAuthStateChanged sign-out increments profileVersion (stale load is blocked)', () async {
      await authProvider.signUp(email: 'signout_guard@example.com', password: 'password123');
      await Future<void>.delayed(Duration.zero);
      await authProvider.createUserProfile(
        displayName: 'Sign Out Guard User',
        preferredLanguage: 'en',
      );

      // Sign out — _profileVersion is bumped, _userProfile = null
      await authProvider.signOut();
      await Future<void>.delayed(Duration.zero);

      expect(authProvider.userProfile, isNull);
      expect(authProvider.state, equals(AuthState.unauthenticated));
    });
  });
}
