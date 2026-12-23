import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../core/config.dart';
import '../core/ekkou_theme.dart';
import '../models/pose_model.dart';
import 'pose_skeleton_painter.dart';

enum ComparisonViewMode { overlay, sideBySide, skeletonOnly }

/// Dual-clip comparison with DTW-synced reference seek and form-colored skeletons.
class SkeletonComparisonPlayer extends StatefulWidget {
  const SkeletonComparisonPlayer({
    super.key,
    required this.referenceVideoUrl,
    required this.userVideoUrl,
    required this.referencePoses,
    required this.userPoses,
    this.dtwAlignment = const [],
    this.worstMoments = const [],
    this.frameMatchScores = const [],
    this.height = 280,
  });

  final String referenceVideoUrl;
  final String userVideoUrl;
  final List<PoseLandmarks> referencePoses;
  final List<PoseLandmarks> userPoses;
  final List<Map<String, dynamic>> dtwAlignment;
  final List<Map<String, dynamic>> worstMoments;
  final List<Map<String, dynamic>> frameMatchScores;
  final double height;

  @override
  State<SkeletonComparisonPlayer> createState() => _SkeletonComparisonPlayerState();
}

class _SkeletonComparisonPlayerState extends State<SkeletonComparisonPlayer> {
  VideoPlayerController? _refCtrl;
  VideoPlayerController? _userCtrl;
  var _ready = false;
  var _videosReady = false;
  var _error = false;
  var _playbackSpeed = 1.0;
  var _playQueued = false;
  var _loadingVideos = false;
  double _manualProgress = 0;
  ComparisonViewMode _mode = ComparisonViewMode.sideBySide;
  DateTime _lastRefSeek = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastUiTick = DateTime.fromMillisecondsSinceEpoch(0);
  DtwAlignmentLookup? _dtwLookup;

  @override
  void initState() {
    super.initState();
    _dtwLookup = DtwAlignmentLookup(widget.dtwAlignment);
    _init();
  }

