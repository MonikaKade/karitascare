import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../config/app_config.dart';

/// Exception thrown when a Supabase Storage Edge Function request fails.
class StorageApiException implements Exception {
  const StorageApiException({
    required this.message,
    this.statusCode,
    this.code,
  });

  final String message;
  final int? statusCode;
  final String? code;

  bool get isAuthError => statusCode == 401 || code == 'unauthenticated';
  bool get isPermissionError => statusCode == 403 || code == 'forbidden';
  bool get isConflictError => statusCode == 409 || code == 'conflict';
  bool get isNotFoundError => statusCode == 404 || code == 'not_found';

  @override
  String toString() =>
      'StorageApiException(code: $code, statusCode: $statusCode, message: $message)';
}

/// Result returned by a successful upload through `karitascare-storage`.
class StorageUploadResult {
  const StorageUploadResult({
    required this.success,
    required this.path,
    required this.contentType,
    required this.size,
  });

  final bool success;
  final String path;
  final String contentType;
  final int size;
}

/// Result returned by a successful signed URL request.
class StorageSignedUrlResult {
  const StorageSignedUrlResult({
    required this.success,
    required this.path,
    required this.signedUrl,
    required this.expiresIn,
  });

  final bool success;
  final String path;
  final String signedUrl;
  final int expiresIn;
}

/// Client service for uploading and obtaining signed download URLs through the
/// `karitascare-storage` Supabase Edge Function.
///
/// Authentication uses the current user's Firebase ID token in the
/// `Authorization: Bearer <token>` header. The Supabase publishable key is sent
/// in the `apikey` header only. No secret/service_role key is ever used.
class SupabaseStorageService {
  SupabaseStorageService({
    String? supabaseUrl,
    String? publishableKey,
    this.functionName = defaultFunctionName,
    http.Client? client,
    Future<String?> Function()? tokenProvider,
    Duration? timeout,
  }) : _supabaseUrl = (supabaseUrl ?? AppConfig.current.supabaseUrl).trim(),
       _publishableKey =
           (publishableKey ?? AppConfig.current.supabasePublishableKey).trim(),
       _client = client ?? http.Client(),
       _ownsClient = client == null,
       _tokenProvider = tokenProvider,
       _timeout = timeout ?? defaultTimeout;

  static const String defaultFunctionName = 'karitascare-storage';
  static const int defaultSignedUrlExpiresIn = 60;
  static const Duration defaultTimeout = Duration(seconds: 30);

  final String _supabaseUrl;
  final String _publishableKey;
  final String functionName;
  final http.Client _client;
  final bool _ownsClient;
  final Future<String?> Function()? _tokenProvider;
  final Duration _timeout;

  Uri _endpointUri() {
    if (_supabaseUrl.isEmpty || _publishableKey.isEmpty) {
      throw const StorageApiException(
        code: 'not_configured',
        message: 'Konfigurasi Supabase Storage belum lengkap.',
      );
    }

    final parsed = Uri.tryParse(_supabaseUrl);
    if (parsed == null ||
        !parsed.hasScheme ||
        parsed.host.isEmpty ||
        parsed.scheme != 'https' ||
        parsed.userInfo.isNotEmpty ||
        parsed.hasQuery ||
        parsed.hasFragment) {
      throw const StorageApiException(
        code: 'invalid_configuration',
        message: 'URL Supabase Storage tidak valid.',
      );
    }

    final base = _supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base/functions/v1/$functionName');
  }

  String _expectedHost() {
    final uri = _endpointUri();
    return uri.host.toLowerCase();
  }

  Future<String> _getFirebaseIdToken() async {
    if (_tokenProvider != null) {
      final token = await _tokenProvider();
      if (token == null || token.trim().isEmpty) {
        throw const StorageApiException(
          statusCode: 401,
          code: 'unauthenticated',
          message: 'Token autentikasi Firebase tidak tersedia.',
        );
      }
      return token.trim();
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const StorageApiException(
        statusCode: 401,
        code: 'unauthenticated',
        message: 'Pengguna belum login.',
      );
    }

    final token = await user.getIdToken();
    if (token == null || token.trim().isEmpty) {
      throw const StorageApiException(
        statusCode: 401,
        code: 'unauthenticated',
        message: 'Token autentikasi Firebase tidak tersedia.',
      );
    }
    return token.trim();
  }

  Map<String, String> _baseHeaders(String firebaseIdToken) => {
    'Authorization': 'Bearer $firebaseIdToken',
    'apikey': _publishableKey,
  };

  /// Uploads file bytes to [path] via multipart/form-data (`path` and `file`).
  Future<StorageUploadResult> uploadFile({
    required String path,
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    final endpoint = _endpointUri();
    final token = await _getFirebaseIdToken();

    final request = http.MultipartRequest('POST', endpoint)
      ..headers.addAll(_baseHeaders(token))
      ..fields['path'] = path
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: fileName,
          contentType: contentType != null ? MediaType.parse(contentType) : null,
        ),
      );

