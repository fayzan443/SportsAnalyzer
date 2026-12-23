import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/api_errors.dart';
import '../services/api_client.dart';
import '../services/app_session_storage.dart';

class RegisterResult {
  const RegisterResult({required this.success, this.devOtp, this.devMode = false});
  final bool success;
  final String? devOtp;
  final bool devMode;
}

class AuthProvider extends ChangeNotifier {
  AuthProvider({ApiClient? api, AppSessionStorage? session})
      : _api = api ?? ApiClient(),
        _session = session ?? AppSessionStorage();

  final ApiClient _api;
  final AppSessionStorage _session;
  Map<String, dynamic>? _user;
  bool _loading = false;
  String? _error;
  bool _initialized = false;
  String? _resumeRoute;

  Map<String, dynamic>? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get onboardingCompleted => _user?['onboarding_completed'] == true;
  bool get loading => _loading;
  String? get error => _error;
  bool get initialized => _initialized;
  String? get resumeRoute => _resumeRoute;

  Future<bool> updateProfile(Map<String, dynamic> body) async {
    try {
      final resp = await _api.patch('/users/me', body);
      if (resp.statusCode == 200) {
        _user = decodeApiJson(resp.body) as Map<String, dynamic>;
        if (body['onboarding_completed'] == true) {
          await _session.clearOnboarding();
          _resumeRoute = '/home';
        } else {
          await _refreshResumeRoute();
        }
        notifyListeners();
        return true;
      }
      try {
        final err = decodeApiJson(resp.body);
        _error = parseApiError(err, fallback: 'Profile update failed (HTTP ${resp.statusCode})');
      } catch (_) {
        _error = 'Profile update failed (HTTP ${resp.statusCode})';
      }
      notifyListeners();
      return false;
    } catch (e) {
      _error = _networkErrorMessage(e);
      notifyListeners();
      return false;
    }
  }

  Future<void> init() async {
    try {
      final resp = await _api.get('/users/me');
      if (resp.statusCode == 200) {
        _user = jsonDecode(resp.body) as Map<String, dynamic>;
        await _refreshResumeRoute();
      }
    } catch (_) {}
    _initialized = true;
    notifyListeners();
  }

  Future<void> _refreshResumeRoute() async {
    if (_user == null) {
      _resumeRoute = null;
      return;
    }
    if (_user!['onboarding_completed'] == true) {
      final last = await _session.getLastRoute();
      _resumeRoute = (last != null && AppSessionStorage.isShellRoute(last)) ? last : '/home';
      return;
    }
    final step = await _session.getOnboardingStep();
    _resumeRoute = AppSessionStorage.resolveOnboardingRoute(_user!, step);
  }

  Future<void> saveLastRoute(String route) => _session.saveLastRoute(route);

