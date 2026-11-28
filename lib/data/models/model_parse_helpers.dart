/// Defensive parsing helpers for Firestore and JSON model deserialization.
///
/// Prevents runtime [TypeError], [FormatException], and [RangeError] crashes
/// when Firestore documents contain missing fields, `null` values, or
/// unexpected value types.
abstract final class ModelParseHelpers {
  static const int _minEpochMs = -8640000000000000;
  static const int _maxEpochMs = 8640000000000000;

  /// Returns [value] if it is a [String], otherwise [fallback].
  ///
  /// Preserves internal/surrounding whitespace (suitable for message content).
  static String asString(dynamic value, {String fallback = ''}) {
    return value is String ? value : fallback;
  }

  /// Returns the trimmed [value] if it is a non-empty [String], else `null`.
  static String? asNonEmptyString(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Parses [value] as a [bool], accepting booleans and `'true'`/`'false'`
  /// strings, or returns [fallback] for any other type.
  static bool asBool(dynamic value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      if (normalized == 'true') return true;
      if (normalized == 'false') return false;
    }
    return fallback;
  }

  /// Parses [value] as an [int], accepting `int`, finite `double`, or numeric
  /// strings, or returns [fallback] for invalid/non-numeric values.
  static int asInt(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is double && value.isFinite) return value.toInt();
    if (value is String) {
      return int.tryParse(value.trim()) ?? fallback;
    }
    return fallback;
  }

  /// Safely parses a Firestore timestamp, epoch milliseconds, ISO-8601 string,
  /// or [DateTime] into a [DateTime], falling back to [fallback] or
  /// `DateTime.now()` on invalid or out-of-range inputs.
  static DateTime parseDateTime(dynamic value, {DateTime? fallback}) {
    final defaultTime = fallback ?? DateTime.now();
    if (value == null) return defaultTime;
    if (value is DateTime) return value;
    if (value is num && value.isFinite) {
      final ms = value.toInt();
      if (ms >= _minEpochMs && ms <= _maxEpochMs) {
        return DateTime.fromMillisecondsSinceEpoch(ms);
      }
      return defaultTime;
    }
    // Support Firestore Timestamp objects dynamically without hard coupling.
    try {
      final dynamic dynamicVal = value;
      final converted = dynamicVal.toDate();
      if (converted is DateTime) return converted;
    } catch (_) {}
    if (value is String) {
      return DateTime.tryParse(value.trim()) ?? defaultTime;
    }
    return defaultTime;
  }

  /// Safely converts a dynamic [Map] into `Map<String, dynamic>`, returning an
  /// empty map if [value] is not a [Map].
  static Map<String, dynamic> asStringKeyMap(dynamic value) {
    if (value is! Map) return <String, dynamic>{};
    final result = <String, dynamic>{};
    value.forEach((key, val) {
      if (key != null) {
        result[key.toString()] = val;
      }
    });
    return result;
  }
}
