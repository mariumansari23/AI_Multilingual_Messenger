import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_account_model.dart';
import '../models/user_model.dart';
import '../services/cloudinary_service.dart';

// ── Abstract interface ────────────────────────────────────────────────────────

/// Contract for authentication and user-profile persistence operations.
abstract class IAuthRepository {
  /// Stream of Firebase Auth user state changes (null = signed out).
  Stream<User?> get authStateChanges;

  /// The currently signed-in Firebase [User], or null if unauthenticated.
  User? get currentUser;

  /// Creates a new Firebase Auth account with [email] and [password].
  Future<UserCredential> signUp({
    required String email,
    required String password,
  });

  /// Signs in an existing account with [email] and [password].
  Future<UserCredential> signIn({
    required String email,
    required String password,
  });

  /// Signs out the current user.
  Future<void> signOut();

  /// Writes the public [profile] document to `/users/{uid}`.
  Future<void> createPublicProfile(UserModel profile);

  /// Writes the private [account] document to `/users/{uid}/private/account`.
  Future<void> createPrivateAccount(UserAccountModel account);

  /// Reads the public profile for [uid] from Firestore.
  /// Returns null if the document does not exist.
  Future<UserModel?> getPublicProfile(String uid);

  /// Reads public user profiles of registered users (excluding current user if
  /// authenticated), ordered alphabetically by display name.
  ///
  /// Returns at most [FirebaseAuthRepository._registeredUsersLimit] users.
  /// Results are sorted by [UserModel.displayNameLowercase] ascending.
  /// If no user is authenticated, all fetched documents are returned.
  Future<List<UserModel>> getRegisteredUsers();

  /// Updates an existing public profile document at `/users/{uid}`.
  Future<void> updatePublicProfile(UserModel profile);

  /// Uploads avatar bytes to Cloudinary and returns the secure download URL.
  Future<String> uploadAvatar({required String uid, required List<int> bytes});
}

// ── Firebase implementation ───────────────────────────────────────────────────

/// Production implementation of [IAuthRepository] backed by Firebase Auth,
/// Cloud Firestore, and Cloudinary for media uploads.
class FirebaseAuthRepository implements IAuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    CloudinaryService? cloudinaryService,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _cloudinaryService = cloudinaryService ?? CloudinaryService();

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final CloudinaryService _cloudinaryService;

  @override
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  @override
  User? get currentUser => _auth.currentUser;

  @override
  Future<UserCredential> signUp({
    required String email,
    required String password,
  }) =>
      _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

  @override
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) =>
      _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> createPublicProfile(UserModel profile) => _firestore
      .collection('users')
      .doc(profile.uid)
      .set(profile.toMap());

  @override
  Future<void> createPrivateAccount(UserAccountModel account) => _firestore
      .collection('users')
      .doc(account.uid)
      .collection('private')
      .doc('account')
      .set(account.toMap());

  @override
  Future<UserModel?> getPublicProfile(String uid) async {
    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(uid)
          .get()
          .timeout(const Duration(seconds: 5));
      if (!snapshot.exists || snapshot.data() == null) return null;
      return UserModel.fromMap(snapshot.data()!, uid: uid);
    } catch (_) {
      return null;
    }
  }

  /// Maximum number of registered users fetched in a single query.
  ///
  /// This constant bounds Firestore read costs as the users collection grows.
  /// A value of 200 comfortably covers any realistic contact list while
  /// preventing unbounded full-collection reads. Documents are ordered
  /// alphabetically by [displayNameLowercase] so the first 200 results are
  /// the lexicographically earliest display names.
  ///
  /// **Limitation**: users beyond this limit are not visible in the contact
  /// picker until a future pagination implementation is added.
  static const int _registeredUsersLimit = 200;

  @override
  Future<List<UserModel>> getRegisteredUsers() async {
    final currentUid = _auth.currentUser?.uid;
    try {
      final snapshot = await _firestore
          .collection('users')
          .orderBy('displayNameLowercase')
          .limit(_registeredUsersLimit)
          .get()
          .timeout(const Duration(seconds: 8));
      final List<UserModel> users = [];
      for (final doc in snapshot.docs) {
        if (doc.id == currentUid) continue;
        try {
          final data = doc.data();
          users.add(UserModel.fromMap(data, uid: doc.id));
        } catch (_) {
          // Skip malformed document without dropping the rest of the list.
        }
      }
      return users;
    } catch (_) {
      return [];
    }
  }

  @override
  Future<void> updatePublicProfile(UserModel profile) async {
    final updates = <String, dynamic>{
      'displayName': profile.displayName,
      'displayNameLowercase': profile.displayNameLowercase,
      'preferredLanguage': profile.preferredLanguage,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
    final trimmedAvatar = profile.avatarUrl?.trim();
    if (trimmedAvatar != null && trimmedAvatar.isNotEmpty) {
      updates['avatarUrl'] = trimmedAvatar;
    } else {
      updates['avatarUrl'] = FieldValue.delete();
    }
    await _firestore
        .collection('users')
        .doc(profile.uid)
        .update(updates)
        .timeout(const Duration(seconds: 8));
  }

  @override
  Future<String> uploadAvatar({
    required String uid,
    required List<int> bytes,
  }) async {
    return _cloudinaryService.uploadImage(
      bytes: bytes,
      filename: 'avatar_$uid.jpg',
    );
  }
}
