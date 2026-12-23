import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

/// Public coach/parent view of a shared report (read-only).
class SharedReportScreen extends StatefulWidget {
  const SharedReportScreen({super.key, required this.token});
  final String token;

  @override
  State<SharedReportScreen> createState() => _SharedReportScreenState();
}

class _SharedReportScreenState extends State<SharedReportScreen> {
  final _api = ApiClient();
  Map<String, dynamic>? _data;
  String? _error;
  final _nameCtrl = TextEditingController(text: 'Coach');
  final _commentCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final resp = await _api.get('/shared/${widget.token}', auth: false);
    if (!mounted) return;
    if (resp.statusCode == 200) {
      setState(() => _data = jsonDecode(resp.body) as Map<String, dynamic>);
    } else {
      setState(() => _error = 'Share link not found or expired');
    }
  }

  Future<void> _addComment() async {
    if (_commentCtrl.text.trim().isEmpty) return;
    final resp = await _api.post('/shared/${widget.token}/comments', {
      'author_name': _nameCtrl.text.trim(),
      'content': _commentCtrl.text.trim(),
    }, auth: false);
    if (!mounted) return;
    if (resp.statusCode == 200) {
      _commentCtrl.clear();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(body: Center(child: Text(_error!, style: const TextStyle(color: EkkoUColors.error))));
    }
    if (_data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)));
    }
    final report = _data!['report'] as Map<String, dynamic>? ?? {};
    final comments = (_data!['comments'] as List?) ?? [];
    final overall = (report['ekko_score'] as num?)?.toInt() ??
        (report['overall_score'] as num?)?.toInt() ??
        0;

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        title: Text('Shared Report', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.pop()),
      ),
      body: MeshBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            GlassPanel(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text('$overall%', style: EkkoUText.displayLg(context).copyWith(color: EkkoUColors.voltGreen)),
                  Text('${report['sport_name']} · ${report['skill_name']}', style: EkkoUText.bodyMd()),
                ],
              ),
            ),
            if (_data!['allow_comments'] == true) ...[
              const SizedBox(height: 20),
              Text('COACH COMMENTS', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
              ...comments.map((c) => Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c['author_name']?.toString() ?? '', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                          Text(c['content']?.toString() ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 12),
              TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Your name')),
              const SizedBox(height: 8),
              TextField(controller: _commentCtrl, maxLines: 3, decoration: const InputDecoration(labelText: 'Add feedback')),
              const SizedBox(height: 8),
              VoltButton(label: 'POST COMMENT', icon: Icons.send, onPressed: _addComment),
            ],
          ],
        ),
      ),
    );
  }
}
