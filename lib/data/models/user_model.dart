import 'model_parse_helpers.dart';

/// Public user profile model in the AI Multilingual Messenger.
///
/// Designed for user discovery, contact listing, and chat initialization.
///
/// **Privacy Principle**:
/// Sensitive authentication data such as emails are intentionally segregated into
/// `UserAccountModel` and are never present on this public document.
class UserModel {
  /// Unique identifier matching Firebase Auth UID.
  final String uid;

  /// User's chosen display name.
  final String displayName;

  /// Normalized lowercase representation of [displayName] for cost-free Firestore prefix search.
  final String displayNameLowercase;

  /// User's primary preferred language code (e.g., 'en', 'ur', 'ar', 'es').
  final String preferredLanguage;

  /// Optional remote avatar image URL or null for auto-generated initials badge.
  final String? avatarUrl;

  /// Whether the user currently has an active session.
  final bool isOnline;

  /// Timestamp of the user's last activity.
  final DateTime lastSeen;

  /// Timestamp when the account was first created.
  final DateTime createdAt;

  /// Timestamp when the profile was last modified.
  final DateTime updatedAt;

  const UserModel({
    required this.uid,
    required this.displayName,
    required this.displayNameLowercase,
    required this.preferredLanguage,
    this.avatarUrl,
    this.isOnline = false,
    required this.lastSeen,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Factory helper that automatically normalizes [displayNameLowercase].
  factory UserModel.create({
    required String uid,
    required String displayName,
    required String preferredLanguage,
    String? avatarUrl,
    bool isOnline = false,
    DateTime? lastSeen,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final cleanName = displayName.trim();
    final trimmedAvatar = avatarUrl?.trim();
    final now = DateTime.now();
    return UserModel(
      uid: uid,
      displayName: cleanName,
      displayNameLowercase: cleanName.toLowerCase(),
      preferredLanguage: preferredLanguage.trim().toLowerCase(),
      avatarUrl: (trimmedAvatar == null || trimmedAvatar.isEmpty)
          ? null
          : trimmedAvatar,
      isOnline: isOnline,
      lastSeen: lastSeen ?? now,
      createdAt: createdAt ?? now,
      updatedAt: updatedAt ?? now,
    );
  }

  /// Converts this model into a Firestore-compatible JSON map.
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'displayNameLowercase': displayNameLowercase,
      'preferredLanguage': preferredLanguage,
      if (avatarUrl != null) 'avatarUrl': avatarUrl,
      'isOnline': isOnline,
      'lastSeen': lastSeen.millisecondsSinceEpoch,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  /// Reconstitutes a [UserModel] from a Firestore document snapshot map.
  factory UserModel.fromMap(Map<String, dynamic> map, {required String uid}) {
    final resolvedDisplayName =
        ModelParseHelpers.asNonEmptyString(map['displayName']) ?? 'User';
    final resolvedLowercase =
        (ModelParseHelpers.asNonEmptyString(map['displayNameLowercase']) ??
                resolvedDisplayName)
            .toLowerCase();
    final resolvedLang =
        (ModelParseHelpers.asNonEmptyString(map['preferredLanguage']) ?? 'en')
            .toLowerCase();

    return UserModel(
      uid: ModelParseHelpers.asNonEmptyString(map['uid']) ?? uid,
      displayName: resolvedDisplayName,
      displayNameLowercase: resolvedLowercase,
      preferredLanguage: resolvedLang,
      avatarUrl: ModelParseHelpers.asNonEmptyString(map['avatarUrl']),
      isOnline: ModelParseHelpers.asBool(map['isOnline']),
      lastSeen: ModelParseHelpers.parseDateTime(map['lastSeen']),
      createdAt: ModelParseHelpers.parseDateTime(map['createdAt']),
      updatedAt: ModelParseHelpers.parseDateTime(map['updatedAt']),
    );
  }

  UserModel copyWith({
    String? uid,
    String? displayName,
    String? displayNameLowercase,
    String? preferredLanguage,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    bool? isOnline,
    DateTime? lastSeen,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final newDisplayName = displayName ?? this.displayName;
    final trimmedAvatar = avatarUrl?.trim();
    return UserModel(
      uid: uid ?? this.uid,
      displayName: newDisplayName,
      displayNameLowercase: displayNameLowercase ??
          (displayName != null
              ? newDisplayName.trim().toLowerCase()
              : this.displayNameLowercase),
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      avatarUrl: clearAvatarUrl
          ? null
          : (trimmedAvatar != null
              ? (trimmedAvatar.isEmpty ? null : trimmedAvatar)
              : this.avatarUrl),
      isOnline: isOnline ?? this.isOnline,
      lastSeen: lastSeen ?? this.lastSeen,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserModel &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          displayName == other.displayName &&
          displayNameLowercase == other.displayNameLowercase &&
          preferredLanguage == other.preferredLanguage &&
          avatarUrl == other.avatarUrl &&
          isOnline == other.isOnline;

  @override
  int get hashCode =>
      uid.hashCode ^
      displayName.hashCode ^
      displayNameLowercase.hashCode ^
      preferredLanguage.hashCode ^
      avatarUrl.hashCode ^
      isOnline.hashCode;
}