  @override
  void didUpdateWidget(covariant SkeletonComparisonPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.dtwAlignment, widget.dtwAlignment)) {
      _dtwLookup = DtwAlignmentLookup(widget.dtwAlignment);
    }
    if (oldWidget.referenceVideoUrl != widget.referenceVideoUrl || oldWidget.userVideoUrl != widget.userVideoUrl) {
      _disposeControllers();
      _init();
    }
  }

  Future<void> _init() async {
    if (_loadingVideos) return;
    final hasPoses = widget.referencePoses.isNotEmpty && widget.userPoses.isNotEmpty;
    final refUrl = ApiConfig.resolveMediaUrl(widget.referenceVideoUrl);
    final userUrl = ApiConfig.resolveMediaUrl(widget.userVideoUrl);
    final hasBothVideos = refUrl.isNotEmpty && userUrl.isNotEmpty;

    // Show skeleton UI immediately — don't block the report on video download.
    if (hasPoses && mounted) {
      setState(() => _ready = true);
    }

    if (!hasBothVideos) {
      return;
    }
    if (!hasPoses) return;

    _loadingVideos = true;
    final ref = VideoPlayerController.networkUrl(
      Uri.parse(refUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    final user = VideoPlayerController.networkUrl(
      Uri.parse(userUrl),
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _refCtrl = ref;
    _userCtrl = user;

    try {
      await Future.wait([ref.initialize(), user.initialize()]);
      if (!mounted || _userCtrl != user || _refCtrl != ref) return;
      await user.setVolume(1);
      await ref.setVolume(0); // avoid dual-audio glitches / stuck play on some devices
      await user.setLooping(false);
      await ref.setLooping(false);
      user.addListener(_onTick);
      setState(() {
        _ready = true;
        _videosReady = true;
        _error = false;
      });
      if (_playQueued) {
        _playQueued = false;
        await _doPlay();
      }
    } catch (_) {
      try {
        ref.dispose();
      } catch (_) {}
      try {
        user.dispose();
      } catch (_) {}
      if (_refCtrl == ref) _refCtrl = null;
      if (_userCtrl == user) _userCtrl = null;
      if (hasPoses && mounted) {
        setState(() {
          _error = false;
          _ready = true;
          _videosReady = false;
        });
      } else if (mounted) {
        setState(() => _error = true);
      }
    } finally {
      _loadingVideos = false;
    }
  }

  double get _userTimeSec {
    final user = _userCtrl;
    if (user != null && user.value.isInitialized) {
      return user.value.position.inMilliseconds / 1000.0;
    }
    if (widget.userPoses.isEmpty) return 0;
    final t0 = widget.userPoses.first.timestamp;
    final t1 = widget.userPoses.last.timestamp;
    return t0 + _manualProgress * (t1 - t0).clamp(0.001, double.infinity);
  }

  void _syncRefFromUser({bool force = false}) {
    final ref = _refCtrl;
    if (ref == null || !ref.value.isInitialized) return;
    final targetSec = refTimeForUserTime(
      userPoses: widget.userPoses,
      refPoses: widget.referencePoses,
      alignment: widget.dtwAlignment,
      userTimeSec: _userTimeSec,
      lookup: _dtwLookup,
    );
    final target = Duration(milliseconds: (targetSec * 1000).round());
    final drift = (ref.value.position - target).inMilliseconds.abs();
    final now = DateTime.now();
    if (force || drift > 80 || now.difference(_lastRefSeek).inMilliseconds > 200) {
      _lastRefSeek = now;
      ref.seekTo(target);
    }
  }

  void _onTick() {
    _syncRefFromUser();
    final now = DateTime.now();
    if (now.difference(_lastUiTick).inMilliseconds >= 75) {
      _lastUiTick = now;
      if (mounted) setState(() {});
    }
  }

  Future<void> _doPlay() async {
    final user = _userCtrl;
    final ref = _refCtrl;
    if (user == null || ref == null || !user.value.isInitialized || !ref.value.isInitialized) {
      return;
    }
    try {
      final pos = user.value.position;
      final dur = user.value.duration;
      if (dur > Duration.zero && pos >= dur - const Duration(milliseconds: 300)) {
        await user.seekTo(Duration.zero);
      }
      _syncRefFromUser(force: true);
      await user.setPlaybackSpeed(_playbackSpeed);
      await ref.setPlaybackSpeed(_playbackSpeed);
      await user.play();
      await ref.play();
    } catch (_) {
      // Ignore transient play races while seeking.
    }
    if (mounted) setState(() {});
  }

  Future<void> _togglePlay() async {
    final user = _userCtrl;
    final ref = _refCtrl;
    final ready = user != null &&
        ref != null &&
        user.value.isInitialized &&
        ref.value.isInitialized;
    if (!ready) {
      _playQueued = true;
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Loading videos… play will start shortly')),
        );
      }
      // Retry only when a previous load fully failed (controllers cleared).
      if (!_loadingVideos && _userCtrl == null && _refCtrl == null) {
        await _init();
      }
      return;
    }
    if (user.value.isPlaying) {
      await user.pause();
      await ref.pause();
      if (mounted) setState(() {});
      return;
    }
    await _doPlay();
  }

  void _seekUserProgress(double fraction) {
    final user = _userCtrl;
    final f = fraction.clamp(0.0, 1.0);
    if (user != null && user.value.isInitialized) {
      final uf = Duration(milliseconds: (user.value.duration.inMilliseconds * f).round());
      user.seekTo(uf).then((_) {
        _syncRefFromUser(force: true);
        if (mounted) setState(() {});
      });
    } else {
      setState(() => _manualProgress = f);
    }
  }

  void _jumpToWorst(int index) {
    if (index < 0 || index >= widget.worstMoments.length) return;
    final m = widget.worstMoments[index];
    final userProgress = (m['user_progress'] as num?)?.toDouble();
    final userTime = (m['user_time_sec'] as num?)?.toDouble();
    final legacy = (m['progress'] as num?)?.toDouble();

    if (userTime != null && _userCtrl != null && _userCtrl!.value.isInitialized) {
      _userCtrl!.seekTo(Duration(milliseconds: (userTime * 1000).round())).then((_) {
        _syncRefFromUser(force: true);
        if (mounted) setState(() {});
      });
      return;
    }
    final progress = userProgress ?? legacy ?? 0;
    _seekUserProgress(progress);
  }

  void _cycleSpeed() {
    final speeds = [1.0, 0.5, 0.25];
    final i = speeds.indexOf(_playbackSpeed);
    _playbackSpeed = speeds[(i + 1) % speeds.length];
    _userCtrl?.setPlaybackSpeed(_playbackSpeed);
    _refCtrl?.setPlaybackSpeed(_playbackSpeed);
    setState(() {});
  }

  void _disposeControllers() {
    _userCtrl?.removeListener(_onTick);
    _refCtrl?.dispose();
    _userCtrl?.dispose();
    _refCtrl = null;
    _userCtrl = null;
    _ready = false;
    _videosReady = false;
    _error = false;
    _playQueued = false;
    _loadingVideos = false;
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  double get _progress {
    final user = _userCtrl;
    if (user == null || !user.value.isInitialized) return _manualProgress;
    final d = user.value.duration.inMilliseconds;
    if (d <= 0) return 0;
    return user.value.position.inMilliseconds / d;
  }

  PoseLandmarks? get _userPose {
    if (widget.userPoses.isEmpty) return null;
    final idx = poseIndexForTimestamp(widget.userPoses, _userTimeSec);
    return widget.userPoses[idx.clamp(0, widget.userPoses.length - 1)];
  }

  PoseLandmarks? get _refPose {
    if (widget.referencePoses.isEmpty) return null;
    final ui = widget.userPoses.isEmpty ? 0 : poseIndexForTimestamp(widget.userPoses, _userTimeSec);
    final ri = widget.dtwAlignment.isEmpty
        ? poseIndexForTimestamp(
            widget.referencePoses,
            refTimeForUserTime(
              userPoses: widget.userPoses,
              refPoses: widget.referencePoses,
              alignment: const [],
              userTimeSec: _userTimeSec,
            ),
          )
        : (_dtwLookup ?? DtwAlignmentLookup(widget.dtwAlignment)).refFor(ui, fallback: 0);
    return widget.referencePoses[ri.clamp(0, widget.referencePoses.length - 1)];
  }

  @override
  Widget build(BuildContext context) {
    final leftKnee = kneeAngle(_userPose, left: true);
    final rightKnee = kneeAngle(_userPose, left: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _ModeChip(
              label: 'Side by side',
              selected: _mode == ComparisonViewMode.sideBySide,
              onTap: () => setState(() => _mode = ComparisonViewMode.sideBySide),
            ),
            const SizedBox(width: 6),
            _ModeChip(
              label: 'Overlay',
              selected: _mode == ComparisonViewMode.overlay,
              onTap: () => setState(() => _mode = ComparisonViewMode.overlay),
            ),
            const SizedBox(width: 6),
            _ModeChip(
              label: 'Skeleton',
              selected: _mode == ComparisonViewMode.skeletonOnly,
              onTap: () => setState(() => _mode = ComparisonViewMode.skeletonOnly),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: EkkoUColors.surfaceVariant,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                _videosReady ? 'You + player synced' : 'Loading videos…',
                style: EkkoUText.labelSm(color: EkkoUColors.voltGreen),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: widget.height,
            width: double.infinity,
            child: _error
                ? ColoredBox(
                    color: Colors.black,
                    child: Center(child: Text('Could not load comparison videos', style: EkkoUText.labelSm(color: EkkoUColors.error))),
                  )
                : !_ready
                    ? const ColoredBox(
                        color: Colors.black,
                        child: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
                      )
                    : _mode == ComparisonViewMode.skeletonOnly || _refCtrl == null || _userCtrl == null
                        ? _poseOnlyView(leftKnee, rightKnee)
                        : _mode == ComparisonViewMode.sideBySide
                            ? _sideBySideView(leftKnee, rightKnee)
                            : _overlayView(leftKnee, rightKnee),
          ),
        ),
        const SizedBox(height: 8),
        _Legend(),
        if (widget.worstMoments.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Moments to review', style: EkkoUText.labelSm(color: EkkoUColors.voltAccent)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            children: List.generate(
              widget.worstMoments.length.clamp(0, 5),
              (i) => ActionChip(
                label: Text('#${i + 1} ${(widget.worstMoments[i]['match_pct'] as num?)?.toInt() ?? 0}%'),
                backgroundColor: EkkoUColors.surfaceVariant,
                labelStyle: EkkoUText.labelSm(color: Colors.white),
                onPressed: () => _jumpToWorst(i),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        if (_ready && (_userCtrl != null || widget.userPoses.isNotEmpty)) ...[
          if (widget.frameMatchScores.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 48, right: 8, bottom: 4),
              child: SizedBox(
                height: 10,
                width: double.infinity,
                child: CustomPaint(
                  painter: _MatchHeatstripPainter(
                    scores: widget.frameMatchScores,
                    progress: _progress.clamp(0, 1),
                  ),
                ),
              ),
            ),
          ],
          Row(
            children: [
              IconButton(
                icon: Icon(
                  !_videosReady
                      ? Icons.hourglass_empty
                      : ((_userCtrl?.value.isPlaying ?? false) ? Icons.pause : Icons.play_arrow),
                  color: Colors.white,
                ),
                onPressed: _togglePlay,
              ),
              if (_videosReady)
                IconButton(
                  icon: Text('${_playbackSpeed}x', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                  onPressed: _cycleSpeed,
                ),
              Expanded(
                child: Slider(
                  value: _progress.clamp(0, 1),
                  activeColor: EkkoUColors.voltGreen,
                  onChanged: _videosReady ? _seekUserProgress : null,
                ),
              ),
              if (_videosReady && _userCtrl != null)
                Text(
                  '${_format(_userCtrl!.value.position)} / ${_format(_userCtrl!.value.duration)}',
                  style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _overlayView(double? leftKnee, double? rightKnee) {
    return Stack(
      fit: StackFit.expand,
      children: [
        FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: _refCtrl!.value.size.width,
            height: _refCtrl!.value.size.height,
            child: VideoPlayer(_refCtrl!),
          ),
        ),
        Opacity(
          opacity: 0.45,
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: _userCtrl!.value.size.width,
              height: _userCtrl!.value.size.height,
              child: VideoPlayer(_userCtrl!),
            ),
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final bounds = Size(constraints.maxWidth, constraints.maxHeight);
            final refRect = fittedVideoRect(bounds, _refCtrl!.value.size);
            final userRect = fittedVideoRect(bounds, _userCtrl!.value.size);
            return CustomPaint(
              painter: PoseSkeletonPainter(
                referencePose: _refPose,
                userPose: _userPose,
                showReference: true,
                showUser: true,
                showJointAngles: true,
                refDest: refRect,
                userDest: userRect,
                refOpacity: 0.95,
                userOpacity: 1,
              ),
            );
          },
        ),
        if (leftKnee != null || rightKnee != null) _kneeBadge(leftKnee, rightKnee),
      ],
    );
  }

  Widget _sideBySideView(double? leftKnee, double? rightKnee) {
    return Row(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _userCtrl!.value.size.width,
                  height: _userCtrl!.value.size.height,
                  child: VideoPlayer(_userCtrl!),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final rect = fittedVideoRect(Size(constraints.maxWidth, constraints.maxHeight), _userCtrl!.value.size);
                  return CustomPaint(
                    painter: PoseSkeletonPainter(
                      referencePose: null,
                      userPose: _userPose,
                      showReference: false,
                      showUser: true,
                      showJointAngles: true,
                      userDest: rect,
                    ),
                  );
                },
              ),
              const Positioned(left: 8, top: 8, child: _CornerLabel('YOU')),
            ],
          ),
        ),
        Container(width: 2, color: EkkoUColors.outlineMuted),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(
                  width: _refCtrl!.value.size.width,
                  height: _refCtrl!.value.size.height,
                  child: VideoPlayer(_refCtrl!),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  final rect = fittedVideoRect(Size(constraints.maxWidth, constraints.maxHeight), _refCtrl!.value.size);
                  return CustomPaint(
                    painter: PoseSkeletonPainter(
                      referencePose: _refPose,
                      userPose: null,
                      showReference: true,
                      showUser: false,
                      refDest: rect,
                    ),
                  );
                },
              ),
              const Positioned(left: 8, top: 8, child: _CornerLabel('REF')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _poseOnlyView(double? leftKnee, double? rightKnee) {
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: PoseSkeletonPainter(
              referencePose: _refPose,
              userPose: _userPose,
              showReference: true,
              showUser: true,
              showJointAngles: true,
            ),
          ),
          if (leftKnee != null || rightKnee != null) _kneeBadge(leftKnee, rightKnee),
        ],
      ),
    );
  }

  Widget _kneeBadge(double? leftKnee, double? rightKnee) {
    return Positioned(
      left: 8,
      bottom: 8,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
        child: Text(
          'L knee ${leftKnee?.toStringAsFixed(0) ?? '—'}° · R knee ${rightKnee?.toStringAsFixed(0) ?? '—'}°',
          style: EkkoUText.labelSm(color: Colors.white),
        ),
      ),
    );
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? EkkoUColors.voltGreen.withValues(alpha: 0.2) : EkkoUColors.surfaceVariant,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? EkkoUColors.voltGreen : Colors.transparent),
        ),
        child: Text(label, style: EkkoUText.labelSm(color: selected ? EkkoUColors.voltGreen : EkkoUColors.onSurfaceVariant)),
      ),
    );
  }
}

