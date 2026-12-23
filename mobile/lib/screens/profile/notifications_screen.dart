import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _api = ApiClient();
  List<dynamic> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final resp = await _api.get('/notifications');
    if (resp.statusCode == 200 && mounted) {
      setState(() {
        _items = jsonDecode(resp.body) as List;
        _loading = false;
      });
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    await _api.patch('/notifications/read-all', {});
    await _load();
  }

  Future<void> _openNotification(Map<String, dynamic> n) async {
    final id = n['id']?.toString();
    if (id != null) {
      await _api.patch('/notifications/$id/read', {});
    }
    final data = n['data'];
    if (data is Map && data['report_id'] != null && mounted) {
      context.push('/report/${data['report_id']}');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final unread = _items.where((n) => (n as Map)['is_read'] != true).length;

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text('Notifications', style: EkkoUText.headlineMd(color: Colors.white)),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: _markAllRead,
              child: Text('Mark all read', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
          : _items.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.notifications_none, size: 56, color: EkkoUColors.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text('No notifications yet', style: EkkoUText.headlineMd(color: Colors.white)),
                        const SizedBox(height: 8),
                        Text(
                          'You\'ll be notified when your analysis reports are ready.',
                          style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  color: EkkoUColors.voltGreen,
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final n = _items[i] as Map<String, dynamic>;
                      final read = n['is_read'] == true;
                      final sent = n['sent_at']?.toString().replaceFirst('T', ' ').split('.').first ?? '';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () => _openNotification(n),
                          child: GlassPanel(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  read ? Icons.notifications_outlined : Icons.notifications_active,
                                  color: read ? EkkoUColors.onSurfaceVariant : EkkoUColors.voltGreen,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(n['title']?.toString() ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                                      const SizedBox(height: 4),
                                      Text(n['body']?.toString() ?? '', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
                                      const SizedBox(height: 4),
                                      Text(sent, style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.7))),
                                    ],
                                  ),
                                ),
                                if (!read)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(top: 6),
                                    decoration: const BoxDecoration(color: EkkoUColors.voltGreen, shape: BoxShape.circle),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
