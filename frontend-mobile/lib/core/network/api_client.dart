import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:face_app/core/config/app_config.dart';

import 'api_exception.dart';

/// Devolve o token atual (ou null). Será usado quando o login existir.
typedef AuthTokenProvider = Future<String?> Function();

class ApiClient {
  ApiClient({Dio? dio, AuthTokenProvider? tokenProvider})
      : _dio = dio ??
      Dio(
        BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: AppConfig.connectTimeout,
          receiveTimeout: AppConfig.receiveTimeout,
          contentType: Headers.jsonContentType,
          headers: {'Accept': 'application/json'},
        ),
      ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await tokenProvider?.call();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }

          _log('→ ${options.method} ${options.uri}');
          handler.next(options);
        },
        onResponse: (response, handler) {
          _log('← ${response.statusCode} ${response.requestOptions.uri}');
          handler.next(response);
        },
        onError: (error, handler) {
          _log('✗ ${error.type.name} ${error.requestOptions.uri} '
              'status=${error.response?.statusCode} body=${error.response?.data}');

          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;
  static const _logName = 'Api';

  Future<Map<String, dynamic>> post(
      String path, {
        required Map<String, dynamic> body,
      }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      final data = response.data;
      if (data == null) {
        throw const ApiException(ApiFailure.unknown, details: 'Resposta vazia');
      }
      return data;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  /// GET genérico. Retorna `dynamic` porque o backend pode responder com
  /// uma lista direta (ex.: listagem de measurements) ou um mapa (ex.:
  /// paginação DRF no formato `{count, results: [...]}`).
  Future<dynamic> get(
      String path, {
        Map<String, dynamic>? queryParameters,
      }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      final data = response.data;
      if (data == null) {
        throw const ApiException(ApiFailure.unknown, details: 'Resposta vazia');
      }
      return data;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  ApiException _map(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(ApiFailure.timeout, details: e.message);
      case DioExceptionType.connectionError:
        return ApiException(ApiFailure.noConnection, details: e.message);
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        final failure = (code == 401 || code == 403)
            ? ApiFailure.unauthorized
            : (code == 400 || code == 422)
            ? ApiFailure.validation
            : code >= 500
            ? ApiFailure.server
            : ApiFailure.unknown;
        return ApiException(failure, statusCode: code, details: e.response?.data);
      default:
        return ApiException(ApiFailure.unknown, details: e.message);
    }
  }

  void _log(String message) => developer.log(message, name: _logName);
}