  Future<bool> login(String email, String password) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.post('/auth/login', {'email': email, 'password': password}, auth: false);
      if (resp.statusCode == 200) {
        final data = decodeApiJson(resp.body) as Map<String, dynamic>;
        await _api.saveTokens(data['access_token'], data['refresh_token']);
        _user = data['user'] as Map<String, dynamic>;
        await _refreshResumeRoute();
        _loading = false;
        notifyListeners();
        return true;
      }
      if (resp.statusCode == 408) {
        _error = 'Login timed out. Check your connection and try again.';
        _loading = false;
        notifyListeners();
        return false;
      }
      final err = decodeApiJson(resp.body, fallbackMessage: 'Login failed (HTTP ${resp.statusCode})');
      _error = parseApiError(err, fallback: 'Login failed (HTTP ${resp.statusCode})');
      if (_error == 'Email not verified') {
        _error = 'Email not verified. Check your inbox for the OTP code.';
      }
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return false;
  }

  Future<RegisterResult> register(String email, String password, String name) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.post('/auth/register', {'email': email, 'password': password, 'name': name}, auth: false);
      _loading = false;
      if (resp.statusCode == 200) {
        final data = decodeApiJson(resp.body) as Map<String, dynamic>;
        notifyListeners();
        return RegisterResult(
          success: true,
          devOtp: data['dev_otp'] as String?,
          devMode: data['dev_mode'] == true,
        );
      }
      final err = decodeApiJson(resp.body);
      _error = parseApiError(err, fallback: 'Registration failed');
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return const RegisterResult(success: false);
  }

  String _networkErrorMessage(Object e) {
    final text = e.toString();
    if (text.contains('returned a web page') || text.contains('Wrong API URL')) {
      return text.replaceFirst('FormatException: ', '');
    }
    if (text.contains('DOCTYPE') || text.contains('FormatException')) {
      return 'Could not reach the server. Check your internet connection and try again.';
    }
    if (e is http.ClientException || text.contains('Failed to fetch') || text.contains('SocketException')) {
      return 'Network error. Check your connection and try again.';
    }
    return text;
  }

  Future<RegisterResult> resendOtp(String email) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.post('/auth/resend-otp', {'email': email.trim()}, auth: false);
      _loading = false;
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        notifyListeners();
        return RegisterResult(
          success: true,
          devOtp: data['dev_otp'] as String?,
          devMode: data['dev_mode'] == true,
        );
      }
      if (resp.statusCode == 404) {
        _error = 'Resend is unavailable — restart the API server (run.ps1) and try again.';
      } else {
        final err = jsonDecode(resp.body);
        _error = parseApiError(err, fallback: 'Could not resend code');
      }
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return const RegisterResult(success: false);
  }

  Future<bool> verifyOtp(String email, String otp) async {
    _error = null;
    final resp = await _api.post('/auth/verify-otp', {'email': email, 'otp_code': otp}, auth: false);
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      await _api.saveTokens(data['access_token'], data['refresh_token']);
      _user = data['user'] as Map<String, dynamic>;
      await _session.setOnboardingStep(AppSessionStorage.stepGoals);
      await _refreshResumeRoute();
      notifyListeners();
      return true;
    }
    try {
      final err = jsonDecode(resp.body);
      _error = parseApiError(err, fallback: 'Invalid or expired code');
    } catch (_) {
      _error = 'Invalid or expired code';
    }
    notifyListeners();
    return false;
  }

  Future<bool> googleLogin(String idToken) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.post('/auth/google', {'id_token': idToken}, auth: false);
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        await _api.saveTokens(data['access_token'], data['refresh_token']);
        _user = data['user'] as Map<String, dynamic>;
        await _refreshResumeRoute();
        _loading = false;
        notifyListeners();
        return true;
      }
      final err = jsonDecode(resp.body);
      _error = parseApiError(err, fallback: 'Google sign-in failed');
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return false;
  }

  Future<bool> appleLogin(String idToken) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.post('/auth/apple', {'id_token': idToken}, auth: false);
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        await _api.saveTokens(data['access_token'], data['refresh_token']);
        _user = data['user'] as Map<String, dynamic>;
        await _refreshResumeRoute();
        _loading = false;
        notifyListeners();
        return true;
      }
      final err = jsonDecode(resp.body);
      _error = parseApiError(err, fallback: 'Apple sign-in failed');
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return false;
  }

  Future<bool> deleteAccount() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final resp = await _api.delete('/users/me');
      if (resp.statusCode == 200) {
        await _api.clearTokens();
        _user = null;
        _resumeRoute = null;
        _loading = false;
        notifyListeners();
        return true;
      }
      try {
        final err = decodeApiJson(resp.body);
        _error = parseApiError(err, fallback: 'Account deletion failed');
      } catch (_) {
        _error = 'Account deletion failed (HTTP ${resp.statusCode})';
      }
    } catch (e) {
      _error = _networkErrorMessage(e);
    }
    _loading = false;
    notifyListeners();
    return false;
  }

  Future<void> logout() async {
    try {
      final refresh = await _api.refreshToken;
      if (refresh != null) {
        await _api.post('/auth/logout', {'refresh_token': refresh}, auth: false);
      }
    } catch (_) {}
    await _api.clearTokens();
    _user = null;
    _resumeRoute = null;
    notifyListeners();
  }
}
