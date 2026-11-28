import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../data/services/cloudinary_service.dart';

/// Contract for uploading recorded voice message bytes to remote storage.
abstract class VoiceStorageService {
  /// Uploads [bytes] with [filename] and returns the HTTPS download URL.
  Future<String> uploadAudio({
    required List<int> bytes,
    required String filename,
  });
}

/// Cloudinary-backed voice storage service using `/auto/upload` so avatar
/// image upload infrastructure ([CloudinaryService.uploadImage]) remains untouched.
class CloudinaryVoiceStorageService implements VoiceStorageService {
  CloudinaryVoiceStorageService({
    http.Client? client,
    this.cloudName = CloudinaryService.defaultCloudName,
    this.uploadPreset = CloudinaryService.defaultUploadPreset,
    this.folder = 'messenger/voice',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String cloudName;
  final String uploadPreset;
  final String folder;

  @override
  Future<String> uploadAudio({
    required List<int> bytes,
    required String filename,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (bytes.isEmpty) {
      throw CloudinaryException('Cannot upload empty audio recording.');
    }

    final endpoint = Uri.parse(
      'https://api.cloudinary.com/v1_1/$cloudName/auto/upload',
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
      throw CloudinaryException('Network error uploading voice: ${e.message}');
    } on http.ClientException catch (e) {
      throw CloudinaryException('HTTP error uploading voice: ${e.message}');
    } catch (e) {
      if (e is CloudinaryException) rethrow;
      throw CloudinaryException('Voice upload failed: $e');
    }

    final response = await http.Response.fromStream(streamedResponse);
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        data = decoded;
      } else {
        throw CloudinaryException(
          'Unexpected response from voice storage.',
          statusCode: response.statusCode,
        );
      }
    } catch (e) {
      if (e is CloudinaryException) rethrow;
      throw CloudinaryException(
        'Failed to parse voice storage response: $e',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final secureUrl = data['secure_url'] as String?;
      if (secureUrl != null && secureUrl.trim().isNotEmpty) {
        return secureUrl.trim();
      }
      throw CloudinaryException('Voice upload response missing secure_url.');
    }

    String errorMessage = 'Voice upload failed (${response.statusCode}).';
    if (data['error'] is Map && data['error']['message'] != null) {
      errorMessage = data['error']['message'].toString();
    }
    throw CloudinaryException(errorMessage, statusCode: response.statusCode);
  }
}
