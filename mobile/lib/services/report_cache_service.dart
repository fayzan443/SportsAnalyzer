import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Cache score summary for offline reading — never stores huge pose JSON.
class ReportCacheService {
  static const _keyPrefix = 'cached_report_';
  static const _lastKey = 'last_report_id';

  /// Persist a slim score/narrative summary (strips pose / visual blobs).
  Future<void> cacheReport(String reportId, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_keyPrefix$reportId', jsonEncode(_slimSummary(data)));
    await prefs.setString(_lastKey, reportId);
  }

  /// Visual blocks (poses, DTW) must not be written to SharedPreferences.
  Future<void> cacheVisualSummary(String reportId, Map<String, dynamic> visual) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_keyPrefix${reportId}_visual', jsonEncode(_slimVisual(visual)));
  }

  Future<Map<String, dynamic>?> getCachedReport(String reportId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_keyPrefix$reportId');
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>?> getCachedVisual(String reportId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_keyPrefix${reportId}_visual');
    if (raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<String?> getLastReportId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastKey);
  }

  Map<String, dynamic> _slimSummary(Map<String, dynamic> data) {
    final copy = Map<String, dynamic>.from(data);
    copy.remove('pose_data');
    copy.remove('user_poses');
    copy.remove('reference_poses');
    copy.remove('dtw_alignment');
    copy.remove('frame_match_scores');
    final markers = copy['frame_markers'];
    if (markers is Map) {
      final m = Map<String, dynamic>.from(markers);
      m.remove('dtw_alignment');
      m.remove('frame_match_scores');
      m.remove('worst_moments');
      copy['frame_markers'] = m;
    }
    return copy;
  }

  Map<String, dynamic> _slimVisual(Map<String, dynamic> visual) {
    return {
      if (visual['user_video_url'] != null) 'user_video_url': visual['user_video_url'],
      if (visual['reference_video_url'] != null) 'reference_video_url': visual['reference_video_url'],
      if (visual['worst_moments'] is List)
        'worst_moments': (visual['worst_moments'] as List).take(8).toList(),
      // Pose sequences intentionally omitted — lazy-loaded from API while online.
      'poses_cached': false,
    };
  }
}
