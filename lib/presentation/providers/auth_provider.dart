import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../data/models/user_account_model.dart';
import '../../data/models/user_model.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/services/cloudinary_service.dart';

/// Represents the high-level authentication lifecycle state.
enum AuthState {
  /// App just launched — auth status not yet determined.
  initial,

  /// An async auth operation is in progress.
  loading,

  /// A user is signed in.
  authenticated,

  /// No user is signed in.
  unauthenticated,

  /// An error occurred during the last auth operation.
  error,
}

/// Manages authentication state and exposes reactive getters for the UI.
///
/// Listens to [IAuthRepository.authStateChanges] on construction so the UI
/// automatically reacts when the Firebase Auth session starts or ends.
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._repository) {
    // Begin listening immediately — the first event sets the initial state.
    _authSubscription =
        _repository.authStateChanges.listen(_onAuthStateChanged);
  }

  final IAuthRepository _repository;
  StreamSubscription<User?>? _authSubscription;
  bool _isDisposed = false;

  AuthState _state = AuthState.initial;
  User? _firebaseUser;
  UserModel? _userProfile;
  String? _errorMessage;
  int _profileVersion = 0;

  @override
  void dispose() {
    _isDisposed = true;
    _authSubscription?.cancel();
    _authSubscription = null;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  // ── Public getters ────────────────────────────────────────────────────────

  AuthState get state => _state;
  User? get firebaseUser => _firebaseUser;
  UserModel? get userProfile => _userProfile;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _state == AuthState.authenticated;
  bool get isLoading => _state == AuthState.loading;

  // ── Auth operations ───────────────────────────────────────────────────────

  /// Creates a new Firebase Auth account.
  ///
  /// Does NOT create Firestore documents — that happens in [createUserProfile]
  /// after the user completes the profile-setup step.
  /// Returns true on success, false on failure (error stored in [errorMessage]).
  Future<bool> signUp({
    required String email,
    required String password,
  }) async {
    if (_state == AuthState.loading) return false;
    _setLoading();
    try {
      final credential =
          await _repository.signUp(email: email, password: password);
      _firebaseUser = credential.user ?? _repository.currentUser;
      _userProfile = null; // New account does not have a profile yet
      _state = AuthState.authenticated;
      _errorMessage = null;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _setError(_friendlyMessage(e));
      return false;
    } catch (e) {
      _setError('An unexpected error occurred. Please try again.');
      return false;
    }
  }

  /// Signs in an existing account and loads the user profile from Firestore.
  ///
  /// Returns true on success, false on failure (error stored in [errorMessage]).
  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    if (_state == AuthState.loading) return false;
    _setLoading();
    try {
      final credential = await _repository.signIn(
        email: email,
        password: password,
      );
      final user = credential.user ?? _repository.currentUser;
      _firebaseUser = user;
      _userProfile = null; // Clear previous session profile

      // Load user profile safely so missing profile or network delay never blocks login
      try {
        final uid = user?.uid;
        if (uid != null) {
          final profile = await _repository
              .getPublicProfile(uid)
              .timeout(const Duration(seconds: 5));
          if (!_isDisposed &&
              (_repository.currentUser?.uid ?? _firebaseUser?.uid) == uid) {
            _userProfile = profile;
          }
        }
      } catch (e) {
        debugPrint('Profile lookup warning (non-fatal): $e');
      }

      _state = AuthState.authenticated;
      _errorMessage = null;
      notifyListeners();
      return true;
    } on FirebaseAuthException catch (e) {
      _setError(_friendlyMessage(e));
      return false;
    } catch (e) {
      _setError('An unexpected error occurred. Please try again.');
      return false;
    }
  }

  /// Signs out the current user and clears local session state.
  Future<void> signOut() async {
    if (_state == AuthState.loading) return;
    _setLoading();
    try {
      await _repository.signOut();
      _firebaseUser = null;
      _userProfile = null;
      _state = AuthState.unauthenticated;
      _errorMessage = null;
    } catch (e) {
      debugPrint('Sign-out error: $e');
      // If sign out failed and currentUser is still active in repository,
      // preserve consistency with the actual Firebase session!
      if (_repository.currentUser != null) {
        _firebaseUser = _repository.currentUser;
        _state = AuthState.authenticated;
        _errorMessage = 'Failed to sign out. Please try again.';
      } else {
        _firebaseUser = null;
        _userProfile = null;
        _state = AuthState.unauthenticated;
        _errorMessage = null;
      }
    } finally {
      notifyListeners();
    }
  }

  /// Creates both the public profile and private account documents in Firestore.
  ///
  /// Called from ProfileSetupScreen after a successful [signUp].
  /// Returns true on success, false on failure.
  Future<bool> createUserProfile({
    required String displayName,
    required String preferredLanguage,
  }) async {
    if (_state == AuthState.loading) return false;

    final user = _repository.currentUser ?? _firebaseUser;
    if (user == null) {
      _setError('No authenticated user found.');
      return false;
    }

    final trimmedName = displayName.trim();
    if (trimmedName.length < 2 || trimmedName.length > 50) {
      _setError('Display name must be between 2 and 50 characters.');
      return false;
    }

    _setLoading();
    try {
      final profile = UserModel.create(
        uid: user.uid,
        displayName: trimmedName,
        preferredLanguage: preferredLanguage,
        isOnline: true,
      );

      final account = UserAccountModel.create(
        uid: user.uid,
        email: user.email ?? '',
      );

      await _repository.createPublicProfile(profile);
      await _repository.createPrivateAccount(account);

      if (!_isDisposed &&
          (_repository.currentUser?.uid ?? _firebaseUser?.uid) == user.uid) {
        _profileVersion++;
        _userProfile = profile;
        _state = AuthState.authenticated;
        _errorMessage = null;
        notifyListeners();
      }
      return true;
    } catch (e) {
      _setError('Failed to save profile. Please try again.');
      return false;
    }
  }

  /// Loads the public user profile from Firestore for the currently signed-in user.
  Future<void> loadUserProfile() async {
    final uid = _repository.currentUser?.uid ?? _firebaseUser?.uid;
    if (uid == null) return;
    final versionAtStart = _profileVersion;
    try {
      final profile = await _repository
          .getPublicProfile(uid)
          .timeout(const Duration(seconds: 5));
      if (!_isDisposed &&
          _profileVersion == versionAtStart &&
          (_repository.currentUser?.uid ?? _firebaseUser?.uid) == uid) {
        if (profile != null) {
          _userProfile = profile;
          notifyListeners();
        }
      }
    } catch (_) {
      // Profile load failure is non-fatal; the user is still authenticated.
    }
  }

  /// Fetches registered users from Firestore for contact discovery.
  ///
  /// Returns an empty list on any repository failure so callers never need to
  /// handle exceptions from this method.
  Future<List<UserModel>> getRegisteredUsers() async {
    try {
      return await _repository.getRegisteredUsers();
    } catch (_) {
      return [];
    }
  }

  /// Updates the current user's public profile (displayName, preferredLanguage, avatarUrl).
  ///
  /// All parameters are optional — only non-null values are applied.
  /// Pass [clearAvatar] = true (or an empty [avatarUrl]) to remove the avatar.
  Future<bool> updateProfile({
    String? displayName,
    String? preferredLanguage,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    if (_state == AuthState.loading) return false;
    final normalizedClearAvatar =
        clearAvatar || (avatarUrl != null && avatarUrl.trim().isEmpty);
    return _updateProfileInternal(
      displayName: displayName,
      preferredLanguage: preferredLanguage,
      avatarUrl: normalizedClearAvatar ? null : avatarUrl,
      clearAvatar: normalizedClearAvatar,
    );
  }

  Future<bool> _updateProfileInternal({
    String? displayName,
    String? preferredLanguage,
    String? avatarUrl,
    bool clearAvatar = false,
  }) async {
    final user = _firebaseUser ?? _repository.currentUser;
    final currentProfile = _userProfile;
    if (user == null || currentProfile == null) {
      _setError('No authenticated user found.');
      return false;
    }

    _setLoading();
    try {
      final updatedProfile = currentProfile.copyWith(
        displayName: displayName?.trim(),
        preferredLanguage: preferredLanguage,
        avatarUrl: avatarUrl,
        clearAvatarUrl: clearAvatar,
        updatedAt: DateTime.now(),
      );
      await _repository.updatePublicProfile(updatedProfile);
      if (!_isDisposed &&
          (_repository.currentUser?.uid ?? _firebaseUser?.uid) == user.uid) {
        _profileVersion++;
        _userProfile = updatedProfile;
        _state = AuthState.authenticated;
        _errorMessage = null;
        notifyListeners();
      }
      return true;
    } catch (e) {
      debugPrint('updateProfile error: $e');
      _setError('Failed to update profile. Please try again.');
      return false;
    }
  }

  /// Uploads avatar bytes to Cloudinary, then saves the returned URL to Firestore.
  ///
  /// Returns the new avatar URL on success, null on failure.
  Future<String?> uploadAvatar(Uint8List bytes) async {
    if (_state == AuthState.loading) return null;

    final uid = _firebaseUser?.uid ?? _repository.currentUser?.uid;
    if (uid == null) {
      _setError('No authenticated user found.');
      return null;
    }

    if (bytes.isEmpty) {
      _setError('Selected image is empty. Please try again.');
      return null;
    }
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      _setError('Image too large. Please select an image under 5 MB.');
      return null;
    }

    _setLoading();
    try {
      final url =
          await _repository.uploadAvatar(uid: uid, bytes: bytes.toList());
      final success = await _updateProfileInternal(avatarUrl: url);
      if (!success) return null;
      return url;
    } on CloudinaryException catch (e) {
      debugPrint('uploadAvatar CloudinaryException — $e');
      _setError('Upload failed: ${e.message}');
      return null;
    } catch (e, stack) {
      debugPrint('uploadAvatar error type: ${e.runtimeType}');
      debugPrint('uploadAvatar error: $e');
      debugPrint('uploadAvatar stack: $stack');
      _setError('Upload failed. Please check your connection and try again.');
      return null;
    }
  }

  /// Clears the current error message and restores valid auth state.
  void clearError() {
    _errorMessage = null;
    if (_state == AuthState.error) {
      _state = _firebaseUser != null
          ? AuthState.authenticated
          : AuthState.unauthenticated;
    }
    notifyListeners();
  }

  // ── Private helpers ───────────────────────────────────────────────────────

  void _onAuthStateChanged(User? user) {
    if (_isDisposed) return;
    final previousUser = _firebaseUser;
    _firebaseUser = user;

    if (user == null) {
      // User signed out or session ended
      _profileVersion++;
      _userProfile = null;
      _state = AuthState.unauthenticated;
      notifyListeners();
      return;
    }

    // User is signed in. Check if account switched
    if (previousUser != null && previousUser.uid != user.uid) {
      // Account switched: clear stale profile immediately
      _profileVersion++;
      _userProfile = null;
    }

    if (_state != AuthState.loading) {
      _state = AuthState.authenticated;
      if (_userProfile == null) {
        loadUserProfile();
      }
      notifyListeners();
    }
  }

  void _setLoading() {
    _state = AuthState.loading;
    _errorMessage = null;
    notifyListeners();
  }

  void _setError(String message) {
    _state = AuthState.error;
    _errorMessage = message;
    notifyListeners();
  }

  /// Maps [FirebaseAuthException] codes to user-friendly messages.
  String _friendlyMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'invalid-email':
        return 'The email address is invalid.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'user-not-found':
        return 'No account found with this email.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'user-disabled':
        return 'This account has been disabled.';
      default:
        return e.message ?? 'Authentication failed.';
    }
  }
}
