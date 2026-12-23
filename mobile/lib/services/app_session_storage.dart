import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists onboarding progress and last app route for resume.
class AppSessionStorage {
  static const _onboardingStep = 'onboarding_step';
  static const _analysisContext = 'analysis_context';
  static const _lastRoute = 'last_route';
  static const _inFlightAnalysis = 'in_flight_analysis_id';

  static const stepGoals = 'goals';
  static const stepSport = 'sport';
  static const stepVideo = 'video';

  static final _shellRoutes = {
    '/home',
    '/library',
    '/progress',
    '/profile',
    '/analyze/sport',
    '/analyze/video',
    '/analyze/keyframes',
  };

  static bool isShellRoute(String route) {
    if (_shellRoutes.contains(route)) return true;
    if (route.startsWith('/analyze/processing/')) return true;
    if (route.startsWith('/report/')) return true;
    return false;
  }

  Future<void> setInFlightAnalysisId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_inFlightAnalysis, id);
  }

  Future<String?> getInFlightAnalysisId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_inFlightAnalysis);
  }

  Future<void> clearInFlightAnalysisId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_inFlightAnalysis);
  }

  Future<void> setOnboardingStep(String step) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_onboardingStep, step);
  }

  Future<String?> getOnboardingStep() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_onboardingStep);
  }

  Future<void> saveAnalysisContext(Map<String, dynamic> ctx) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_analysisContext, jsonEncode(ctx));
  }

  Future<Map<String, dynamic>?> getAnalysisContext() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_analysisContext);
    if (raw == null || raw.isEmpty) return null;
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  Future<void> saveLastRoute(String route) async {
    if (!isShellRoute(route)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastRoute, route);
  }

  Future<String?> getLastRoute() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastRoute);
  }

  Future<void> clearOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_onboardingStep);
    await prefs.remove(_analysisContext);
  }

  /// Resolve first-time onboarding resume path from API user + local step.
  static String resolveOnboardingRoute(Map<String, dynamic> user, String? localStep) {
    final goals = (user['training_goals'] as List?) ?? [];
    final sportIds = (user['sport_preference_ids'] as List?) ?? [];

    if (localStep == stepVideo || sportIds.isNotEmpty) {
      return '/analyze/video';
    }
    if (localStep == stepSport || goals.isNotEmpty) {
      return '/onboarding/sport';
    }
    return '/onboarding/goals';
  }
}
