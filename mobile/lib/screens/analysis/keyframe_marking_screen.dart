import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:video_player/video_player.dart';

import '../../core/api_errors.dart';
import '../../core/config.dart';
import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/app_session_storage.dart';
import '../../widgets/ekkou_widgets.dart';

/// Mark shared movement phases (start / impact / end) on both clips before analysis.
class KeyframeMarkingScreen extends StatefulWidget {
  const KeyframeMarkingScreen({super.key, required this.args});

  final Map<String, dynamic> args;

  @override
  State<KeyframeMarkingScreen> createState() => _KeyframeMarkingScreenState();
}

class _KeyframeMarkingScreenState extends State<KeyframeMarkingScreen> with SingleTickerProviderStateMixin {
  final _api = ApiClient();
  final _session = AppSessionStorage();

  late final TabController _tabs;
  VideoPlayerController? _userCtrl;
  VideoPlayerController? _refCtrl;
  bool _userReady = false;
  bool _refReady = false;
  bool _userFailed = false;
  bool _refFailed = false;
  bool _submitting = false;
  Timer? _tick;

  // Seconds
  double? _userStart;
  double? _userImpact;
  double? _userEnd;
  double? _refStart;
  double? _refImpact;
  double? _refEnd;
  double _scrubUser = 0;
  double _scrubRef = 0;

