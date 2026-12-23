import 'package:flutter/material.dart';

import '../models/pose_model.dart';

/// Draws pose skeletons. When [userDest]/[refDest] are set, each body is mapped
/// into its own video fitted rect (correct aspect). Colors use form-space error.
class PoseSkeletonPainter extends CustomPainter {
  PoseSkeletonPainter({
    required this.referencePose,
    required this.userPose,
    this.showReference = true,
    this.showUser = true,
    this.showJointAngles = false,
    this.userDest,
    this.refDest,
    this.userOpacity = 1.0,
    this.refOpacity = 1.0,
  });

  final PoseLandmarks? referencePose;
  final PoseLandmarks? userPose;
  final bool showReference;
  final bool showUser;
  final bool showJointAngles;
  final Rect? userDest;
  final Rect? refDest;
  final double userOpacity;
  final double refOpacity;

  static const _refColor = Color(0xFF69F0AE);
  static const _jointRadius = 4.0;
  static const _lineWidth = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final refRect = refDest ?? full;
    final userRect = userDest ?? full;

    if (showReference && referencePose != null) {
      canvas.saveLayer(refRect, Paint()..color = Colors.white.withValues(alpha: refOpacity));
      _drawSkeleton(canvas, refRect, referencePose!, _refColor, _refColor);
      canvas.restore();
    }
    if (showUser && userPose != null && referencePose != null) {
      canvas.saveLayer(userRect, Paint()..color = Colors.white.withValues(alpha: userOpacity));
      _drawUserSkeleton(canvas, userRect, userPose!, referencePose!);
      canvas.restore();
    } else if (showUser && userPose != null) {
      canvas.saveLayer(userRect, Paint()..color = Colors.white.withValues(alpha: userOpacity));
      _drawSkeleton(canvas, userRect, userPose!, const Color(0xFF40C4FF), const Color(0xFF40C4FF));
      canvas.restore();
    }
    if (showJointAngles && userPose != null) {
      _drawAngleLabel(canvas, userRect, userPose!, 25, 'LK');
      _drawAngleLabel(canvas, userRect, userPose!, 26, 'RK');
    }
  }

  void _drawAngleLabel(Canvas canvas, Rect dest, PoseLandmarks pose, int kneeIdx, String label) {
    final angle = kneeIdx == 25 ? kneeAngle(pose, left: true) : kneeAngle(pose, left: false);
    if (angle == null || !_visible(pose, kneeIdx)) return;
    final pos = _map(dest, pose.points[kneeIdx]);
    final tp = TextPainter(
      text: TextSpan(text: '$label ${angle.toStringAsFixed(0)}°', style: const TextStyle(color: Colors.white, fontSize: 9)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, pos + const Offset(4, -12));
  }

  Offset _map(Rect dest, Offset p) => Offset(dest.left + p.dx * dest.width, dest.top + p.dy * dest.height);

  bool _visible(PoseLandmarks pose, int i) =>
      i < pose.visibilities.length && pose.visibilities[i] > 0.35 && pose.points[i] != Offset.zero;

  void _drawSkeleton(Canvas canvas, Rect dest, PoseLandmarks pose, Color lineColor, Color jointColor) {
    final paint = Paint()
      ..strokeWidth = _lineWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final (a, b) in PoseLandmarks.connections) {
      if (!_visible(pose, a) || !_visible(pose, b)) continue;
      paint.color = lineColor;
      canvas.drawLine(_map(dest, pose.points[a]), _map(dest, pose.points[b]), paint);
    }

    final dot = Paint()..style = PaintingStyle.fill;
    for (final i in PoseLandmarks.trackedJoints) {
      if (!_visible(pose, i)) continue;
      dot.color = jointColor;
      canvas.drawCircle(_map(dest, pose.points[i]), _jointRadius, dot);
    }
  }

  void _drawUserSkeleton(Canvas canvas, Rect dest, PoseLandmarks user, PoseLandmarks ref) {
    final paint = Paint()
      ..strokeWidth = _lineWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final (a, b) in PoseLandmarks.connections) {
      if (!_visible(user, a) || !_visible(user, b)) continue;
      final distA = _visible(ref, a) ? formLandmarkDistance(user, ref, a) : 0.4;
      final distB = _visible(ref, b) ? formLandmarkDistance(user, ref, b) : 0.4;
      paint.color = matchColorForDistance((distA + distB) / 2);
      canvas.drawLine(_map(dest, user.points[a]), _map(dest, user.points[b]), paint);
    }

    final dot = Paint()..style = PaintingStyle.fill;
    for (final i in PoseLandmarks.trackedJoints) {
      if (!_visible(user, i)) continue;
      final dist = _visible(ref, i) ? formLandmarkDistance(user, ref, i) : 0.4;
      dot.color = matchColorForDistance(dist);
      canvas.drawCircle(_map(dest, user.points[i]), _jointRadius + 1, dot);
    }
  }

  @override
  bool shouldRepaint(covariant PoseSkeletonPainter oldDelegate) =>
      oldDelegate.referencePose != referencePose ||
      oldDelegate.userPose != userPose ||
      oldDelegate.showReference != showReference ||
      oldDelegate.showUser != showUser ||
      oldDelegate.showJointAngles != showJointAngles ||
      oldDelegate.userDest != userDest ||
      oldDelegate.refDest != refDest ||
      oldDelegate.userOpacity != userOpacity ||
      oldDelegate.refOpacity != refOpacity;
}