class _CornerLabel extends StatelessWidget {
  const _CornerLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      color: Colors.black54,
      child: Text(text, style: EkkoUText.labelSm(color: Colors.white)),
    );
  }
}

class _Legend extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        _chip('Reference skeleton', const Color(0xFF69F0AE)),
        _chip('Your form matched', const Color(0xFF00E676)),
        _chip('Close', const Color(0xFFFF9100)),
        _chip('Off', const Color(0xFFFF5252)),
      ],
    );
  }

  Widget _chip(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
      ],
    );
  }
}

/// Scrub heatstrip: green = high frame match, red = low.
class _MatchHeatstripPainter extends CustomPainter {
  _MatchHeatstripPainter({required this.scores, required this.progress});

  final List<Map<String, dynamic>> scores;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (scores.isEmpty || size.width <= 0) return;
    final sorted = List<Map<String, dynamic>>.from(scores)
      ..sort((a, b) {
        final pa = (a['user_progress'] as num?)?.toDouble() ?? (a['progress'] as num?)?.toDouble() ?? 0;
        final pb = (b['user_progress'] as num?)?.toDouble() ?? (b['progress'] as num?)?.toDouble() ?? 0;
        return pa.compareTo(pb);
      });
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < sorted.length; i++) {
      final p0 = (sorted[i]['user_progress'] as num?)?.toDouble() ??
          (sorted[i]['progress'] as num?)?.toDouble() ??
          (i / sorted.length);
      final p1 = i + 1 < sorted.length
          ? ((sorted[i + 1]['user_progress'] as num?)?.toDouble() ??
              (sorted[i + 1]['progress'] as num?)?.toDouble() ??
              ((i + 1) / sorted.length))
          : 1.0;
      final match = (sorted[i]['match_pct'] as num?)?.toDouble() ?? 50;
      paint.color = matchColorForPct(match);
      final left = p0.clamp(0.0, 1.0) * size.width;
      final right = p1.clamp(0.0, 1.0) * size.width;
      canvas.drawRect(Rect.fromLTRB(left, 0, right, size.height), paint);
    }
    final playX = progress.clamp(0.0, 1.0) * size.width;
    canvas.drawLine(
      Offset(playX, 0),
      Offset(playX, size.height),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _MatchHeatstripPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.scores != scores;
  }
}
