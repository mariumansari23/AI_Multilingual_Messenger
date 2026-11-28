import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// Exception thrown when a Cloudinary upload operation fails.
class CloudinaryException implements Exception {
  CloudinaryException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => statusCode != null
      ? 'CloudinaryException: $message (HTTP $statusCode)'
      : 'CloudinaryException: $message';
}

/// Service handling direct, unsigned image uploads to Cloudinary via REST API.
class CloudinaryService {
  CloudinaryService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String defaultCloudName = 'dirb8dj1';
  static const String defaultUploadPreset = 'messenger_avatars';
  static const String defaultFolder = 'messenger/avatars';

  /// Uploads image [bytes] to Cloudinary using an unsigned upload preset.
  ///
  /// Parameters:
  /// - [bytes]: Raw image bytes (JPEG, PNG, etc.)
  /// - [filename]: Filename attached to the multipart payload (e.g. `avatar_<uid>.jpg`)
  /// - [cloudName]: Cloudinary cloud identifier (defaults to `dirb8dj1`)
  /// - [uploadPreset]: Unsigned upload preset name (defaults to `messenger_avatars`)
  /// - [folder]: Destination folder on Cloudinary (defaults to `messenger/avatars`)
  /// - [timeout]: Maximum duration to wait for network roundtrip
  ///
  /// Returns the HTTPS [secure_url] on success.
  /// Throws [CloudinaryException] on failure.
  Future<String> uploadImage({
    required List<int> bytes,
    required String filename,
    String cloudName = defaultCloudName,
    String uploadPreset = defaultUploadPreset,
    String folder = defaultFolder,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (bytes.isEmpty) {
      throw CloudinaryException('Cannot upload empty image data.');
    }

    final endpoint = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/image/upload',
    );

    final request = http.MultipartRequest('POST', endpoint)
      ..fields['upload_preset'] = uploadPreset
      ..fields['folder'] = folder
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: filename,
        ),
      );

    final http.StreamedResponse streamedResponse;
    try {
      streamedResponse = await _client.send(request).timeout(timeout);
    } on SocketException catch (e) {
      throw CloudinaryException('Network connection error: ${e.message}');
    } on http.ClientException catch (e) {
      throw CloudinaryException('HTTP client error: ${e.message}');
    } catch (e) {
      if (e is CloudinaryException) rethrow;
      throw CloudinaryException('Upload request failed: $e');
    }

    final response = await http.Response.fromStream(streamedResponse);

    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      } else {
        throw CloudinaryException(
          'Unexpected response format from Cloudinary.',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      if (e is CloudinaryException) rethrow;
      throw CloudinaryException(
        'Failed to parse Cloudinary response: $e',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final secureUrl = data['secure_url'] as String?;
      if (secureUrl != null && secureUrl.trim().isNotEmpty) {
        return secureUrl.trim();
      }

      final fallbackUrl = data['url'] as String?;
      if (fallbackUrl != null && fallbackUrl.trim().isNotEmpty) {
        final trimmed = fallbackUrl.trim();
        return trimmed.startsWith('http://')
            ? trimmed.replaceFirst('http://', 'https://')
            : trimmed;
      }

      throw CloudinaryException('Cloudinary response did not contain a secure_url.');
    } else {
      String errorMessage = 'Upload failed with status ${response.statusCode}.';
      if (data['error'] is Map && data['error']['message'] != null) {
        errorMessage = data['error']['message'].toString();
      }
      throw CloudinaryException(errorMessage, statusCode: response.statusCode);
    }
  }
}
