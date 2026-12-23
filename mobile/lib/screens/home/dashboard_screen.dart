import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:percent_indicator/circular_percent_indicator.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_navigation.dart';
import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/app_session_storage.dart';
import '../../widgets/ekkou_widgets.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _dashboard;
  final _api = ApiClient();
  final _session = AppSessionStorage();
  String? _error;
  String? _inFlightAnalysisId;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final inFlight = await _session.getInFlightAnalysisId();
    try {
      final resp = await _api.get('/users/me/dashboard');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _dashboard = jsonDecode(resp.body) as Map<String, dynamic>;
          _inFlightAnalysisId = inFlight;
          _loading = false;
          _error = null;
        });
      } else {
        setState(() {
          _inFlightAnalysisId = inFlight;
          _loading = false;
          _error = 'Could not load dashboard (HTTP ${resp.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inFlightAnalysisId = inFlight;
        _loading = false;
        _error = 'Could not load dashboard. Check API connection.';
      });
    }
  }

  Color _scoreColor(num score) => EkkoUColors.score(score);

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final name = auth.user?['name'] ?? 'Athlete';
    final avgScore = (_dashboard?['performance_summary']?['average_score'] as num?)?.toDouble() ?? 0;
    final totalAnalyses = (_dashboard?['performance_summary']?['total_analyses'] as num?)?.toInt() ?? 0;
    final reports = (_dashboard?['latest_reports'] as List?) ?? [];
    final goals = (_dashboard?['progress_indicators']?['training_goals'] as List?) ?? [];
    final goalPercent = (_dashboard?['progress_indicators']?['weekly_goal_percent'] as num?)?.toInt() ?? 0;
    final streak = (_dashboard?['progress_indicators']?['streak_days'] as num?)?.toInt() ?? 0;
    final sessions = (_dashboard?['progress_indicators']?['sessions_this_week'] as num?)?.toInt() ?? 0;
    final goalTarget = (_dashboard?['progress_indicators']?['weekly_goal_target'] as num?)?.toInt() ?? 3;
    final badges = (_dashboard?['badges'] as List?) ?? [];
    final drills = (_dashboard?['recommended_drills'] as List?) ?? [];
    final reminder = _dashboard?['practice_reminder'] as Map<String, dynamic>?;
    final scoreColor = _scoreColor(avgScore);

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        child: RefreshIndicator(
          color: EkkoUColors.voltGreen,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 100),
            children: [
              Text('Welcome back,', style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
              Text(name, style: EkkoUText.headlineLg(color: Colors.white)),
              const SizedBox(height: 16),
              VoltButton(
                label: 'NEW ANALYSIS',
                icon: Icons.add,
                onPressed: () => goFast(context, '/analyze/sport'),
              ),
              if (_inFlightAnalysisId != null) ...[
                const SizedBox(height: 16),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  borderColor: EkkoUColors.warmOrange.withValues(alpha: 0.55),
                  tint: EkkoUColors.warmOrange.withValues(alpha: 0.08),
                  onTap: () => goFast(context, '/analyze/processing/$_inFlightAnalysisId'),
                  child: Row(
                    children: [
                      const Icon(Icons.hourglass_top, color: EkkoUColors.warmOrange, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Analysis still running — tap to resume',
                          style: EkkoUText.bodyMd(color: Colors.white).copyWith(fontSize: 13),
                        ),
                      ),
                      Text('RESUME', style: EkkoUText.labelSm(color: EkkoUColors.warmOrange)),
                    ],
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  borderColor: EkkoUColors.error.withValues(alpha: 0.5),
                  child: Column(
                    children: [
                      Text(_error!, style: EkkoUText.bodyMd(color: EkkoUColors.error), textAlign: TextAlign.center),
                      TextButton(
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          _load();
                        },
                        child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              if (_loading && _dashboard == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
                )
              else
                GlassPanel(
                  padding: const EdgeInsets.all(20),
                  borderColor: scoreColor.withValues(alpha: 0.45),
                  tint: scoreColor.withValues(alpha: 0.07),
                  child: Row(
                    children: [
                      CircularPercentIndicator(
                        radius: 52,
                        lineWidth: 8,
                        percent: (avgScore / 100).clamp(0, 1),
                        center: Text('${avgScore.toInt()}', style: EkkoUText.headlineLg(color: Colors.white)),
                        progressColor: scoreColor,
                        backgroundColor: EkkoUColors.surfaceVariant,
                        circularStrokeCap: CircularStrokeCap.round,
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('PERFORMANCE INDEX', style: EkkoUText.labelSm(color: scoreColor)),
                            const SizedBox(height: 4),
                            Text(
                              '$totalAnalyses analyses completed',
                              style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _dashboard?['ai_recommendation']?.toString() ??
                                  'Upload your clip and a player reference to get AI coaching.',
                              style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant).copyWith(fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (reminder != null) ...[
                const SizedBox(height: 12),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  borderColor: EkkoUColors.softTeal.withValues(alpha: 0.45),
                  tint: EkkoUColors.softTeal.withValues(alpha: 0.08),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule, color: EkkoUColors.softTeal, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          reminder['message']?.toString() ?? '',
                          style: EkkoUText.bodyMd(color: Colors.white).copyWith(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      'Streak',
                      '$streak d',
                      color: EkkoUColors.warmOrange,
                      icon: Icons.local_fire_department,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MiniStat(
                      'This week',
                      '$sessions/$goalTarget',
                      color: EkkoUColors.dataBlue,
                      icon: Icons.calendar_today,
                    ),
                  ),
                ],
              ),
              if (goals.isNotEmpty) ...[
                const SizedBox(height: 16),
                GlassPanel(
                  padding: const EdgeInsets.all(20),
                  borderColor: EkkoUColors.voltGreen.withValues(alpha: 0.35),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TRAINING GOALS', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      const SizedBox(height: 8),
                      ...goals.map(
                        (g) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text('• $g', style: EkkoUText.bodyMd(color: Colors.white)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: goalPercent / 100,
                          minHeight: 4,
                          backgroundColor: EkkoUColors.surfaceVariant,
                          color: EkkoUColors.voltGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('BADGES', style: EkkoUText.labelMd(color: EkkoUColors.voltAccent)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: badges.take(4).map((b) {
                    return Chip(
                      label: Text(
                        b['name']?.toString() ?? '',
                        style: EkkoUText.labelSm(color: EkkoUColors.onPrimary),
                      ),
                      backgroundColor: EkkoUColors.voltGreen,
                      side: BorderSide.none,
                    );
                  }).toList(),
                ),
              ],
              if (drills.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('RECOMMENDED DRILLS', style: EkkoUText.labelMd(color: EkkoUColors.dataBlue)),
                const SizedBox(height: 8),
                ...drills.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(12),
                      borderColor: EkkoUColors.dataBlue.withValues(alpha: 0.35),
                      tint: EkkoUColors.dataBlue.withValues(alpha: 0.06),
                      child: Text(d['title']?.toString() ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              const SectionLabel('LATEST REPORTS', color: EkkoUColors.voltGreen),
              const SizedBox(height: 12),
              if (reports.isEmpty)
                GlassPanel(
                  borderColor: EkkoUColors.outlineMuted,
                  child: Text(
                    'No reports yet. Run your first analysis!',
                    style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                  ),
                )
              else
                ...reports.map((r) {
                  final score = (r['overall_score'] as num?)?.toDouble() ?? 0;
                  final color = _scoreColor(score);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(16),
                      borderColor: color.withValues(alpha: 0.4),
                      tint: color.withValues(alpha: 0.06),
                      onTap: () => goFast(context, '/report/${r['id']}'),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '${score.toInt()}',
                                style: EkkoUText.headlineMd(color: color),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Analysis Report', style: EkkoUText.bodyMd(color: Colors.white)),
                                Text(
                                  r['created_at']?.toString().split('T').first ?? '',
                                  style: EkkoUText.labelSm(),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: color),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, {required this.color, required this.icon});
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(12),
      borderColor: color.withValues(alpha: 0.4),
      tint: color.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(label, style: EkkoUText.labelSm(color: color)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: EkkoUText.headlineMd(color: Colors.white)),
        ],
      ),
    );
  }
}