    http.Response response;
    try {
      final streamed = await _client.send(request).timeout(_timeout);
      response = await http.Response.fromStream(streamed).timeout(_timeout);
    } on TimeoutException {
      throw const StorageApiException(
        code: 'timeout',
        message: 'Koneksi ke layanan penyimpanan melebihi batas waktu.',
      );
    } catch (_) {
      throw const StorageApiException(
        code: 'network_error',
        message: 'Gagal terhubung ke layanan penyimpanan.',
      );
    }

    final data = _decodeJsonOrThrow(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFromHttpStatus(response.statusCode, data);
    }

    final success = data['success'];
    final responsePath = data['path'];
    final responseContentType = data['contentType'];
    final size = data['size'];

    if (success != true ||
        responsePath is! String ||
        responseContentType is! String ||
        size is! int) {
      throw const StorageApiException(
        code: 'invalid_response',
        message: 'Respons upload dari server tidak valid.',
      );
    }

    return StorageUploadResult(
      success: true,
      path: responsePath,
      contentType: responseContentType,
      size: size,
    );
  }

  /// Requests a short-lived signed download URL for [path].
  Future<StorageSignedUrlResult> getSignedUrl({
    required String path,
    int expiresIn = defaultSignedUrlExpiresIn,
  }) async {
    final endpoint = _endpointUri();
    final expectedHost = _expectedHost();
    final token = await _getFirebaseIdToken();

    http.Response response;
    try {
      response = await _client
          .post(
            endpoint,
            headers: {
              ..._baseHeaders(token),
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'action': 'download',
              'path': path,
              'expiresIn': expiresIn,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw const StorageApiException(
        code: 'timeout',
        message: 'Koneksi ke layanan penyimpanan melebihi batas waktu.',
      );
    } catch (_) {
      throw const StorageApiException(
        code: 'network_error',
        message: 'Gagal terhubung ke layanan penyimpanan.',
      );
    }

    final data = _decodeJsonOrThrow(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFromHttpStatus(response.statusCode, data);
    }

    final success = data['success'];
    final responsePath = data['path'];
    final signedUrl = data['signedUrl'];
    final responseExpiresIn = data['expiresIn'];

    if (success != true ||
        responsePath is! String ||
        signedUrl is! String ||
        responseExpiresIn is! int) {
      throw const StorageApiException(
        code: 'invalid_response',
        message: 'Respons signed URL dari server tidak valid.',
      );
    }

    _validateSignedUrl(signedUrl, expectedHost);

    return StorageSignedUrlResult(
      success: true,
      path: responsePath,
      signedUrl: signedUrl,
      expiresIn: responseExpiresIn,
    );
  }

  void _validateSignedUrl(String signedUrl, String expectedHost) {
    final uri = Uri.tryParse(signedUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != expectedHost) {
      throw const StorageApiException(
        code: 'invalid_signed_url',
        message: 'Signed URL yang diterima tidak valid.',
      );
    }
  }

  Map<String, dynamic> _decodeJsonOrThrow(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // Handled below without leaking raw response body.
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFromHttpStatus(response.statusCode, const {});
    }

    throw const StorageApiException(
      code: 'invalid_response',
      message: 'Respons server bukan JSON yang valid.',
    );
  }

  StorageApiException _exceptionFromHttpStatus(
    int statusCode,
    Map<String, dynamic> body,
  ) {
    final serverError = body['error'];
    final fallbackMessage = switch (statusCode) {
      400 => 'Permintaan penyimpanan tidak valid.',
      401 => 'Autentikasi Firebase gagal atau kedaluwarsa.',
      403 => 'Anda tidak memiliki izin untuk mengakses file ini.',
      404 => 'File tidak ditemukan.',
      409 => 'File sudah ada dan tidak dapat ditimpa.',
      413 => 'Ukuran file melebihi batas maksimum 10 MB.',
      415 => 'Format file tidak didukung.',
      500 => 'Terjadi kesalahan pada server penyimpanan.',
      502 => 'Layanan penyimpanan sedang bermasalah.',
      503 => 'Layanan sementara tidak tersedia.',
      _ => 'Permintaan penyimpanan gagal (HTTP $statusCode).',
    };

    final code = switch (statusCode) {
      400 => 'bad_request',
      401 => 'unauthenticated',
      403 => 'forbidden',
      404 => 'not_found',
      409 => 'conflict',
      413 => 'payload_too_large',
      415 => 'unsupported_media_type',
      500 => 'server_error',
      502 => 'bad_gateway',
      503 => 'service_unavailable',
      _ => 'http_error',
    };

    return StorageApiException(
      statusCode: statusCode,
      code: code,
      message: serverError is String && serverError.trim().isNotEmpty
          ? serverError.trim()
          : fallbackMessage,
    );
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
