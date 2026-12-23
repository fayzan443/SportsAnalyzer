import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';

class ApiClient {
  ApiClient({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _tokenKey = 'access_token';
  static const _refreshKey = 'refresh_token';
  static const Duration timeout = Duration(seconds: 60);
  static const Duration uploadTimeout = Duration(minutes: 5);

  Future<String?> get token => _storage.read(key: _tokenKey);
  Future<String?> get refreshToken => _storage.read(key: _refreshKey);

  Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = {'Content-Type': 'application/json'};
    if (auth) {
      final t = await token;
      if (t != null) headers['Authorization'] = 'Bearer $t';
    }
    return headers;
  }

  Future<void> saveTokens(String access, String refresh) async {
    await _storage.write(key: _tokenKey, value: access);
    await _storage.write(key: _refreshKey, value: refresh);
  }

  Future<void> clearTokens() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _refreshKey);
  }

  Future<bool> _tryRefresh() async {
    final refresh = await _storage.read(key: _refreshKey);
    if (refresh == null) return false;
    final resp = await http
        .post(
          Uri.parse('${ApiConfig.baseUrl}/auth/refresh'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh_token': refresh}),
        )
        .timeout(timeout);
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      await saveTokens(data['access_token'] as String, data['refresh_token'] as String);
      return true;
    }
    return false;
  }

  Future<http.Response> _send(Future<http.Response> Function() request, {bool auth = true}) async {
    try {
      var resp = await request().timeout(timeout);
      if (auth && resp.statusCode == 401) {
        final refreshed = await _tryRefresh();
        if (refreshed) resp = await request().timeout(timeout);
      }
      return resp;
    } on TimeoutException {
      // One quick retry — mobile networks often drop the first TCP handshake.
      try {
        return await request().timeout(timeout);
      } on TimeoutException {
        return http.Response(jsonEncode({'detail': 'Request timed out'}), 408);
      }
    } on http.ClientException catch (e) {
      try {
        return await request().timeout(timeout);
      } catch (_) {
        return http.Response(jsonEncode({'detail': 'Network error: ${e.message}'}), 503);
      }
    }
  }

  Future<http.Response> get(String path, {bool auth = true}) async {
    return _send(
      () async => http.get(Uri.parse('${ApiConfig.baseUrl}$path'), headers: await _headers(auth: auth)),
      auth: auth,
    );
  }

  Future<http.Response> post(String path, Map<String, dynamic> body, {bool auth = true}) async {
    return _send(
      () async => http.post(
        Uri.parse('${ApiConfig.baseUrl}$path'),
        headers: await _headers(auth: auth),
        body: jsonEncode(body),
      ),
      auth: auth,
    );
  }

  Future<http.Response> patch(String path, Map<String, dynamic> body) async {
    return _send(
      () async => http.patch(
        Uri.parse('${ApiConfig.baseUrl}$path'),
        headers: await _headers(),
        body: jsonEncode(body),
      ),
    );
  }

  Future<http.Response> delete(String path, {bool auth = true}) async {
    return _send(() async => http.delete(Uri.parse('${ApiConfig.baseUrl}$path'), headers: await _headers(auth: auth)), auth: auth);
  }
}
