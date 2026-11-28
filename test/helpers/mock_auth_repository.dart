import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:ai_multilingual_messenger/data/models/user_account_model.dart';
import 'package:ai_multilingual_messenger/data/models/user_model.dart';
import 'package:ai_multilingual_messenger/data/repositories/auth_repository.dart';
import 'package:ai_multilingual_messenger/data/services/cloudinary_service.dart';

// ── Mock Firebase User ────────────────────────────────────────────────────────

/// Minimal [User] stub that returns real values for [uid] and [email], and
/// uses [noSuchMethod] to silently satisfy every other abstract member.
class MockUser implements User {
  MockUser({required this.uid, this.email});

  @override
  final String uid;

  @override
  final String? email;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

// ── Mock UserCredential ───────────────────────────────────────────────────────

/// Minimal [UserCredential] stub.
class MockUserCredential implements UserCredential {
  MockUserCredential(this.user);

  @override
  final User user;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

// ── In-memory mock repository ─────────────────────────────────────────────────

/// In-memory implementation of [IAuthRepository] for unit tests.
///
/// Supports forcing the next auth call to fail via [shouldFailNextAuth] and
/// [failureCode], enabling thorough error-path coverage without touching Firebase.
class MockAuthRepository implements IAuthRepository {
  final StreamController<User?> _controller =
      StreamController<User?>.broadcast();

  User? _currentUser;
  final Map<String, UserModel> _profiles = {};
  final Map<String, UserAccountModel> _accounts = {};

  /// Set to true to make the next [signUp] or [signIn] throw a
  /// [FirebaseAuthException].
  bool shouldFailNextAuth = false;

  /// The [FirebaseAuthException.code] used when [shouldFailNextAuth] is true.
  String? failureCode;

  /// Set to true to make the next [uploadAvatar] call throw a [CloudinaryException].
  bool shouldFailNextUpload = false;

  /// The error message used when [shouldFailNextUpload] is true.
  String uploadFailureMessage = 'Upload preset invalid';

  /// Set to true to make the next [signOut] call throw an exception.
  bool shouldFailSignOut = false;

  /// The error message used when [shouldFailSignOut] is true.
  String signOutFailureMessage = 'Network error during sign out';

  /// Directly emit an auth user state event on the stream.
  void emitUser(User? user) {
    _currentUser = user;
    _controller.add(user);
  }

  @override
  Stream<User?> get authStateChanges => _controller.stream;

  @override
  User? get currentUser => _currentUser;

  @override
  Future<UserCredential> signUp({
    required String email,
    required String password,
  }) async {
    if (shouldFailNextAuth) {
      shouldFailNextAuth = false;
      throw FirebaseAuthException(code: failureCode ?? 'email-already-in-use');
    }
    final user = MockUser(
      uid: 'test-uid-${DateTime.now().millisecondsSinceEpoch}',
      email: email,
    );
    _currentUser = user;
    _controller.add(user);
    return MockUserCredential(user);
  }

  @override
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    if (shouldFailNextAuth) {
      shouldFailNextAuth = false;
      throw FirebaseAuthException(code: failureCode ?? 'wrong-password');
    }
    final user = MockUser(uid: 'test-uid', email: email);
    _currentUser = user;
    _controller.add(user);
    return MockUserCredential(user);
  }

  @override
  Future<void> signOut() async {
    if (shouldFailSignOut) {
      shouldFailSignOut = false;
      throw Exception(signOutFailureMessage);
    }
    _currentUser = null;
    _controller.add(null);
  }

  @override
  Future<void> createPublicProfile(UserModel profile) async {
    _profiles[profile.uid] = profile;
  }

  @override
  Future<void> createPrivateAccount(UserAccountModel account) async {
    _accounts[account.uid] = account;
  }

  @override
  Future<UserModel?> getPublicProfile(String uid) async {
    final completer = _nextGetPublicProfileCompleter;
    if (completer != null) {
      _nextGetPublicProfileCompleter = null;
      await completer.future; // Block until externally completed
    }
    return _profiles[uid];
  }

  /// Set a [Completer] to block the next [getPublicProfile] call until completed.
  /// Useful for testing version-guard race conditions.
  Completer<void>? _nextGetPublicProfileCompleter;

  /// Installs a [Completer] that will block the next [getPublicProfile] call.
  /// Complete the returned completer to unblock the call.
  Completer<void> blockNextGetPublicProfile() {
    _nextGetPublicProfileCompleter = Completer<void>();
    return _nextGetPublicProfileCompleter!;
  }

  /// Set to true to make the next [getRegisteredUsers] call throw an exception.
  bool shouldFailNextGetUsers = false;

  /// Set to true to make the next [updatePublicProfile] call throw an exception.
  bool shouldFailNextUpdateProfile = false;

  /// The error message used when [shouldFailNextUpdateProfile] is true.
  String updateProfileFailureMessage = 'Firestore update failed';

  @override
  Future<List<UserModel>> getRegisteredUsers() async {
    if (shouldFailNextGetUsers) {
      shouldFailNextGetUsers = false;
      throw Exception('Firestore unavailable');
    }
    final currentUid = _currentUser?.uid;
    return _profiles.values.where((p) => p.uid != currentUid).toList();
  }

  @override
  Future<void> updatePublicProfile(UserModel profile) async {
    if (shouldFailNextUpdateProfile) {
      shouldFailNextUpdateProfile = false;
      throw Exception(updateProfileFailureMessage);
    }
    _profiles[profile.uid] = profile;
  }

  @override
  Future<String> uploadAvatar({required String uid, required List<int> bytes}) async {
    if (shouldFailNextUpload) {
      shouldFailNextUpload = false;
      throw CloudinaryException(uploadFailureMessage);
    }
    // Return a deterministic Cloudinary fake URL for testing
    return 'https://res.cloudinary.com/dirb8dj1/image/upload/v1234567890/messenger/avatars/$uid.jpg';
  }

  /// Inspect stored profiles (for assertions).\
  UserModel? storedProfile(String uid) => _profiles[uid];

  /// Inspect stored accounts (for assertions).
  UserAccountModel? storedAccount(String uid) => _accounts[uid];

  void dispose() => _controller.close();
}
