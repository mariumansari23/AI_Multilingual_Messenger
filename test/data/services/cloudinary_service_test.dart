import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:ai_multilingual_messenger/data/services/cloudinary_service.dart';

void main() {
  group('CloudinaryService unit tests', () {
    test('successful upload returns secure_url', () async {
      final mockClient = MockClient((request) async {
        expect(request.method, equals('POST'));
        expect(
          request.url.toString(),
          equals('https://api.cloudinary.com/v1_1/dirb8dj1/image/upload'),
        );
        expect(request.body, contains('messenger_avatars'));
        expect(request.body, contains('messenger/avatars'));
        expect(request.body, contains('avatar_123.jpg'));

        return http.Response(
          jsonEncode({
            'secure_url': 'https://res.cloudinary.com/dirb8dj1/image/upload/v1/messenger/avatars/avatar_123.jpg',
            'public_id': 'messenger/avatars/avatar_123',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = CloudinaryService(client: mockClient);
      final url = await service.uploadImage(
        bytes: [1, 2, 3, 4],
        filename: 'avatar_123.jpg',
      );

      expect(
        url,
        equals('https://res.cloudinary.com/dirb8dj1/image/upload/v1/messenger/avatars/avatar_123.jpg'),
      );
    });

    test('successful upload falls back to url upgrading http to https', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'url': 'http://res.cloudinary.com/dirb8dj1/image/upload/v1/messenger/avatars/avatar_123.jpg',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = CloudinaryService(client: mockClient);
      final url = await service.uploadImage(
        bytes: [1, 2, 3],
        filename: 'avatar_123.jpg',
      );

      expect(
        url,
        equals('https://res.cloudinary.com/dirb8dj1/image/upload/v1/messenger/avatars/avatar_123.jpg'),
      );
    });

    test('throws CloudinaryException when bytes are empty', () async {
      final mockClient = MockClient((_) async => http.Response('{}', 200));
      final service = CloudinaryService(client: mockClient);

      expect(
        () => service.uploadImage(bytes: [], filename: 'avatar.jpg'),
        throwsA(
          isA<CloudinaryException>().having(
            (e) => e.message,
            'message',
            contains('empty image data'),
          ),
        ),
      );
    });

    test('throws CloudinaryException with error message on 400 Bad Request', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'error': {'message': 'Invalid upload_preset messenger_avatars'},
          }),
          400,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = CloudinaryService(client: mockClient);

      expect(
        () => service.uploadImage(bytes: [1, 2], filename: 'avatar.jpg'),
        throwsA(
          isA<CloudinaryException>()
              .having((e) => e.statusCode, 'statusCode', equals(400))
              .having(
                (e) => e.message,
                'message',
                equals('Invalid upload_preset messenger_avatars'),
              ),
        ),
      );
    });

    test('throws CloudinaryException when response body is not valid JSON', () async {
      final mockClient = MockClient((request) async {
        return http.Response('Internal Server Error HTML', 500);
      });

      final service = CloudinaryService(client: mockClient);

      expect(
        () => service.uploadImage(bytes: [1, 2], filename: 'avatar.jpg'),
        throwsA(
          isA<CloudinaryException>().having(
            (e) => e.statusCode,
            'statusCode',
            equals(500),
          ),
        ),
      );
    });

    test('throws CloudinaryException when secure_url and url are both missing', () async {
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({'asset_id': 'xyz123'}),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = CloudinaryService(client: mockClient);

      expect(
        () => service.uploadImage(bytes: [1, 2], filename: 'avatar.jpg'),
        throwsA(
          isA<CloudinaryException>().having(
            (e) => e.message,
            'message',
            contains('did not contain a secure_url'),
          ),
        ),
      );
    });

    test('translates SocketException to CloudinaryException', () async {
      final mockClient = MockClient((request) async {
        throw const SocketException('Failed host lookup');
      });

      final service = CloudinaryService(client: mockClient);

      expect(
        () => service.uploadImage(bytes: [1, 2], filename: 'avatar.jpg'),
        throwsA(
          isA<CloudinaryException>().having(
            (e) => e.message,
            'message',
            contains('Network connection error'),
          ),
        ),
      );
    });
  });
}
