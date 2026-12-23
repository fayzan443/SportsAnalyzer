import 'dart:math' as math;
import 'dart:ui';

/// MediaPipe BlazePose 33-landmark indices used for skeleton drawing.
class PoseLandmarks {
  PoseLandmarks(this.timestamp, this.points, this.visibilities);

  final double timestamp;
  final List<Offset> points;
  final List<double> visibilities;

  static const connections = <(int, int)>[
    (11, 12),
    (11, 13),
    (13, 15),
    (12, 14),
    (14, 16),
    (11, 23),
    (12, 24),
    (23, 24),
    (23, 25),
    (25, 27),
    (24, 26),
    (26, 28),
    (0, 11),
    (0, 12),
  ];

  static const trackedJoints = [11, 12, 13, 14, 15, 16, 23, 24, 25, 26, 27, 28];

  factory PoseLandmarks.fromJson(Map<String, dynamic> json) {
    final raw = json['landmarks'] as List? ?? [];
    final points = <Offset>[];
    final vis = <double>[];
    for (final item in raw) {
      if (item is List && item.length >= 2) {
        points.add(Offset((item[0] as num).toDouble(), (item[1] as num).toDouble()));
        vis.add(item.length > 2 ? (item[2] as num).toDouble() : 1.0);
      }
    }
    while (points.length < 33) {
      points.add(Offset.zero);
      vis.add(0);
    }
    return PoseLandmarks((json['timestamp'] as num?)?.toDouble() ?? 0, points, vis);
  }
}

List<PoseLandmarks> parsePoseSequence(dynamic data) {
  if (data is! List) return [];
  return data.whereType<Map>().map((e) => PoseLandmarks.fromJson(Map<String, dynamic>.from(e))).toList();
}

/// Binary-search nearest pose index by video timestamp (seconds).
int poseIndexForTimestamp(List<PoseLandmarks> poses, double timeSec) {
  if (poses.isEmpty) return 0;
  if (poses.length == 1) return 0;
  var lo = 0;
  var hi = poses.length - 1;
  if (timeSec <= poses.first.timestamp) return 0;
  if (timeSec >= poses.last.timestamp) return hi;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (poses[mid].timestamp < timeSec) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo <= 0) return 0;
  final prev = poses[lo - 1];
  final next = poses[lo];
  return (timeSec - prev.timestamp).abs() <= (next.timestamp - timeSec).abs() ? lo - 1 : lo;
}

/// Legacy progress (0–1) mapping — prefer [poseIndexForTimestamp] when duration is known.
int poseIndexForProgress(List<PoseLandmarks> poses, double progress) {
  if (poses.isEmpty) return 0;
  final p = progress.clamp(0.0, 1.0);
  if (poses.length == 1) return 0;
  final t0 = poses.first.timestamp;
  final t1 = poses.last.timestamp;
  if (t1 > t0) {
    return poseIndexForTimestamp(poses, t0 + p * (t1 - t0));
  }
  return (p * (poses.length - 1)).round().clamp(0, poses.length - 1);
}

/// Map user pose index → reference pose index via DTW alignment path.
int refIndexForUserIdx(List<Map<String, dynamic>> alignment, int userIdx, {int fallback = 0}) {
  return DtwAlignmentLookup(alignment).refFor(userIdx, fallback: fallback);
}

/// Precomputed user_idx → ref_idx lookup (avoids scanning the DTW path every tick).
class DtwAlignmentLookup {
  DtwAlignmentLookup(List<Map<String, dynamic>> alignment) : _map = _build(alignment);

  final List<int> _map;

  static List<int> _build(List<Map<String, dynamic>> alignment) {
    if (alignment.isEmpty) return const [];
    var maxUi = 0;
    for (final pair in alignment) {
      final ui = (pair['user_idx'] as num?)?.toInt() ?? 0;
      if (ui > maxUi) maxUi = ui;
    }
    final map = List<int>.filled(maxUi + 1, 0);
    final filled = List<bool>.filled(maxUi + 1, false);
    for (final pair in alignment) {
      final ui = (pair['user_idx'] as num?)?.toInt() ?? 0;
      final ri = (pair['ref_idx'] as num?)?.toInt() ?? 0;
      if (ui >= 0 && ui < map.length) {
        map[ui] = ri;
        filled[ui] = true;
      }
    }
    // Nearest-neighbor fill for gaps (matches previous linear-scan semantics)
    for (var i = 0; i < map.length; i++) {
      if (filled[i]) continue;
      var bestDist = 1 << 30;
      var bestRi = 0;
      for (final pair in alignment) {
        final ui = (pair['user_idx'] as num?)?.toInt() ?? 0;
        final dist = (ui - i).abs();
        if (dist < bestDist) {
          bestDist = dist;
          bestRi = (pair['ref_idx'] as num?)?.toInt() ?? 0;
        }
      }
      map[i] = bestRi;
    }
    return map;
  }

