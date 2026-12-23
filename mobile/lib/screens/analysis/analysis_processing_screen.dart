import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_errors.dart';
import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../services/app_session_storage.dart';
import '../../widgets/ekkou_widgets.dart';

class AnalysisProcessingScreen extends StatefulWidget {
  const AnalysisProcessingScreen({super.key, required this.analysisId});
  final String analysisId;

  @override
  State<AnalysisProcessingScreen> createState() => _AnalysisProcessingScreenState();
}

class _AnalysisProcessingScreenState extends State<AnalysisProcessingScreen>
    with SingleTickerProviderStateMixin {
  final _api = ApiClient();
  final _session = AppSessionStorage();
  Timer? _pollTimer;
  int _pollSeconds = 2;
  Map<String, dynamic>? _analysis;
  late final AnimationController _scanController;
  double _displayProgress = 0;
  double _lastProgress = -1;
  DateTime _lastProgressAt = DateTime.now();
  String? _pollError;
  bool _completing = false;
  bool _stuck = false;
  String _stageHint = 'Preparing your videos…';

  static const _stageLabels = <String, String>{
    'queued': 'In queue',
    'processing': 'Reading movement',
    'generating_report': 'Building your report',
    'completed': 'Complete',
    'failed': 'Failed',
  };

  static const _progressHints = <(double, String)>[
    (15, 'Loading your clips…'),
    (40, 'Tracking your body movement…'),
    (70, 'Comparing with the reference…'),
    (90, 'Writing coaching tips…'),
    (100, 'Almost done…'),
  ];

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(vsync: this, duration: const Duration(seconds: 4))
      ..repeat();
    _session.setInFlightAnalysisId(widget.analysisId);
    _poll();
    _schedulePoll();
  }

  void _schedulePoll() {
    _pollTimer?.cancel();
    _pollTimer = Timer(Duration(seconds: _pollSeconds), () async {
      await _poll();
      if (mounted && _pollTimer != null) {
        _pollSeconds = (_pollSeconds + 2).clamp(2, 8);
        _schedulePoll();
      }
    });
  }

  String _hintForProgress(double progress) {
    for (final entry in _progressHints) {
      if (progress <= entry.$1) return entry.$2;
    }
    return _progressHints.last.$2;
  }

  Future<void> _finishAndNavigate(String reportId) async {
    if (_completing) return;
    _completing = true;
    _pollTimer?.cancel();
    await _session.clearInFlightAnalysisId();
    setState(() {
      _displayProgress = 100;
      _stageHint = 'Opening your report…';
    });
    await Future.delayed(const Duration(milliseconds: 250));
    if (mounted) context.pushReplacement('/report/$reportId');
  }

  Future<void> _poll() async {
    try {
      final resp = await _api.get('/analyses/${widget.analysisId}');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final data = decodeApiJson(resp.body) as Map<String, dynamic>;
        final progress = (data['progress'] as num?)?.toDouble() ?? 0;
        final status = data['status']?.toString() ?? '';
        setState(() {
          _analysis = data;
          _displayProgress = progress.clamp(0, 100);
          _pollError = null;
          if ((progress - _lastProgress).abs() >= 1) {
            _lastProgress = progress;
            _lastProgressAt = DateTime.now();
            _stuck = false;
          } else if (!_stuck &&
              DateTime.now().difference(_lastProgressAt) > const Duration(seconds: 75) &&
              status != 'completed' &&
              status != 'failed') {
            _stuck = true;
          }
          if (status != 'failed') {
            _stageHint = _stuck
                ? 'This is taking longer than usual. You can retry.'
                : (_stageLabels[status] != null
                    ? '${_stageLabels[status]} · ${_hintForProgress(progress)}'
                    : _hintForProgress(progress));
          }
        });
        if (status == 'completed' && data['report_id'] != null) {
          await _finishAndNavigate(data['report_id'].toString());
        } else if (status == 'failed') {
          _pollTimer?.cancel();
          await _session.clearInFlightAnalysisId();
        }
      } else if (resp.statusCode == 401) {
        setState(() {
          _analysis = {
            'status': 'failed',
            'error_message': 'Session expired. Please sign in again.',
          };
          _pollError = null;
        });
        _pollTimer?.cancel();
        await _session.clearInFlightAnalysisId();
      } else {
        setState(() => _pollError = 'Could not refresh status. Retrying…');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _pollError = 'Network hiccup — retrying…');
    }
  }

  Future<void> _retry() async {
    setState(() {
      _pollError = null;
      _completing = false;
      _stuck = false;
      _pollSeconds = 2;
      _stageHint = 'Restarting analysis…';
      _displayProgress = 0;
      _lastProgress = -1;
      _lastProgressAt = DateTime.now();
    });
    final resp = await _api.post('/analyses/${widget.analysisId}/retry', {});
    if (!mounted) return;
    if (resp.statusCode == 200) {
      setState(() {
        _analysis = decodeApiJson(resp.body) as Map<String, dynamic>;
        _displayProgress = (_analysis?['progress'] as num?)?.toDouble() ?? 0;
      });
      await _session.setInFlightAnalysisId(widget.analysisId);
      _schedulePoll();
      _poll();
    } else {
      final err = resp.body.isNotEmpty
          ? decodeApiJson(resp.body, fallbackMessage: 'Could not restart analysis')
          : <String, dynamic>{};
      setState(() {
        _pollError = parseApiError(err, fallback: 'Could not restart analysis');
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _scanController.dispose();
    super.dispose();
  }

  String _statusText() {
    final status = _analysis?['status']?.toString() ?? 'queued';
    final queuePos = _analysis?['queue_position'];
    if (status == 'queued' && queuePos is num && queuePos > 0) {
      return 'Queued · position ${queuePos.toInt()}';
    }
    return _stageLabels[status] ?? status;
  }

  @override
  Widget build(BuildContext context) {
    final progress = _displayProgress;
    final status = _analysis?['status'] ?? 'queued';
    final failed = status == 'failed';
    final errorText = friendlyAnalysisError(_analysis?['error_message']?.toString());

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: const EkkoUHeader(showAvatar: true),
      body: Stack(
        children: [
          CustomPaint(painter: _GridPainter(), size: Size.infinite),
          AnimatedBuilder(
            animation: _scanController,
            builder: (_, __) {
              final y = _scanController.value * MediaQuery.sizeOf(context).height;
              return Positioned(
                top: y,
                left: 0,
                right: 0,
                height: 100,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        EkkoUColors.voltGreen.withValues(alpha: 0.0),
                        EkkoUColors.voltGreen.withValues(alpha: 0.15),
                        EkkoUColors.voltGreen.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          ListView(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 48),
            children: [
              Center(
                child: Text(
                  failed ? 'Couldn’t finish analysis' : _statusText(),
                  style: EkkoUText.headlineMd(color: failed ? EkkoUColors.error : Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: Text(
                  failed ? errorText : _stageHint,
                  style: EkkoUText.bodyMd(
                    color: failed ? EkkoUColors.error : EkkoUColors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              if (!failed) ...[
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    '${progress.toInt()}%',
                    style: EkkoUText.labelMd(color: EkkoUColors.voltGreen),
                  ),
                ),
              ],
              if (_pollError != null && !failed) ...[
                const SizedBox(height: 12),
                Text(
                  _pollError!,
                  style: EkkoUText.labelSm(color: EkkoUColors.voltAccent),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 28),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: failed ? 0 : (progress / 100).clamp(0.0, 1.0),
                  minHeight: 10,
                  backgroundColor: EkkoUColors.surfaceVariant,
                  color: failed ? EkkoUColors.error : EkkoUColors.voltGreen,
                ),
              ),
              const SizedBox(height: 28),
              if (failed || _pollError != null || _stuck)
                VoltButton(label: 'TRY AGAIN', icon: Icons.refresh, onPressed: _retry),
              if (failed || _stuck) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => context.go('/analyze/sport'),
                  child: Text(
                    'Upload different videos',
                    style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/home'),
                  child: Text(
                    'Back to home',
                    style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant),
                  ),
                ),
              ],
              if (!failed) ...[
                const SizedBox(height: 32),
                GlassPanel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('What’s happening', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      const SizedBox(height: 8),
                      Text(
                        'We’re comparing your movement to the reference clip, then building a clear coaching report. This usually takes under a minute.',
                        style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = EkkoUColors.outlineMuted.withValues(alpha: 0.25)
      ..strokeWidth = 1;
    const step = 40.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
