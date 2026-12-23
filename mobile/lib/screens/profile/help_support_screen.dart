import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../services/legal_links.dart';
import '../../widgets/ekkou_widgets.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen> {
  final _api = ApiClient();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  List<dynamic> _faq = [];
  List<dynamic> _tickets = [];
  bool _loading = true;
  bool _submitting = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final faqResp = await _api.get('/support/faq', auth: false);
    final ticketResp = await _api.get('/support/tickets');
    if (mounted) {
      setState(() {
        if (faqResp.statusCode == 200) _faq = jsonDecode(faqResp.body) as List;
        if (ticketResp.statusCode == 200) _tickets = jsonDecode(ticketResp.body) as List;
        _loading = false;
      });
    }
  }

  Future<void> _submitTicket() async {
    final subject = _subject.text.trim();
    final description = _description.text.trim();
    if (subject.length < 3 || description.length < 10) {
      setState(() => _message = 'Please enter a subject and at least 10 characters in the description.');
      return;
    }
    setState(() {
      _submitting = true;
      _message = null;
    });
    final resp = await _api.post('/support/tickets', {'subject': subject, 'description': description});
    if (!mounted) return;
    if (resp.statusCode == 200) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      _subject.clear();
      _description.clear();
      setState(() => _message = data['message']?.toString() ?? 'Ticket submitted.');
      await _load();
    } else {
      setState(() => _message = 'Could not submit ticket. Please try again.');
    }
    setState(() => _submitting = false);
  }

  Future<void> _emailSupport() async {
    try {
      await openSupportEmail();
    } catch (e) {
      setState(() => _message = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text('Help & Support', style: EkkoUText.headlineMd(color: Colors.white)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Text('FREQUENTLY ASKED', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                const SizedBox(height: 8),
                ..._faq.map((item) {
                  final q = (item as Map)['question']?.toString() ?? '';
                  final a = item['answer']?.toString() ?? '';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassPanel(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(q, style: EkkoUText.bodyMd(color: Colors.white)),
                          const SizedBox(height: 6),
                          Text(a, style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 16),
                Text('CONTACT SUPPORT', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                const SizedBox(height: 8),
                GlassPanel(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _subject,
                        style: EkkoUText.bodyMd(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Subject',
                          labelStyle: EkkoUText.labelSm(),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _description,
                        maxLines: 4,
                        style: EkkoUText.bodyMd(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Describe your issue',
                          labelStyle: EkkoUText.labelSm(),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 8),
                        Text(_message!, style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                      ],
                      const SizedBox(height: 12),
                      VoltButton(
                        label: _submitting ? 'SUBMITTING...' : 'SUBMIT TICKET',
                        icon: Icons.send,
                        enabled: !_submitting,
                        onPressed: _submitting ? null : _submitTicket,
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton(
                          onPressed: _emailSupport,
                          child: Text('Or email support@ekkou.com', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_tickets.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('YOUR TICKETS', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                  const SizedBox(height: 8),
                  ..._tickets.map((t) {
                    final ticket = t as Map<String, dynamic>;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassPanel(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(ticket['subject']?.toString() ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                                  Text(
                                    '${ticket['status']?.toString().toUpperCase() ?? ''} · ${ticket['created_at']?.toString().split('T').first ?? ''}',
                                    style: EkkoUText.labelSm(),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              ticket['status'] == 'resolved' ? Icons.check_circle : Icons.hourglass_empty,
                              color: EkkoUColors.voltGreen,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ],
            ),
    );
  }
}
