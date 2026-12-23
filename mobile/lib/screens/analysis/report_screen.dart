import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/config.dart';
import '../../core/ekkou_theme.dart';
import '../../models/pose_model.dart';
import '../../services/api_client.dart';
import '../../services/report_cache_service.dart';
import '../../widgets/ekkou_video_player.dart';
import '../../widgets/ekkou_widgets.dart';
import '../../widgets/skeleton_comparison_player.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.reportId});
  final String reportId;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _api = ApiClient();
  final _cache = ReportCacheService();
  Map<String, dynamic>? _report;
  Map<String, dynamic>? _visual;
  String? _error;
  bool _offline = false;
  bool _showAdvanced = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
      _offline = false;
    });
    final fullResp = await _api.get('/reports/${widget.reportId}/full');
    if (!mounted) return;
    if (fullResp.statusCode == 200) {
      final data = jsonDecode(fullResp.body) as Map<String, dynamic>;
      final report = Map<String, dynamic>.from(data['report'] as Map? ?? data);
      final visual =
          data['visual'] is Map ? Map<String, dynamic>.from(data['visual'] as Map) : null;
      await _cache.cacheReport(widget.reportId, report);
      if (visual != null) await _cache.cacheVisualSummary(widget.reportId, visual);
      setState(() {
        _report = report;
        _visual = visual;
      });
      return;
    }

    final reportResp = await _api.get('/reports/${widget.reportId}');
    final visualResp = await _api.get('/reports/${widget.reportId}/visual');
    if (!mounted) return;
    if (reportResp.statusCode == 200) {
      final report = jsonDecode(reportResp.body) as Map<String, dynamic>;
      Map<String, dynamic>? visual;
      if (visualResp.statusCode == 200) {
        visual = jsonDecode(visualResp.body) as Map<String, dynamic>;
      }
      await _cache.cacheReport(widget.reportId, report);
      if (visual != null) await _cache.cacheVisualSummary(widget.reportId, visual);
      setState(() {
        _report = report;
        _visual = visual;
      });
    } else {
      final cached = await _cache.getCachedReport(widget.reportId);
      final cachedVisual = await _cache.getCachedVisual(widget.reportId);
      if (cached != null && mounted) {
        setState(() {
          _report = cached;
          _visual = cachedVisual;
          _offline = true;
        });
      } else {
        setState(() => _error = 'Could not load report');
      }
    }
  }

  Future<void> _createShareLink() async {
    final resp = await _api.post(
      '/reports/${widget.reportId}/share',
      {'allow_comments': true, 'expires_days': 30},
    );
    if (!mounted) return;
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      await Share.share('Check out my EkkoU coaching report: ${data['share_url']}');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create share link')),
      );
    }
  }

  void _shareSummary() {
    if (_report == null) return;
    final overall = _overallScore.toInt();
    final sport = _report!['sport_name'] ?? 'Sport';
    final skill = _report!['skill_name'] ?? 'Skill';
    final text =
        'My EkkoU report — $sport · $skill\nScore: $overall% (${_scoreLabel(overall)})\n'
        'Form: ${_scoreInt('similarity_score')}% · Timing: ${_scoreInt('timing_score')}%';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Summary copied')),
    );
  }

  double get _overallScore =>
      (_report!['ekko_score'] as num?)?.toDouble() ??
      (_report!['overall_score'] as num?)?.toDouble() ??
      0;

  int _scoreInt(String key) => (_report![key] as num?)?.toInt() ?? 0;

  List<dynamic> _list(dynamic field) => field is List ? field : [];

  String _scoreLabel(num score) {
    if (score >= 80) return 'Excellent';
    if (score >= 65) return 'Good';
    if (score >= 45) return 'Getting there';
    return 'Needs work';
  }

  String _scoreBlurb(num score) {
    if (score >= 80) return 'You look a lot like the player — keep building on this.';
    if (score >= 65) return 'Solid start. The gaps below show exactly what to fix.';
    if (score >= 45) return 'You have the idea. Match the player on the joints listed below.';
    return 'Big gaps vs the player — use the joint tips and practice drills.';
  }

  Color _scoreColor(num score) => EkkoUColors.score(score);

  String _itemText(dynamic item) {
    if (item is Map) {
      final name = item['name'] ?? item['day'];
      final desc = item['description'] ?? item['activity'];
      if (name != null && desc != null) return '$name — $desc';
      return name?.toString() ?? desc?.toString() ?? item.toString();
    }
    return item.toString();
  }

  String _friendlyJointName(String? raw) {
    if (raw == null || raw.isEmpty) return 'Joint';
    return raw
        .replaceAll('_', ' ')
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  String _jointTip(Map<String, dynamic> m) {
    final match = (m['match_pct'] as num?)?.toInt() ?? 0;
    final diff = (m['difference_deg'] as num?)?.toDouble() ?? 0;
    final joint = _friendlyJointName(m['joint']?.toString());
    if (match >= 80) return '$joint looks close to the player.';
    if (diff < 0) return 'Bend $joint a bit more to match the player.';
    return 'Ease $joint a bit to match the player.';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        backgroundColor: EkkoUColors.surface,
        appBar: AppBar(backgroundColor: EkkoUColors.surface, foregroundColor: Colors.white),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, style: const TextStyle(color: EkkoUColors.error)),
                const SizedBox(height: 16),
                TextButton(onPressed: _load, child: const Text('Try again')),
              ],
            ),
          ),
        ),
      );
    }
    if (_report == null) {
      return const Scaffold(
        backgroundColor: EkkoUColors.surface,
        body: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
      );
    }

    final overall = _overallScore;
    final color = _scoreColor(overall);
    final markers = _report!['frame_markers'] as Map<String, dynamic>? ?? {};
    final detail = markers['comparison_detail'] as Map<String, dynamic>? ?? {};
    final poseHint = markers['hint'] as String?;
    final timing = detail['timing'] as Map<String, dynamic>? ?? {};
    final jointsRaw = _list(detail['joint_angles']);
    final joints = [...jointsRaw]
      ..sort((a, b) {
        final ad = ((a is Map ? a['difference_deg'] : null) as num?)?.abs() ?? 0;
        final bd = ((b is Map ? b['difference_deg'] : null) as num?)?.abs() ?? 0;
        return bd.compareTo(ad);
      });
    final insights = _list(detail['key_insights']);
    final coverage = (markers['pose_coverage'] as num?)?.toDouble();

    final poseData = _visual?['pose_data'] as Map<String, dynamic>? ?? {};
    final refPoses = parsePoseSequence(poseData['reference']);
    final userPoses = parsePoseSequence(poseData['user']);
    final dtwAlignment = ((_visual?['dtw_alignment'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final worstMoments = ((_visual?['worst_moments'] as List?) ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final hasSkeleton = refPoses.isNotEmpty && userPoses.isNotEmpty;
    final userVideoUrl =
        _report!['user_video_url'] as String? ?? _visual?['user_video_url'] as String? ?? '';
    final refVideoUrl = _report!['reference_video_url'] as String? ??
        _visual?['reference_video_url'] as String? ??
        '';

    final strengths = _list(_report!['strengths']);
    final weaknesses = _list(_report!['weaknesses']);
    final improvements = _list(_report!['improvement_areas']);
    final tips = _list(_report!['practice_recommendations']);
    final drills = _list(_report!['training_drills']);
    final weekly = _list(_report!['weekly_plan']);

    final scoreRows = <({String label, String key, String hint})>[
      (label: 'Form match', key: 'similarity_score', hint: 'How close your shape is to the player'),
      (label: 'Timing', key: 'timing_score', hint: 'Whether your key moments match the player'),
      (label: 'Footwork', key: 'footwork_score', hint: 'Lower body vs the player'),
      (label: 'Body position', key: 'body_alignment_score', hint: 'Posture vs the player'),
      (label: 'Technique', key: 'technique_score', hint: 'Overall skill form vs the player'),
      (label: 'Balance', key: 'balance_score', hint: 'Stability through the move'),
      (label: 'Smoothness', key: 'motion_quality_score', hint: 'How clean the motion looks'),
    ];

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surfaceGlass,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: EkkoUColors.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text('Your Report', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share, color: EkkoUColors.onSurfaceVariant),
            onPressed: () async {
              await _createShareLink();
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: EkkoUColors.onSurfaceVariant),
            onSelected: (v) {
              switch (v) {
                case 'copy':
                  _shareSummary();
                case 'refresh':
                  _load();
                case 'compare':
                  context.push('/report/compare/${widget.reportId}');
                case 'new':
                  context.go('/analyze/sport');
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'copy', child: Text('Copy summary')),
              PopupMenuItem(value: 'compare', child: Text('Compare with another')),
              PopupMenuItem(value: 'new', child: Text('Analyze again')),
              PopupMenuItem(value: 'refresh', child: Text('Refresh')),
            ],
          ),
        ],
      ),
      body: MeshBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            if (_offline)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Showing saved report (offline)',
                  style: EkkoUText.labelSm(color: EkkoUColors.voltAccent),
                  textAlign: TextAlign.center,
                ),
              ),

            // ── Score hero ──
            GlassPanel(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                children: [
                  if (_report!['sport_name'] != null)
                    Text(
                      '${_report!['sport_name']}${_report!['skill_name'] != null ? ' · ${_report!['skill_name']}' : ''}',
                      style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  const SizedBox(height: 16),
                  CircularPercentIndicator(
                    radius: 64,
                    lineWidth: 10,
                    percent: (overall / 100).clamp(0, 1),
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${overall.toInt()}',
                          style: EkkoUText.headlineLg(color: Colors.white),
                        ),
                        Text('%', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
                      ],
                    ),
                    progressColor: color,
                    backgroundColor: EkkoUColors.surfaceVariant,
                    circularStrokeCap: CircularStrokeCap.round,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _scoreLabel(overall),
                    style: EkkoUText.headlineMd(color: color),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _scoreBlurb(overall),
                    style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  if (coverage != null && coverage < 0.75) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Tip: keep your full body in frame next time for a more accurate score.',
                      style: EkkoUText.labelSm(color: EkkoUColors.voltAccent),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),

            // ── Video ──
              if (hasSkeleton) ...[
              const SizedBox(height: 24),
              _SectionTitle('Watch you vs the player'),
              const SizedBox(height: 4),
              Text(
                'Play both clips together. Green = close to the player. Orange/red = fix this.',
                style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              SkeletonComparisonPlayer(
                referenceVideoUrl: ApiConfig.resolveMediaUrl(refVideoUrl),
                userVideoUrl: ApiConfig.resolveMediaUrl(userVideoUrl),
                referencePoses: refPoses,
                userPoses: userPoses,
                dtwAlignment: dtwAlignment,
                worstMoments: worstMoments,
                frameMatchScores: ((_visual?['frame_match_scores'] as List?) ?? [])
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList(),
                height: 300,
              ),
            ] else if (userVideoUrl.isNotEmpty || refVideoUrl.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionTitle('Your videos'),
              const SizedBox(height: 10),
              if (userVideoUrl.isNotEmpty) ...[
                Text('You', style: EkkoUText.labelSm()),
                const SizedBox(height: 6),
                EkkoUVideoPlayer(url: userVideoUrl, height: 180, deferLoad: true),
                const SizedBox(height: 12),
              ],
              if (refVideoUrl.isNotEmpty) ...[
                Text(
                  _report!['reference_label']?.toString() ?? 'Reference',
                  style: EkkoUText.labelSm(),
                ),
                const SizedBox(height: 6),
                EkkoUVideoPlayer(url: refVideoUrl, height: 180, deferLoad: true),
              ],
            ],

            if (poseHint != null) ...[
              const SizedBox(height: 12),
              GlassPanel(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.info_outline, color: EkkoUColors.voltAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(poseHint, style: EkkoUText.bodyMd(color: Colors.white)),
                    ),
                  ],
                ),
              ),
            ],

            // ── Real differences (you vs player) ──
            if (joints.isNotEmpty || insights.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionTitle('You vs the player'),
              const SizedBox(height: 4),
              Text(
                'These numbers come from comparing both videos.',
                style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              if (insights.isNotEmpty)
                _BulletBlock(
                  title: 'What the videos show',
                  icon: Icons.compare_arrows,
                  color: EkkoUColors.dataBlue,
                  items: insights.take(5).map((e) => e.toString()).toList(),
                ),
              if (joints.isNotEmpty) ...[
                if (insights.isNotEmpty) const SizedBox(height: 10),
                ...joints.take(4).map((j) {
                  final m = Map<String, dynamic>.from(j as Map);
                  final match = (m['match_pct'] as num?)?.toInt() ?? 0;
                  final diff = (m['difference_deg'] as num?)?.toDouble() ?? 0;
                  final joint = _friendlyJointName(m['joint']?.toString());
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(joint, style: EkkoUText.bodyMd(color: Colors.white)),
                              ),
                              Text(
                                '$match% match',
                                style: EkkoUText.labelSm(color: _scoreColor(match)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'You ${m['user_avg_deg']}°  ·  Player ${m['reference_avg_deg']}°  ·  Gap ${diff > 0 ? '+' : ''}${diff.toStringAsFixed(0)}°',
                            style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                          ),
                          const SizedBox(height: 4),
                          Text(_jointTip(m), style: EkkoUText.labelSm(color: Colors.white70)),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],

            // ── Takeaways ──
            if (strengths.isNotEmpty || weaknesses.isNotEmpty || improvements.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionTitle('Coach notes'),
              const SizedBox(height: 10),
              if (strengths.isNotEmpty) ...[
                _BulletBlock(
                  title: 'What looks good',
                  icon: Icons.check_circle,
                  color: EkkoUColors.voltGreen,
                  items: strengths.take(3).map(_itemText).toList(),
                ),
                const SizedBox(height: 10),
              ],
              if (weaknesses.isNotEmpty || improvements.isNotEmpty)
                _BulletBlock(
                  title: 'How to get closer to the player',
                  icon: Icons.flag_outlined,
                  color: EkkoUColors.voltAccent,
                  items: [
                    ...weaknesses.take(2).map(_itemText),
                    ...improvements.take(2).map(_itemText),
                  ].take(4).toList(),
                ),
            ],

            // ── Simple score bars ──
            const SizedBox(height: 24),
            _SectionTitle('Score breakdown'),
            const SizedBox(height: 10),
            GlassPanel(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                children: [
                  for (final row in scoreRows)
                    if (_report![row.key] != null)
                      _ScoreBar(
                        label: row.label,
                        hint: row.hint,
                        value: _scoreInt(row.key),
                        color: _scoreColor(_scoreInt(row.key)),
                      ),
                ],
              ),
            ),

            // ── Practice ──
            if (tips.isNotEmpty || drills.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionTitle('How to improve'),
              const SizedBox(height: 10),
              if (tips.isNotEmpty)
                _BulletBlock(
                  title: 'Practice tips',
                  icon: Icons.fitness_center,
                  color: EkkoUColors.voltGreen,
                  items: tips.map(_itemText).toList(),
                ),
              if (drills.isNotEmpty) ...[
                const SizedBox(height: 10),
                _BulletBlock(
                  title: 'Suggested drills',
                  icon: Icons.sports,
                  color: EkkoUColors.dataBlue,
                  items: drills.map(_itemText).toList(),
                ),
              ],
            ],

            if (weekly.isNotEmpty) ...[
              const SizedBox(height: 24),
              _SectionTitle('This week'),
              const SizedBox(height: 10),
              _BulletBlock(
                title: 'Weekly plan',
                icon: Icons.calendar_today,
                color: EkkoUColors.voltGreen,
                items: weekly.map(_itemText).toList(),
              ),
            ],

            // ── Advanced (collapsed) ──
            if (timing.isNotEmpty || joints.isNotEmpty || markers['pose_match_score'] != null) ...[
              const SizedBox(height: 24),
              InkWell(
                onTap: () => setState(() => _showAdvanced = !_showAdvanced),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Technical details',
                          style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant),
                        ),
                      ),
                      Icon(
                        _showAdvanced ? Icons.expand_less : Icons.expand_more,
                        color: EkkoUColors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (_showAdvanced) ...[
                if (markers['pose_match_score'] != null) ...[
                  const SizedBox(height: 8),
                  GlassPanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        _DetailRow('Overall pose match', '${markers['pose_match_score']}%'),
                        if (markers['joint_angle_match_score'] != null)
                          _DetailRow('Joint angle match', '${markers['joint_angle_match_score']}%'),
                        if (markers['aligned_frame_match'] != null)
                          _DetailRow('Best-aligned frames', '${markers['aligned_frame_match']}%'),
                      ],
                    ),
                  ),
                ],
                if (timing.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Timing', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                  const SizedBox(height: 6),
                  GlassPanel(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      children: [
                        _DetailRow('Your clip', '${timing['user_duration_sec'] ?? '—'}s'),
                        _DetailRow('Reference clip', '${timing['reference_duration_sec'] ?? '—'}s'),
                        _DetailRow(
                          'Peak moment gap',
                          '${timing['peak_timing_difference_sec'] ?? '—'}s',
                        ),
                        _DetailRow('Timing sync', '${timing['timing_sync_score'] ?? '—'}/100'),
                      ],
                    ),
                  ),
                ],
                if (joints.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Joints', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                  const SizedBox(height: 6),
                  ...joints.map((j) {
                    final m = j as Map<String, dynamic>;
                    final match = (m['match_pct'] as num?)?.toInt() ?? 0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassPanel(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _friendlyJointName(m['joint']?.toString()),
                                    style: EkkoUText.bodyMd(color: Colors.white),
                                  ),
                                ),
                                Text(
                                  '$match% match',
                                  style: EkkoUText.labelSm(color: _scoreColor(match)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _jointTip(m),
                              style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'You ${m['user_avg_deg']}° · Ref ${m['reference_avg_deg']}°',
                              style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ],

            const SizedBox(height: 20),
            Text(
              'EkkoU is a movement-analysis coaching aid, not a medical device. '
              'Consult a qualified professional for injury or health concerns.',
              style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            VoltButton(
              label: 'ANALYZE ANOTHER VIDEO',
              icon: Icons.videocam_outlined,
              onPressed: () => context.go('/analyze/sport'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: EkkoUText.headlineMd(color: Colors.white));
  }
}

class _BulletBlock extends StatelessWidget {
  const _BulletBlock({
    required this.title,
    required this.icon,
    required this.color,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Text(title, style: EkkoUText.labelMd(color: color)),
            ],
          ),
          const SizedBox(height: 10),
          ...items.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(t, style: EkkoUText.bodyMd(color: Colors.white)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({
    required this.label,
    required this.hint,
    required this.value,
    required this.color,
  });

  final String label;
  final String hint;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: EkkoUText.bodyMd(color: Colors.white))),
              Text('$value%', style: EkkoUText.labelMd(color: color)),
            ],
          ),
          const SizedBox(height: 2),
          Text(hint, style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (value / 100).clamp(0, 1),
              minHeight: 6,
              backgroundColor: EkkoUColors.surfaceVariant,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
          Text(value, style: EkkoUText.bodyMd(color: Colors.white)),
        ],
      ),
    );
  }
}
