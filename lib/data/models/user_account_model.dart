import 'model_parse_helpers.dart';

/// Private account details model in the AI Multilingual Messenger.
///
/// Stored in the protected subcollection `/users/{uid}/private/account`.
///
/// **Privacy Principle**:
/// Sensitive fields such as email addresses and authentication provider details
/// are stored here, isolated from the public `/users/{uid}` discovery profile.
class UserAccountModel {
  /// Unique identifier matching Firebase Auth UID.
  final String uid;

  /// User's authenticated email address.
  final String email;

  /// Timestamp when the account was first registered.
  final DateTime createdAt;

  /// Timestamp when account settings were last modified.
  final DateTime updatedAt;

  const UserAccountModel({
    required this.uid,
    required this.email,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Factory helper for creating new account records.
  factory UserAccountModel.create({
    required String uid,
    required String email,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final now = DateTime.now();
    return UserAccountModel(
      uid: uid,
      email: email.trim().toLowerCase(),
      createdAt: createdAt ?? now,
      updatedAt: updatedAt ?? now,
    );
  }

  /// Converts this model into a Firestore-compatible JSON map.
  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'updatedAt': updatedAt.millisecondsSinceEpoch,
    };
  }

  /// Reconstitutes a [UserAccountModel] from a Firestore map.
  factory UserAccountModel.fromMap(
    Map<String, dynamic> map, {
    required String uid,
  }) {
    return UserAccountModel(
      uid: ModelParseHelpers.asNonEmptyString(map['uid']) ?? uid,
      email: ModelParseHelpers.asString(map['email']).trim().toLowerCase(),
      createdAt: ModelParseHelpers.parseDateTime(map['createdAt']),
      updatedAt: ModelParseHelpers.parseDateTime(map['updatedAt']),
    );
  }

  UserAccountModel copyWith({
    String? uid,
    String? email,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserAccountModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserAccountModel &&
          runtimeType == other.runtimeType &&
          uid == other.uid &&
          email == other.email;

  @override
  int get hashCode => uid.hashCode ^ email.hashCode;
}