  int refFor(int userIdx, {int fallback = 0}) {
    if (_map.isEmpty) return fallback;
    if (userIdx < 0) return _map.first;
    if (userIdx >= _map.length) return _map.last;
    return _map[userIdx];
  }
}

/// Map playback progress to reference pose index using DTW alignment path.
int refIndexForProgress(List<Map<String, dynamic>> alignment, List<PoseLandmarks> userPoses, double progress) {
  if (userPoses.isEmpty) return 0;
  final userIdx = poseIndexForProgress(userPoses, progress);
  if (alignment.isEmpty) return userIdx.clamp(0, userPoses.length - 1);
  return refIndexForUserIdx(alignment, userIdx, fallback: userIdx);
}

double refTimeForUserTime({
  required List<PoseLandmarks> userPoses,
  required List<PoseLandmarks> refPoses,
  required List<Map<String, dynamic>> alignment,
  required double userTimeSec,
  DtwAlignmentLookup? lookup,
}) {
  if (refPoses.isEmpty) return 0;
  if (userPoses.isEmpty || alignment.isEmpty) {
    final uDur = userPoses.isEmpty ? 1.0 : math.max(0.001, userPoses.last.timestamp - userPoses.first.timestamp);
    final rDur = math.max(0.001, refPoses.last.timestamp - refPoses.first.timestamp);
    final p = userPoses.isEmpty ? 0.0 : ((userTimeSec - userPoses.first.timestamp) / uDur).clamp(0.0, 1.0);
    return refPoses.first.timestamp + p * rDur;
  }
  final ui = poseIndexForTimestamp(userPoses, userTimeSec);
  final ri = (lookup ?? DtwAlignmentLookup(alignment)).refFor(ui, fallback: 0).clamp(0, refPoses.length - 1);
  return refPoses[ri].timestamp;
}

/// Hip-centered, torso-scaled landmarks for form-space comparison (matches backend normalize idea).
List<Offset> normalizedFormPoints(PoseLandmarks pose) {
  final pts = pose.points;
  if (pts.length < 29) return List<Offset>.filled(33, Offset.zero);
  final hip = Offset(
    (pts[23].dx + pts[24].dx) / 2,
    (pts[23].dy + pts[24].dy) / 2,
  );
  final shoulder = Offset(
    (pts[11].dx + pts[12].dx) / 2,
    (pts[11].dy + pts[12].dy) / 2,
  );
  var torso = (shoulder - hip).distance;
  if (torso < 1e-6) torso = 1.0;
  return [
    for (final p in pts) Offset((p.dx - hip.dx) / torso, (p.dy - hip.dy) / torso),
  ];
}

double formLandmarkDistance(PoseLandmarks user, PoseLandmarks ref, int index) {
  final un = normalizedFormPoints(user);
  final rn = normalizedFormPoints(ref);
  if (index >= un.length || index >= rn.length) return 0.25;
  return (un[index] - rn[index]).distance;
}

double? kneeAngle(PoseLandmarks? pose, {required bool left}) {
  if (pose == null) return null;
  final hip = left ? 23 : 24;
  final knee = left ? 25 : 26;
  final ankle = left ? 27 : 28;
  if (pose.visibilities[hip] < 0.35 || pose.visibilities[knee] < 0.35) return null;
  final a = pose.points[hip];
  final b = pose.points[knee];
  final c = pose.points[ankle];
  final ab = a - b;
  final cb = c - b;
  final dot = ab.dx * cb.dx + ab.dy * cb.dy;
  final mag = ab.distance * cb.distance;
  if (mag < 1e-6) return null;
  final cos = (dot / mag).clamp(-1.0, 1.0);
  return (180 - (math.acos(cos) * 180 / math.pi)).abs();
}

/// Thresholds tuned for hip-normalized form space (not raw screen Δxy).
Color matchColorForDistance(double distance) {
  if (distance < 0.18) return const Color(0xFF00E676);
  if (distance < 0.38) return const Color(0xFFFF9100);
  return const Color(0xFFFF5252);
}

Color matchColorForPct(double matchPct) {
  if (matchPct >= 70) return const Color(0xFF00E676);
  if (matchPct >= 45) return const Color(0xFFFF9100);
  return const Color(0xFFFF5252);
}

double landmarkDistance(Offset a, Offset b) => (a - b).distance;

/// Fitted contain rect for a video of [videoSize] inside [bounds].
Rect fittedVideoRect(Size bounds, Size videoSize) {
  if (bounds.isEmpty || videoSize.isEmpty) return Offset.zero & bounds;
  final aspect = videoSize.width / videoSize.height;
  double w = bounds.width;
  double h = bounds.height;
  if (w / h > aspect) {
    w = h * aspect;
  } else {
    h = w / aspect;
  }
  final left = (bounds.width - w) / 2;
  final top = (bounds.height - h) / 2;
  return Rect.fromLTWH(left, top, w, h);
}
