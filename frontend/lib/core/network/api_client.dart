import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HttpException;
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'api_exceptions.dart';

/// Reusable HTTP API client for Nyaya Mitra.
/// Wraps [http.Client] with timeout handling, safe JSON parsing, and typed exception mapping.
class ApiClient {
  final http.Client _client;
  final AppConfig config;
  final bool _isCustomClient;

  ApiClient({http.Client? client, AppConfig? config})
    : _client = client ?? http.Client(),
      config = config ?? AppConfig.fromEnvironment(),
      _isCustomClient = client != null;

  /// Executes an HTTP GET request to [endpoint].
  Future<T> get<T>(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) {
    return _sendRequest(
      method: 'GET',
      endpoint: endpoint,
      queryParameters: queryParameters,
      headers: headers,
      fromJson: fromJson,
    );
  }

  /// Executes an HTTP POST request to [endpoint] with an optional JSON [body].
  Future<T> post<T>(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) {
    return _sendRequest(
      method: 'POST',
      endpoint: endpoint,
      queryParameters: queryParameters,
      body: body,
      headers: headers,
      fromJson: fromJson,
    );
  }

  /// Executes an HTTP PATCH request to [endpoint] with an optional JSON [body].
  Future<T> patch<T>(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) {
    return _sendRequest(
      method: 'PATCH',
      endpoint: endpoint,
      queryParameters: queryParameters,
      body: body,
      headers: headers,
      fromJson: fromJson,
    );
  }

  /// Executes an HTTP DELETE request to [endpoint] with an optional JSON [body].
  Future<T> delete<T>(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? queryParameters,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) {
    return _sendRequest(
      method: 'DELETE',
      endpoint: endpoint,
      queryParameters: queryParameters,
      body: body,
      headers: headers,
      fromJson: fromJson,
    );
  }

  Future<T> _sendRequest<T>({
    required String method,
    required String endpoint,
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? body,
    Map<String, String>? headers,
    required T Function(dynamic json) fromJson,
  }) async {
    final uri = config.buildUri(endpoint, queryParameters);
    final mergedHeaders = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json',
      ...?headers,
    };

    try {
      final Future<http.Response> pendingResponse;
      final encodedBody = body != null ? jsonEncode(body) : null;

      switch (method) {
        case 'GET':
          pendingResponse = _client.get(uri, headers: mergedHeaders);
        case 'POST':
          pendingResponse = _client.post(
            uri,
            headers: mergedHeaders,
            body: encodedBody,
          );
        case 'PATCH':
          pendingResponse = _client.patch(
            uri,
            headers: mergedHeaders,
            body: encodedBody,
          );
        case 'DELETE':
          pendingResponse = _client.delete(
            uri,
            headers: mergedHeaders,
            body: encodedBody,
          );
        default:
          throw ArgumentError.value(
            method,
            'method',
            'Unsupported HTTP method',
          );
      }

      final response = await pendingResponse.timeout(
        config.timeout,
        onTimeout: () => throw const ApiTimeoutException(),
      );

      return _handleResponse<T>(response, fromJson);
    } on ApiException {
      rethrow;
    } on SocketException {
      throw const NetworkException(
        'Unable to connect to the legal database server. Please verify the backend service is running.',
      );
    } on HttpException {
      throw const NetworkException(
        'A communication error occurred with the legal database server. Please try again.',
      );
    } on http.ClientException {
      throw const NetworkException(
        'Unable to connect to the legal database server. Please verify the backend service is running.',
      );
    } on FormatException catch (e) {
      throw MalformedResponseException(
        'Unable to parse response JSON: ${e.message}',
      );
    } on TimeoutException {
      throw const ApiTimeoutException();
    } catch (e) {
      throw ApiException(
        'An unexpected error occurred while communicating with the server. Please try again.',
        details: e.toString(),
      );
    }
  }

  T _handleResponse<T>(
    http.Response response,
    T Function(dynamic json) fromJson,
  ) {
    final statusCode = response.statusCode;

    dynamic decodedBody;
    String rawBodyString = '';
    try {
      if (response.bodyBytes.isNotEmpty) {
        rawBodyString = utf8.decode(response.bodyBytes);
        if (rawBodyString.trim().isNotEmpty) {
          decodedBody = jsonDecode(rawBodyString);
        }
      }
    } on FormatException catch (e) {
      if (statusCode >= 200 && statusCode < 300) {
        throw MalformedResponseException(
          'Failed to parse success JSON response: ${e.message}',
          details: rawBodyString,
        );
      }
    }

    String errorMessage = 'Request failed with status $statusCode';
    if (decodedBody is Map && decodedBody.containsKey('detail')) {
      final detail = decodedBody['detail'];
      if (detail is String) {
        errorMessage = detail;
      } else if (detail is List) {
        errorMessage = detail
            .map((e) => e is Map ? (e['msg'] ?? e.toString()) : e.toString())
            .join('; ');
      }
    }

    if (statusCode >= 200 && statusCode < 300) {
      if (decodedBody == null) {
        throw const MalformedResponseException('Empty response body received');
      }
      try {
        return fromJson(decodedBody);
      } catch (e) {
        if (e is ApiException) rethrow;
        throw MalformedResponseException(
          'Failed to map response to model: $e',
          details: decodedBody,
        );
      }
    }

    switch (statusCode) {
      case 400:
        throw BadRequestException(errorMessage, details: decodedBody);
      case 401:
        throw UnauthorizedException(errorMessage, details: decodedBody);
      case 403:
        throw ForbiddenException(errorMessage, details: decodedBody);
      case 404:
        throw NotFoundException(errorMessage, details: decodedBody);
      case 422:
        throw ValidationException(errorMessage, details: decodedBody);
      case 429:
        throw RateLimitException(errorMessage, details: decodedBody);
      default:
        if (statusCode >= 500 && statusCode < 600) {
          throw ServerException(
            errorMessage,
            statusCode: statusCode,
            details: decodedBody,
          );
        }
        throw ApiException(
          errorMessage,
          statusCode: statusCode,
          details: decodedBody,
        );
    }
  }

  void dispose() {
    if (!_isCustomClient) {
      _client.close();
    }
  }
}
