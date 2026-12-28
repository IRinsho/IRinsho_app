import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

enum ApiFailureKind { offline, timeout, invalidAddress, connection }

class ApiFailure implements Exception {
  final ApiFailureKind kind;
  const ApiFailure(this.kind);
  @override
  String toString() => switch (kind) {
    ApiFailureKind.offline => '网络不可用',
    ApiFailureKind.timeout => '请求超时，请重试',
    ApiFailureKind.invalidAddress => '服务器地址无效',
    ApiFailureKind.connection => '连接失败，请检查服务器',
  };
}

/// A scope can be closed to cancel in-flight search requests.
class RequestScope {
  final http.Client client = http.Client();
  void close() => client.close();
}

abstract final class ApiClient {
  static Future<http.Response> get(Uri uri, {Map<String, String>? headers,
    http.Client? client, Duration timeout = const Duration(seconds: 15), int? maxBytes}) =>
      _request('GET', uri, headers: headers, client: client, timeout: timeout, maxBytes: maxBytes);

  static Future<http.Response> post(Uri uri, {Map<String, String>? headers, Object? body,
    http.Client? client, Duration timeout = const Duration(seconds: 15)}) =>
      _request('POST', uri, headers: headers, body: body, client: client, timeout: timeout);

  static Future<http.Response> delete(Uri uri, {Map<String, String>? headers,
    http.Client? client, Duration timeout = const Duration(seconds: 15)}) =>
      _request('DELETE', uri, headers: headers, client: client, timeout: timeout);

  static Future<http.Response> _request(String method, Uri uri, {Map<String, String>? headers,
    Object? body, http.Client? client, required Duration timeout, int? maxBytes}) async {
    if (!['http', 'https'].contains(uri.scheme) || uri.host.isEmpty) {
      throw const ApiFailure(ApiFailureKind.invalidAddress);
    }
    final transport = client ?? http.Client();
    try {
      final request = http.Request(method, uri);
      if (headers != null) request.headers.addAll(headers);
      if (body is String) request.body = body;
      final response = await transport.send(request).timeout(timeout);
      if (maxBytes != null) {
        if ((response.contentLength ?? 0) > maxBytes) throw const FormatException('响应内容过大');
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream.timeout(timeout)) {
          if (bytes.length + chunk.length > maxBytes) throw const FormatException('响应内容过大');
          bytes.add(chunk);
        }
        return http.Response.bytes(bytes.takeBytes(), response.statusCode, headers: response.headers,
          request: response.request, reasonPhrase: response.reasonPhrase);
      }
      return await http.Response.fromStream(response).timeout(timeout);
    } on TimeoutException {
      throw const ApiFailure(ApiFailureKind.timeout);
    } on SocketException {
      throw const ApiFailure(ApiFailureKind.offline);
    } on http.ClientException {
      throw const ApiFailure(ApiFailureKind.connection);
    } finally {
      if (client == null) transport.close();
    }
  }
}
