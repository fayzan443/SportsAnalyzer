import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';
import '../videos/my_videos_tab.dart';

/// Past analyses and uploaded videos.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with SingleTickerProviderStateMixin {
  final _api = ApiClient();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await _api.get('/reports');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _reports = jsonDecode(resp.body) as List;
          _loading = false;
        });
      } else {
        setState(() {
          _loading = false;
          _error = 'Could not load reports (HTTP ${resp.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load reports. Check API connection.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('My Analyses', style: EkkoUText.headlineLg(color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('REPORTS & UPLOADED VIDEOS', style: EkkoUText.labelMd(color: EkkoUColors.dataBlue)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TabBar(
                controller: _tabs,
                indicatorColor: EkkoUColors.dataBlue,
                indicatorWeight: 3,
                labelColor: EkkoUColors.dataBlue,
                unselectedLabelColor: EkkoUColors.onSurfaceVariant,
                tabs: const [
                  Tab(text: 'REPORTS'),
                  Tab(text: 'VIDEOS'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _ReportsTab(
                    loading: _loading,
                    error: _error,
                    reports: _reports,
                    onRefresh: _load,
                    onNewComparison: () => context.go('/analyze/sport'),
                  ),
                  const MyVideosTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportsTab extends StatelessWidget {
  const _ReportsTab({
    required this.loading,
    required this.reports,
    required this.onRefresh,
    required this.onNewComparison,
    this.error,
  });

  final bool loading;
  final String? error;
  final List<dynamic> reports;
  final Future<void> Function() onRefresh;
  final VoidCallback onNewComparison;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: VoltButton(label: 'NEW COMPARISON', icon: Icons.add, onPressed: onNewComparison),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
              : error != null
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: GlassPanel(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                Text(error!, style: EkkoUText.bodyMd(color: EkkoUColors.error), textAlign: TextAlign.center),
                                TextButton(onPressed: onRefresh, child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen))),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
              : reports.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: GlassPanel(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              children: [
                                const Icon(Icons.compare_arrows, size: 48, color: EkkoUColors.voltGreen),
                                const SizedBox(height: 12),
                                Text('No analyses yet', style: EkkoUText.headlineMd(color: Colors.white), textAlign: TextAlign.center),
                                const SizedBox(height: 8),
                                Text(
                                  'Upload your performance video and a player reference clip to get your first coaching report.',
                                  style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : RefreshIndicator(
                      color: EkkoUColors.voltGreen,
                      onRefresh: onRefresh,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                        itemCount: reports.length,
                        itemBuilder: (_, i) {
                          final r = reports[i] as Map<String, dynamic>;
                          final score = (r['overall_score'] as num?)?.toDouble() ?? 0;
                          final color = EkkoUColors.score(score);
                          final date = r['created_at']?.toString().split('T').first ?? '';
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: GlassPanel(
                              padding: const EdgeInsets.all(16),
                              borderColor: color.withValues(alpha: 0.4),
                              tint: color.withValues(alpha: 0.07),
                              onTap: () => context.push('/report/${r['id']}'),
                              child: Row(
                                children: [
                                  Container(
                                    width: 52,
                                    height: 52,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Center(
                                      child: Text('${score.toInt()}', style: EkkoUText.headlineMd(color: color)),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          r['sport_name'] != null
                                              ? '${r['sport_name']} · ${r['skill_name'] ?? 'Comparison'}'
                                              : 'Video Comparison Report',
                                          style: EkkoUText.bodyMd(color: Colors.white),
                                        ),
                                        Text(date, style: EkkoUText.labelSm()),
                                        Text(
                                          'Similarity ${(r['similarity_score'] as num?)?.toInt() ?? 0}% · Technique ${(r['technique_score'] as num?)?.toInt() ?? 0}%',
                                          style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right, color: color),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}
