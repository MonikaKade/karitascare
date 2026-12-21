import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:karitascare/core/storage/supabase_storage_service.dart';

void main() {
  const supabaseUrl = 'https://cljjlpyhzbsjijdwltgb.supabase.co';
  const publishableKey = 'sb_publishable_test_key';
  const firebaseToken = 'mock.firebase.id.token';

  group('SupabaseStorageService', () {
    test('uploadFile sends multipart request with Authorization and apikey', () async {
      http.BaseRequest? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'success': true,
            'path': 'prescriptions/patient-1/booking-1/resep.pdf',
            'contentType': 'application/pdf',
            'size': 5,
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: client,
        tokenProvider: () async => firebaseToken,
      );

      final result = await service.uploadFile(
        path: 'prescriptions/patient-1/booking-1/resep.pdf',
        bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d]),
        fileName: 'resep.pdf',
        contentType: 'application/pdf',
      );

      expect(result.success, isTrue);
      expect(result.path, 'prescriptions/patient-1/booking-1/resep.pdf');
      expect(result.contentType, 'application/pdf');
      expect(result.size, 5);
      expect(
        captured?.url.toString(),
        '$supabaseUrl/functions/v1/karitascare-storage',
      );
      expect(captured?.headers['Authorization'], 'Bearer $firebaseToken');
      expect(captured?.headers['apikey'], publishableKey);
      expect(
        captured?.headers['content-type'],
        startsWith('multipart/form-data;'),
      );
      final reqBody = (captured as http.Request).body;
      expect(reqBody, contains('name="path"'));
      expect(reqBody, contains('prescriptions/patient-1/booking-1/resep.pdf'));
      expect(reqBody, contains('name="file"'));
      expect(reqBody, contains('filename="resep.pdf"'));
    });

    test('getSignedUrl validates HTTPS and matching Supabase host', () async {
      final validClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['action'], 'download');
        expect(body['expiresIn'], 60);
        return http.Response(
          jsonEncode({
            'success': true,
            'path': 'prescriptions/patient-1/booking-1/resep.pdf',
            'signedUrl':
                '$supabaseUrl/storage/v1/object/sign/private/prescriptions/patient-1/booking-1/resep.pdf?token=abc',
            'expiresIn': 60,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final validService = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: validClient,
        tokenProvider: () async => firebaseToken,
      );

      final signed = await validService.getSignedUrl(
        path: 'prescriptions/patient-1/booking-1/resep.pdf',
      );
      expect(signed.success, isTrue);
      expect(signed.signedUrl, startsWith(supabaseUrl));
      expect(signed.expiresIn, 60);

      final badHostClient = MockClient((_) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'path': 'prescriptions/patient-1/booking-1/resep.pdf',
            'signedUrl': 'https://evil.example/storage/v1/object/sign/file',
            'expiresIn': 60,
          }),
          200,
        );
      });

      final badHostService = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: badHostClient,
        tokenProvider: () async => firebaseToken,
      );

      await expectLater(
        badHostService.getSignedUrl(
          path: 'prescriptions/patient-1/booking-1/resep.pdf',
        ),
        throwsA(
          isA<StorageApiException>().having(
            (e) => e.code,
            'code',
            'invalid_signed_url',
          ),
        ),
      );
    });

    test('maps configuration, missing token, network, invalid JSON, and HTTP errors', () async {
      final unconfigured = SupabaseStorageService(
        supabaseUrl: '',
        publishableKey: '',
        client: MockClient((_) async => http.Response('{}', 200)),
        tokenProvider: () async => firebaseToken,
      );
      await expectLater(
        unconfigured.getSignedUrl(path: 'system_assets/qris.png'),
        throwsA(
          isA<StorageApiException>().having(
            (e) => e.code,
            'code',
            'not_configured',
          ),
        ),
      );

      final noToken = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: MockClient((_) async => http.Response('{}', 200)),
        tokenProvider: () async => null,
      );
      await expectLater(
        noToken.getSignedUrl(path: 'system_assets/qris.png'),
        throwsA(
          isA<StorageApiException>().having(
            (e) => e.isAuthError,
            'isAuthError',
            isTrue,
          ),
        ),
      );

      final networkFail = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: MockClient((_) async => throw http.ClientException('offline')),
        tokenProvider: () async => firebaseToken,
      );
      await expectLater(
        networkFail.getSignedUrl(path: 'system_assets/qris.png'),
        throwsA(
          isA<StorageApiException>().having(
            (e) => e.code,
            'code',
            'network_error',
          ),
        ),
      );

      final badJson = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: MockClient((_) async => http.Response('not-json', 200)),
        tokenProvider: () async => firebaseToken,
      );
      await expectLater(
        badJson.getSignedUrl(path: 'system_assets/qris.png'),
        throwsA(
          isA<StorageApiException>().having(
            (e) => e.code,
            'code',
            'invalid_response',
          ),
        ),
      );

      for (final status in [400, 401, 403, 404, 409, 413, 415, 500, 502, 503]) {
        final svc = SupabaseStorageService(
          supabaseUrl: supabaseUrl,
          publishableKey: publishableKey,
          client: MockClient(
            (_) async => http.Response(jsonEncode({'error': 'err $status'}), status),
          ),
          tokenProvider: () async => firebaseToken,
        );
        await expectLater(
          svc.getSignedUrl(path: 'system_assets/qris.png'),
          throwsA(
            isA<StorageApiException>().having(
              (e) => e.statusCode,
              'statusCode',
              status,
            ),
          ),
        );
      }
    });

    test('uploadFile rejects incomplete or invalid HTTP 201 payloads', () async {
      final badPayloads = <Map<String, dynamic>>[
        {
          'success': false,
          'path': 'prescriptions/patient-1/booking-1/resep.pdf',
          'contentType': 'application/pdf',
          'size': 5,
        },
        {
          'success': true,
          'contentType': 'application/pdf',
          'size': 5,
        },
        {
          'success': true,
          'path': 'prescriptions/patient-1/booking-1/resep.pdf',
          'size': 5,
        },
        {
          'success': true,
          'path': 'prescriptions/patient-1/booking-1/resep.pdf',
          'contentType': 'application/pdf',
          'size': '5',
        },
      ];

      for (final payload in badPayloads) {
        final service = SupabaseStorageService(
          supabaseUrl: supabaseUrl,
          publishableKey: publishableKey,
          client: MockClient((_) async => http.Response(jsonEncode(payload), 201)),
          tokenProvider: () async => firebaseToken,
        );
        await expectLater(
          service.uploadFile(
            path: 'prescriptions/patient-1/booking-1/resep.pdf',
            bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d]),
            fileName: 'resep.pdf',
            contentType: 'application/pdf',
          ),
          throwsA(
            isA<StorageApiException>().having(
              (e) => e.code,
              'code',
              'invalid_response',
            ),
          ),
        );
      }
    });

    test('rejects Supabase URLs with userInfo, query, or fragment', () async {
      const invalidUrls = [
        'https://user:pass@cljjlpyhzbsjijdwltgb.supabase.co',
        'https://cljjlpyhzbsjijdwltgb.supabase.co?foo=bar',
        'https://cljjlpyhzbsjijdwltgb.supabase.co#section',
      ];
      for (final url in invalidUrls) {
        final service = SupabaseStorageService(
          supabaseUrl: url,
          publishableKey: publishableKey,
          client: MockClient((_) async => http.Response('{}', 200)),
          tokenProvider: () async => firebaseToken,
        );
        await expectLater(
          service.getSignedUrl(path: 'system_assets/qris.png'),
          throwsA(
            isA<StorageApiException>().having(
              (e) => e.code,
              'code',
              'invalid_configuration',
            ),
          ),
        );
      }
    });

    test('maps upload and download timeouts to StorageApiException', () async {
      final slowClient = MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return http.Response('{}', 200);
      });
      final service = SupabaseStorageService(
        supabaseUrl: supabaseUrl,
        publishableKey: publishableKey,
        client: slowClient,
        tokenProvider: () async => firebaseToken,
        timeout: const Duration(milliseconds: 20),
      );

      await expectLater(
        service.uploadFile(
          path: 'prescriptions/patient-1/booking-1/resep.pdf',
          bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2d]),
          fileName: 'resep.pdf',
          contentType: 'application/pdf',
        ),
        throwsA(
          isA<StorageApiException>().having((e) => e.code, 'code', 'timeout'),
        ),
      );

      await expectLater(
        service.getSignedUrl(path: 'system_assets/qris.png'),
        throwsA(
          isA<StorageApiException>().having((e) => e.code, 'code', 'timeout'),
        ),
      );
    });
  });
}
