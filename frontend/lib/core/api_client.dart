import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'constants.dart';
import 'storage_service.dart';

/// Standardized API Response
class ApiResponse<T> {
  final bool success;
  final T? data;
  final String? message;
  final String? errorCode;
  final int statusCode;

  ApiResponse({
    required this.success,
    this.data,
    this.message,
    this.errorCode,
    required this.statusCode,
  });
}

/// Project PARAKH Cross-Platform API Client (Web + Android)
class ApiClient {
  final StorageService _storage;
  String _baseUrl;
  bool _isRefreshing = false;

  ApiClient(this._storage, {String? baseUrl})
      : _baseUrl = _normalizeUrl(baseUrl ?? _resolveDefaultBaseUrl());

  static String _normalizeUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.endsWith('/') ? trimmed.substring(0, trimmed.length - 1) : trimmed;
  }

  static String _resolveDefaultBaseUrl() {
    return AppConstants.resolveDefaultApiBaseUrl();
  }

  static String get defaultBaseUrl => _resolveDefaultBaseUrl();

  void updateBaseUrl(String url) {
    _baseUrl = _normalizeUrl(url);
  }

  String get baseUrl => _baseUrl;
  bool get isConfigured => _baseUrl.isNotEmpty;

  Map<String, String> get authHeaders {
    final token = _storage.getToken();
    if (token != null && token.isNotEmpty) {
      return {'Authorization': 'Bearer $token'};
    }
    return const {};
  }

  Map<String, String> _headers({bool isMultipart = false}) {
    final token = _storage.getToken();
    final map = <String, String>{
      'Accept': 'application/json',
    };
    if (!isMultipart) {
      map['Content-Type'] = 'application/json';
    }
    if (token != null && token.isNotEmpty) {
      map['Authorization'] = 'Bearer $token';
    }
    return map;
  }

  ApiResponse<Map<String, dynamic>> _unconfiguredResponse() {
    return ApiResponse<Map<String, dynamic>>(
      success: false,
      message:
          'Backend API URL is not configured. Open Settings or build with --dart-define=PARAKH_API_BASE_URL.',
      errorCode: 'API_NOT_CONFIGURED',
      statusCode: 0,
    );
  }

  /// Exchange refresh token for a new access token
  Future<bool> tryRefreshToken() async {
    if (_isRefreshing || !isConfigured) return false;
    final refreshToken = _storage.getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;

    _isRefreshing = true;
    try {
      final uri = Uri.parse('$_baseUrl${AppConstants.authRefresh}');
      final response = await http
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({'refresh_token': refreshToken}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        final data = decoded['data'] ?? decoded;
        final newAccessToken = data['access_token'] ?? data['token'];
        final newRefreshToken = data['refresh_token'];
        if (newAccessToken != null) {
          await _storage.saveToken(newAccessToken);
          if (newRefreshToken != null) {
            await _storage.saveRefreshToken(newRefreshToken);
          }
          _isRefreshing = false;
          return true;
        }
      }
    } catch (_) {}
    _isRefreshing = false;
    return false;
  }

  /// Generic GET
  Future<ApiResponse<Map<String, dynamic>>> get(
    String endpoint, {
    Map<String, String>? queryParams,
  }) async {
    if (!isConfigured) return _unconfiguredResponse();
    try {
      var uri = Uri.parse('$_baseUrl$endpoint');
      if (queryParams != null && queryParams.isNotEmpty) {
        uri = uri.replace(queryParameters: queryParams);
      }

      final response =
          await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));

      if (response.statusCode == 401 && !endpoint.contains('/auth/')) {
        final refreshed = await tryRefreshToken();
        if (refreshed) {
          final retryResponse =
              await http.get(uri, headers: _headers()).timeout(const Duration(seconds: 20));
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } catch (e) {
      return _handleException(e);
    }
  }

  /// Generic POST
  Future<ApiResponse<Map<String, dynamic>>> post(
    String endpoint, {
    dynamic body,
  }) async {
    if (!isConfigured) return _unconfiguredResponse();
    try {
      final uri = Uri.parse('$_baseUrl$endpoint');
      final response = await http
          .post(
            uri,
            headers: _headers(),
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 401 && !endpoint.contains('/auth/')) {
        final refreshed = await tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .post(
                uri,
                headers: _headers(),
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(const Duration(seconds: 60));
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } catch (e) {
      return _handleException(e);
    }
  }

  /// Generic PATCH
  Future<ApiResponse<Map<String, dynamic>>> patch(
    String endpoint, {
    dynamic body,
  }) async {
    if (!isConfigured) return _unconfiguredResponse();
    try {
      final uri = Uri.parse('$_baseUrl$endpoint');
      final response = await http
          .patch(
            uri,
            headers: _headers(),
            body: body != null ? jsonEncode(body) : null,
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode == 401 && !endpoint.contains('/auth/')) {
        final refreshed = await tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .patch(
                uri,
                headers: _headers(),
                body: body != null ? jsonEncode(body) : null,
              )
              .timeout(const Duration(seconds: 20));
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } catch (e) {
      return _handleException(e);
    }
  }

  /// Cross-platform Multipart Bytes Upload (works identically on Web & Android)
  Future<ApiResponse<Map<String, dynamic>>> uploadBytes(
    String endpoint, {
    required Uint8List bytes,
    required String filename,
    required String fieldName,
    Map<String, String>? extraFields,
  }) async {
    if (!isConfigured) return _unconfiguredResponse();
    try {
      final uri = Uri.parse('$_baseUrl$endpoint');
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(_headers(isMultipart: true));

      if (extraFields != null) {
        request.fields.addAll(extraFields);
      }

      request.files.add(
        http.MultipartFile.fromBytes(fieldName, bytes, filename: filename),
      );

      final streamed = await request.send().timeout(const Duration(seconds: 45));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode == 401 && !endpoint.contains('/auth/')) {
        final refreshed = await tryRefreshToken();
        if (refreshed) {
          return await uploadBytes(
            endpoint,
            bytes: bytes,
            filename: filename,
            fieldName: fieldName,
            extraFields: extraFields,
          );
        }
      }

      return _handleResponse(response);
    } catch (e) {
      return _handleException(e);
    }
  }

  /// Download raw bytes (PDF/JSON/CSV/Image) with authenticated JWT headers
  Future<Uint8List> downloadBytes(String endpoint) async {
    if (!isConfigured) {
      throw Exception('Backend API URL is not configured.');
    }
    final uri = Uri.parse('$_baseUrl$endpoint');
    var response = await http
        .get(uri, headers: authHeaders)
        .timeout(const Duration(seconds: 30));

    if (response.statusCode == 401) {
      final refreshed = await tryRefreshToken();
      if (refreshed) {
        response = await http
            .get(uri, headers: authHeaders)
            .timeout(const Duration(seconds: 30));
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw Exception('Download failed (HTTP ${response.statusCode})');
  }

  ApiResponse<Map<String, dynamic>> _handleResponse(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      final isSuccess = response.statusCode >= 200 && response.statusCode < 300;

      if (decoded is Map<String, dynamic>) {
        dynamic payload = decoded.containsKey('data') ? decoded['data'] : decoded;
        Map<String, dynamic>? normalizedData;
        if (payload is Map<String, dynamic>) {
          normalizedData = payload;
        } else if (payload is List) {
          normalizedData = {'items': payload};
        } else {
          normalizedData = decoded;
        }
        return ApiResponse<Map<String, dynamic>>(
          success: isSuccess && (decoded['success'] ?? true),
          data: normalizedData,
          message: decoded['message'] ?? (isSuccess ? 'Success' : 'Request failed'),
          errorCode: decoded['error_code'] ??
              decoded['error']?['code'] ??
              (isSuccess ? null : 'HTTP_${response.statusCode}'),
          statusCode: response.statusCode,
        );
      }

      return ApiResponse<Map<String, dynamic>>(
        success: isSuccess,
        data: {'result': decoded},
        message: isSuccess ? 'Success' : 'Request failed',
        statusCode: response.statusCode,
      );
    } catch (_) {
      return ApiResponse<Map<String, dynamic>>(
        success: response.statusCode >= 200 && response.statusCode < 300,
        data: {'raw': response.body},
        message: response.reasonPhrase ?? 'Error',
        statusCode: response.statusCode,
      );
    }
  }

  ApiResponse<Map<String, dynamic>> _handleException(dynamic e) {
    final isNetwork = e is TimeoutException || e is http.ClientException;
    return ApiResponse<Map<String, dynamic>>(
      success: false,
      message: isNetwork
          ? 'Network gateway unreachable. Check your backend connection and try again.'
          : 'Service error: ${e.toString()}',
      errorCode: isNetwork ? 'OFFLINE_MODE' : 'CLIENT_EXCEPTION',
      statusCode: 0,
    );
  }
}
