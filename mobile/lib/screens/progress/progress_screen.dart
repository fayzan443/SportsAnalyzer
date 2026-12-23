import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/ekkou_navigation.dart';
import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});

  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  final _api = ApiClient();
  Map<String, dynamic>? _progress;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final resp = await _api.get('/users/me/progress');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() => _progress = jsonDecode(resp.body) as Map<String, dynamic>);
      } else {
        setState(() => _error = 'Could not load progress (HTTP ${resp.statusCode}).');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load progress. Check API connection.');
    }
  }

  List<FlSpot> _chartSpots(List progression) {
    final reversed = progression.reversed.toList();
    return List.generate(reversed.length, (i) {
      final score = (reversed[i]['score'] as num?)?.toDouble() ?? 0;
      return FlSpot(i.toDouble(), score);
    });
  }

  @override
  Widget build(BuildContext context) {
    final progression = (_progress?['skill_progression'] as List?) ?? [];
    final trends = (_progress?['skill_trends'] as List?) ?? [];
    final badges = (_progress?['badges'] as List?) ?? [];
    final weeklyChange = (_progress?['weekly_improvement']?['change'] as num?)?.toDouble() ?? 0;
    final monthlyAvg = (_progress?['monthly_improvement']?['average'] as num?)?.toDouble() ?? 0;
    final sessions = (_progress?['training_consistency']?['sessions_this_week'] as num?)?.toInt() ?? 0;
    final streak = (_progress?['training_consistency']?['streak_days'] as num?)?.toInt() ?? 0;
    final goalPct = (_progress?['weekly_goal_percent'] as num?)?.toInt() ?? 0;
    final goalTarget = (_progress?['weekly_goal_target'] as num?)?.toInt() ?? 3;
    final reminder = _progress?['practice_reminder'] as Map<String, dynamic>?;
    final weeklyColor = weeklyChange >= 0 ? EkkoUColors.voltGreen : EkkoUColors.error;

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        child: RefreshIndicator(
          color: EkkoUColors.voltGreen,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 100),
            children: [
              Text('Progress', style: EkkoUText.headlineLg(color: Colors.white)),
              const SizedBox(height: 4),
              Text('TRACK YOUR ATHLETIC EVOLUTION', style: EkkoUText.labelMd(color: EkkoUColors.softTeal)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  borderColor: EkkoUColors.error.withValues(alpha: 0.45),
                  child: Column(
                    children: [
                      Text(_error!, style: EkkoUText.bodyMd(color: EkkoUColors.error), textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _load,
                        child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      ),
                    ],
                  ),
                ),
              ],
              if (reminder != null) ...[
                const SizedBox(height: 12),
                GlassPanel(
                  padding: const EdgeInsets.all(14),
                  borderColor: EkkoUColors.softTeal.withValues(alpha: 0.45),
                  tint: EkkoUColors.softTeal.withValues(alpha: 0.08),
                  child: Row(
                    children: [
                      const Icon(Icons.notifications_active, color: EkkoUColors.softTeal, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          reminder['message']?.toString() ?? '',
                          style: EkkoUText.bodyMd(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: ColorStatCard(
                      label: 'WEEKLY',
                      value: '${weeklyChange >= 0 ? '+' : ''}${weeklyChange.toStringAsFixed(1)}',
                      color: weeklyColor,
                      icon: Icons.trending_up,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ColorStatCard(
                      label: 'MONTHLY AVG',
                      value: monthlyAvg.toStringAsFixed(1),
                      color: EkkoUColors.dataBlue,
                      icon: Icons.insights,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ColorStatCard(
                      label: 'SESSIONS',
                      value: '$sessions/$goalTarget',
                      color: EkkoUColors.violet,
                      icon: Icons.fitness_center,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ColorStatCard(
                      label: 'STREAK',
                      value: '$streak days',
                      color: EkkoUColors.warmOrange,
                      icon: Icons.local_fire_department,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: goalPct / 100,
                  minHeight: 6,
                  color: EkkoUColors.voltGreen,
                  backgroundColor: EkkoUColors.surfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text('Weekly goal: $goalPct%', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
              if (progression.length >= 2) ...[
                const SizedBox(height: 24),
                const SectionLabel('SCORE TREND', color: EkkoUColors.dataBlue),
                const SizedBox(height: 12),
                SizedBox(
                  height: 200,
                  child: GlassPanel(
                    padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
                    borderColor: EkkoUColors.dataBlue.withValues(alpha: 0.35),
                    child: LineChart(
                      LineChartData(
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: EkkoUColors.outlineMuted.withValues(alpha: 0.3),
                          ),
                        ),
                        titlesData: const FlTitlesData(
                          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28)),
                          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        ),
                        borderData: FlBorderData(show: false),
                        minY: 0,
                        maxY: 100,
                        lineBarsData: [
                          LineChartBarData(
                            spots: _chartSpots(progression),
                            isCurved: true,
                            color: EkkoUColors.dataBlue,
                            barWidth: 3,
                            belowBarData: BarAreaData(
                              show: true,
                              color: EkkoUColors.dataBlue.withValues(alpha: 0.12),
                            ),
                            dotData: const FlDotData(show: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (trends.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionLabel('PER-SKILL TRENDS', color: EkkoUColors.violet),
                const SizedBox(height: 8),
                ...trends.asMap().entries.map((entry) {
                  final t = entry.value;
                  final change = (t['change'] as num?)?.toDouble() ?? 0;
                  final color = change >= 0 ? EkkoUColors.voltGreen : EkkoUColors.error;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(14),
                      borderColor: EkkoUColors.accentAt(entry.key).withValues(alpha: 0.35),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(t['label']?.toString() ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                          ),
                          Text(
                            '${change >= 0 ? '+' : ''}${change.toStringAsFixed(1)}',
                            style: EkkoUText.headlineMd(color: color),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
              if (badges.isNotEmpty) ...[
                const SizedBox(height: 24),
                const SectionLabel('BADGES', color: EkkoUColors.warmOrange),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: badges.asMap().entries.map((entry) {
                    final color = EkkoUColors.accentAt(entry.key);
                    final b = entry.value;
                    return Chip(
                      avatar: Icon(Icons.emoji_events, size: 16, color: color),
                      label: Text(b['name']?.toString() ?? '', style: EkkoUText.labelSm(color: Colors.white)),
                      backgroundColor: color.withValues(alpha: 0.18),
                      side: BorderSide(color: color.withValues(alpha: 0.4)),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 24),
              const SectionLabel('SCORE HISTORY', color: EkkoUColors.voltGreen),
              const SizedBox(height: 12),
              if (progression.isEmpty)
                GlassPanel(
                  child: Text('No history yet.', style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
                )
              else
                ...progression.map((p) {
                  final score = (p['score'] as num?)?.toDouble() ?? 0;
                  final color = EkkoUColors.score(score);
                  final id = p['report_id']?.toString();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(16),
                      borderColor: color.withValues(alpha: 0.35),
                      tint: color.withValues(alpha: 0.06),
                      onTap: id == null ? null : () => goFast(context, '/report/$id'),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            p['date']?.toString() ?? '',
                            style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                          ),
                          Text('$score', style: EkkoUText.headlineMd(color: color)),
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