  String get _userUrl => ApiConfig.resolveMediaUrl(widget.args['user_video_url'] as String?);
  String get _refUrl => ApiConfig.resolveMediaUrl(widget.args['reference_video_url'] as String?);
  double get _userDurationHint => (widget.args['user_duration'] as num?)?.toDouble() ?? 0;
  double get _refDurationHint => (widget.args['reference_duration'] as num?)?.toDouble() ?? 0;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _applyDefaultKeyframes();
    _initPlayers();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      final playing = (_userCtrl?.value.isPlaying == true) || (_refCtrl?.value.isPlaying == true);
      if (playing) setState(() {});
    });
  }

  void _applyDefaultKeyframes() {
    final uDur = _duration(null, _userDurationHint);
    final rDur = _duration(null, _refDurationHint);
    _userStart ??= 0;
    _userEnd ??= uDur > 0.1 ? uDur : 5.0;
    _refStart ??= 0;
    _refEnd ??= rDur > 0.1 ? rDur : 5.0;
    if (_userEnd! <= _userStart!) _userEnd = _userStart! + 0.5;
    if (_refEnd! <= _refStart!) _refEnd = _refStart! + 0.5;
  }

  Future<void> _initPlayers() async {
    if (_userUrl.isNotEmpty) {
      final c = VideoPlayerController.networkUrl(Uri.parse(_userUrl));
      _userCtrl = c;
      try {
        await c.initialize();
        if (!mounted) return;
        final d = c.value.duration.inMilliseconds / 1000.0;
        setState(() {
          _userReady = true;
          _userFailed = false;
          if (d > 0.1) {
            _userEnd = d;
            _userStart ??= 0;
            if (_userEnd! <= _userStart!) _userEnd = _userStart! + 0.5;
          }
        });
      } catch (_) {
        if (mounted) setState(() => _userFailed = true);
      }
    } else {
      _userFailed = true;
    }

    if (_refUrl.isNotEmpty) {
      final c = VideoPlayerController.networkUrl(Uri.parse(_refUrl));
      _refCtrl = c;
      try {
        await c.initialize();
        if (!mounted) return;
        final d = c.value.duration.inMilliseconds / 1000.0;
        setState(() {
          _refReady = true;
          _refFailed = false;
          if (d > 0.1) {
            _refEnd = d;
            _refStart ??= 0;
            if (_refEnd! <= _refStart!) _refEnd = _refStart! + 0.5;
          }
        });
      } catch (_) {
        if (mounted) setState(() => _refFailed = true);
      }
    } else {
      _refFailed = true;
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    _tabs.dispose();
    _userCtrl?.dispose();
    _refCtrl?.dispose();
    super.dispose();
  }

  double _duration(VideoPlayerController? ctrl, double hint) {
    if (ctrl != null && ctrl.value.isInitialized) {
      final d = ctrl.value.duration.inMilliseconds / 1000.0;
      if (d > 0) return d;
    }
    return hint > 0 ? hint : 5.0;
  }

  double _position(VideoPlayerController? ctrl, double scrub) {
    if (ctrl != null && ctrl.value.isInitialized) {
      return ctrl.value.position.inMilliseconds / 1000.0;
    }
    return scrub;
  }

  Future<void> _seek(VideoPlayerController? ctrl, double sec, {required bool isUser}) async {
    if (ctrl != null && ctrl.value.isInitialized) {
      await ctrl.seekTo(Duration(milliseconds: (sec * 1000).round()));
    }
    if (!mounted) return;
    setState(() {
      if (isUser) {
        _scrubUser = sec;
      } else {
        _scrubRef = sec;
      }
    });
  }

  bool get _canSubmit {
    if (_submitting) return false;
    final uOk = _userStart != null && _userEnd != null && _userEnd! > _userStart!;
    final rOk = _refStart != null && _refEnd != null && _refEnd! > _refStart!;
    if (!uOk || !rOk) return false;
    // Impact must be on both or neither
    final uImpact = _userImpact;
    final rImpact = _refImpact;
    if ((uImpact == null) != (rImpact == null)) return false;
    if (uImpact != null && !(uImpact > _userStart! && uImpact < _userEnd!)) return false;
    if (rImpact != null && !(rImpact > _refStart! && rImpact < _refEnd!)) return false;
    return true;
  }

  String get _blockerHint {
    if (_submitting) return '';
    if (_userStart == null || _userEnd == null || _userEnd! <= _userStart!) {
      return 'Mark Start and End on YOUR CLIP (End must be after Start).';
    }
    if (_refStart == null || _refEnd == null || _refEnd! <= _refStart!) {
      return 'Mark Start and End on REFERENCE (End must be after Start).';
    }
    if ((_userImpact == null) != (_refImpact == null)) {
      return 'Impact must be marked on both clips, or clear it on both (long-press IMPACT).';
    }
    return '';
  }

  Map<String, dynamic> _keyframesPayload() {
    final user = <String, dynamic>{'start': _userStart, 'end': _userEnd};
    final ref = <String, dynamic>{'start': _refStart, 'end': _refEnd};
    if (_userImpact != null) user['impact'] = _userImpact;
    if (_refImpact != null) ref['impact'] = _refImpact;
    return {'user': user, 'reference': ref};
  }

  Future<void> _submit({bool skipKeyframes = false}) async {
    if (!skipKeyframes && !_canSubmit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_blockerHint.isEmpty ? 'Mark Start and End on both clips.' : _blockerHint)),
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final mode = (widget.args['mode'] ?? 'custom').toString();
      final userVideoId = widget.args['user_video_id']?.toString();
      final sportId = widget.args['sport_id']?.toString();
      final skillId = widget.args['skill_id']?.toString();
      final comparisonId = widget.args['comparison_video_id']?.toString();
      final referenceId = widget.args['reference_video_id']?.toString();

      if (userVideoId == null || userVideoId.isEmpty || sportId == null || skillId == null) {
        throw StateError('Missing sport, skill, or video. Go back and select them again.');
      }
      if (mode == 'library' && (referenceId == null || referenceId.isEmpty)) {
        throw StateError('Library reference video is missing. Go back and pick one again.');
      }
      if (mode != 'library' && (comparisonId == null || comparisonId.isEmpty)) {
        throw StateError('Reference video is missing. Go back and upload or select one again.');
      }

      final body = <String, dynamic>{
        'mode': mode,
        'user_video_id': userVideoId,
        if (mode == 'library') 'reference_video_id': referenceId else 'comparison_video_id': comparisonId,
        'sport_id': sportId,
        'skill_id': skillId,
        if (!skipKeyframes) 'keyframes': _keyframesPayload(),
      };
      final analysisResp = await _api.post('/analyses', body);
      if (analysisResp.statusCode == 200 && mounted) {
        final analysis = decodeApiJson(analysisResp.body) as Map<String, dynamic>;
        if (!context.read<AuthProvider>().onboardingCompleted) {
          await context.read<AuthProvider>().updateProfile({'onboarding_completed': true});
        }
        await _session.clearOnboarding();
        if (mounted) context.pushReplacement('/analyze/processing/${analysis['id']}');
      } else {
        final err = analysisResp.body.isNotEmpty
            ? decodeApiJson(analysisResp.body, fallbackMessage: 'Analysis failed to start')
            : <String, dynamic>{};
        final detail = parseApiError(err, fallback: 'Analysis failed to start.');
        if (analysisResp.statusCode == 403 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(detail)));
          context.push('/profile/subscription');
          return;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(detail)));
        }
      }
    } catch (e) {
      if (mounted) {
        final msg = e is StateError
            ? e.message
            : e is FormatException
                ? (e.message)
                : 'Could not start analysis. Check your connection and try again.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userDur = _duration(_userCtrl, _userDurationHint);
    final refDur = _duration(_refCtrl, _refDurationHint);

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: const EkkoUHeader(stepLabel: 'Mark keyframes', progress: 0.9),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Align Movement Phases', style: EkkoUText.headlineMd(color: Colors.white)),
                const SizedBox(height: 6),
                Text(
                  'Clips default to full length so you can continue immediately. Adjust Start/End if needed. Impact is optional.',
                  style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tip: Start = movement begins, End = movement finishes. Mark Impact only for contact/peak moments (both clips or neither). Skip marking if the full clip is the motion.',
                  style: EkkoUText.labelSm(color: EkkoUColors.voltAccent),
                ),
                if (_blockerHint.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_blockerHint, style: EkkoUText.labelSm(color: EkkoUColors.error)),
                ],
                const SizedBox(height: 12),
                TabBar(
                  controller: _tabs,
                  labelColor: EkkoUColors.voltGreen,
                  unselectedLabelColor: EkkoUColors.onSurfaceVariant,
                  indicatorColor: EkkoUColors.voltGreen,
                  tabs: const [
                    Tab(text: 'YOUR CLIP'),
                    Tab(text: 'REFERENCE'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _KeyframePane(
                  controller: _userCtrl,
                  ready: _userReady,
                  failed: _userFailed,
                  durationSec: userDur,
                  positionSec: _position(_userCtrl, _scrubUser),
                  start: _userStart,
                  impact: _userImpact,
                  end: _userEnd,
                  onSeek: (t) => _seek(_userCtrl, t, isUser: true),
                  onTogglePlay: () async {
                    final c = _userCtrl;
                    if (c == null || !c.value.isInitialized) return;
                    c.value.isPlaying ? await c.pause() : await c.play();
                    setState(() {});
                  },
                  onMarkStart: () => setState(() => _userStart = _position(_userCtrl, _scrubUser)),
                  onMarkImpact: () => setState(() => _userImpact = _position(_userCtrl, _scrubUser)),
                  onMarkEnd: () => setState(() => _userEnd = _position(_userCtrl, _scrubUser)),
                  onClearImpact: () => setState(() => _userImpact = null),
                  onUseFullClip: () => setState(() {
                    _userStart = 0;
                    _userEnd = userDur > 0.1 ? userDur : 5.0;
                    _userImpact = null;
                  }),
                ),
                _KeyframePane(
                  controller: _refCtrl,
                  ready: _refReady,
                  failed: _refFailed,
                  durationSec: refDur,
                  positionSec: _position(_refCtrl, _scrubRef),
                  start: _refStart,
                  impact: _refImpact,
                  end: _refEnd,
                  onSeek: (t) => _seek(_refCtrl, t, isUser: false),
                  onTogglePlay: () async {
                    final c = _refCtrl;
                    if (c == null || !c.value.isInitialized) return;
                    c.value.isPlaying ? await c.pause() : await c.play();
                    setState(() {});
                  },
                  onMarkStart: () => setState(() => _refStart = _position(_refCtrl, _scrubRef)),
                  onMarkImpact: () => setState(() => _refImpact = _position(_refCtrl, _scrubRef)),
                  onMarkEnd: () => setState(() => _refEnd = _position(_refCtrl, _scrubRef)),
                  onClearImpact: () => setState(() => _refImpact = null),
                  onUseFullClip: () => setState(() {
                    _refStart = 0;
                    _refEnd = refDur > 0.1 ? refDur : 5.0;
                    _refImpact = null;
                  }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Column(
              children: [
                VoltButton(
                  label: _submitting ? 'STARTING...' : 'CONTINUE TO ANALYSIS',
                  icon: Icons.analytics_outlined,
                  enabled: _canSubmit,
                  onPressed: _canSubmit ? () => _submit() : null,
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _submitting ? null : () => _submit(skipKeyframes: true),
                  child: Text(
                    'SKIP MARKING — ANALYZE NOW',
                    style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KeyframePane extends StatelessWidget {
  const _KeyframePane({
    required this.controller,
    required this.ready,
    required this.failed,
    required this.durationSec,
    required this.positionSec,
    required this.start,
    required this.impact,
    required this.end,
    required this.onSeek,
    required this.onTogglePlay,
    required this.onMarkStart,
    required this.onMarkImpact,
    required this.onMarkEnd,
    required this.onClearImpact,
    required this.onUseFullClip,
  });

  final VideoPlayerController? controller;
  final bool ready;
  final bool failed;
  final double durationSec;
  final double positionSec;
  final double? start;
  final double? impact;
  final double? end;
  final ValueChanged<double> onSeek;
  final VoidCallback onTogglePlay;
  final VoidCallback onMarkStart;
  final VoidCallback onMarkImpact;
  final VoidCallback onMarkEnd;
  final VoidCallback onClearImpact;
  final VoidCallback onUseFullClip;

  String _fmt(double? s) {
    if (s == null) return '—';
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toStringAsFixed(1).padLeft(4, '0');
    return '$m:$sec';
  }

  @override
  Widget build(BuildContext context) {
    final playing = controller?.value.isPlaying == true;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 220,
            width: double.infinity,
            color: Colors.black,
            alignment: Alignment.center,
            child: ready && controller != null && controller!.value.isInitialized
                ? FittedBox(
                    fit: BoxFit.contain,
                    child: SizedBox(
                      width: controller!.value.size.width > 0
                          ? controller!.value.size.width
                          : 16,
                      height: controller!.value.size.height > 0
                          ? controller!.value.size.height
                          : 9,
                      child: VideoPlayer(controller!),
                    ),
                  )
                : failed
                    ? Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Preview unavailable — scrub the timeline and mark Start/End, or use full clip.',
                          textAlign: TextAlign.center,
                          style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                        ),
                      )
                    : const CircularProgressIndicator(color: EkkoUColors.voltGreen),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            IconButton(
              onPressed: ready ? onTogglePlay : null,
              icon: Icon(playing ? Icons.pause_circle : Icons.play_circle, color: EkkoUColors.voltGreen, size: 36),
            ),
            Expanded(
              child: Slider(
                value: positionSec.clamp(0, durationSec <= 0 ? 1 : durationSec),
                min: 0,
                max: durationSec <= 0 ? 1 : durationSec,
                activeColor: EkkoUColors.voltGreen,
                onChanged: onSeek,
              ),
            ),
            Text(_fmt(positionSec), style: EkkoUText.labelSm(color: Colors.white)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onMarkStart,
                style: OutlinedButton.styleFrom(foregroundColor: EkkoUColors.voltGreen),
                child: Text('START ${_fmt(start)}'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: onMarkImpact,
                onLongPress: onClearImpact,
                style: OutlinedButton.styleFrom(foregroundColor: EkkoUColors.dataBlue),
                child: Text('IMPACT ${_fmt(impact)}'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: onMarkEnd,
                style: OutlinedButton.styleFrom(foregroundColor: EkkoUColors.voltAccent),
                child: Text('END ${_fmt(end)}'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: onUseFullClip,
          child: Text('USE FULL CLIP', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
        ),
        Text(
          'Long-press IMPACT to clear. Start and End are required (pre-filled for you).',
          style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
        ),
      ],
    );
  }
}
