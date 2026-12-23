import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class ReportCompareScreen extends StatefulWidget {
  const ReportCompareScreen({super.key, required this.baseReportId});
  final String baseReportId;

  @override
  State<ReportCompareScreen> createState() => _ReportCompareScreenState();
}

class _ReportCompareScreenState extends State<ReportCompareScreen> {
  final _api = ApiClient();
  List<dynamic> _reports = [];
  String? _selectedId;
  Map<String, dynamic>? _comparison;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final resp = await _api.get('/reports');
    if (!mounted) return;
    if (resp.statusCode == 200) {
      setState(() {
        _reports = (jsonDecode(resp.body) as List)
            .where((r) => r['id']?.toString() != widget.baseReportId)
            .toList();
        _loading = false;
      });
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _compare() async {
    if (_selectedId == null) return;
    final resp = await _api.get('/reports/compare?a=${widget.baseReportId}&b=$_selectedId');
    if (!mounted) return;
    if (resp.statusCode == 200) {
      setState(() => _comparison = jsonDecode(resp.body) as Map<String, dynamic>);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surfaceGlass,
        title: Text('Compare Reports', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
        leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => context.pop()),
      ),
      body: MeshBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text('Select a previous report to compare against your current one.', style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
                  const SizedBox(height: 16),
                  if (_reports.isEmpty)
                    GlassPanel(child: Text('No other reports yet.', style: EkkoUText.bodyMd()))
                  else
                    ..._reports.map((r) {
                      final id = r['id'].toString();
                      final selected = _selectedId == id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedId = id),
                          child: GlassPanel(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: EkkoUColors.voltGreen),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('${r['sport_name'] ?? 'Sport'} · ${r['skill_name'] ?? ''}', style: EkkoUText.bodyMd(color: Colors.white)),
                                      Text('${r['overall_score']}% · ${r['created_at']?.toString().split('T').first ?? ''}', style: EkkoUText.labelSm()),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 16),
                  VoltButton(label: 'COMPARE', icon: Icons.compare, enabled: _selectedId != null, onPressed: _compare),
                  if (_comparison != null) ...[
                    const SizedBox(height: 24),
                    Text('COMPARISON RESULT', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                    const SizedBox(height: 8),
                    GlassPanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          _DeltaRow('Overall', _comparison!['delta']?['overall']),
                          _DeltaRow('Similarity', _comparison!['delta']?['similarity']),
                          _DeltaRow('Footwork', _comparison!['delta']?['footwork']),
                          _DeltaRow('Timing', _comparison!['delta']?['timing']),
                          _DeltaRow('Technique', _comparison!['delta']?['technique']),
                          const SizedBox(height: 8),
                          Text(
                            _comparison!['improved'] == true ? 'You improved overall!' : 'Room to grow — keep practicing.',
                            style: EkkoUText.bodyMd(color: _comparison!['improved'] == true ? EkkoUColors.voltGreen : EkkoUColors.voltAccent),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _DeltaRow extends StatelessWidget {
  const _DeltaRow(this.label, this.delta);
  final String label;
  final dynamic delta;

  @override
  Widget build(BuildContext context) {
    final d = (delta as num?)?.toDouble() ?? 0;
    final color = d > 0 ? EkkoUColors.voltGreen : d < 0 ? EkkoUColors.error : EkkoUColors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
          Text('${d > 0 ? '+' : ''}${d.toStringAsFixed(1)}', style: EkkoUText.bodyMd(color: color)),
        ],
      ),
    );
  }
}
