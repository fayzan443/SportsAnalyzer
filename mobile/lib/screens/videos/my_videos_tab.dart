import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_video_player.dart';
import '../../widgets/ekkou_widgets.dart';
import 'video_player_screen.dart';

class MyVideosTab extends StatefulWidget {
  const MyVideosTab({super.key});

  @override
  State<MyVideosTab> createState() => _MyVideosTabState();
}

class _MyVideosTabState extends State<MyVideosTab> {
  final _api = ApiClient();
  List<dynamic> _videos = [];
  bool _loading = true;
  String? _error;
  final Set<String> _deleting = {};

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
    try {
      final resp = await _api.get('/videos/mine');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _videos = jsonDecode(resp.body) as List;
          _loading = false;
        });
      } else {
        setState(() {
          _loading = false;
          _error = 'Could not load videos (HTTP ${resp.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load videos. Check API connection.';
      });
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> v) async {
    final id = v['id']?.toString();
    if (id == null || _deleting.contains(id)) return;
    final type = v['video_type'] as String? ?? 'user';
    final name = v['original_filename'] as String? ?? (type == 'user' ? 'performance clip' : 'reference clip');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: EkkoUColors.surface,
        title: Text('Delete video?', style: EkkoUText.headlineMd(color: Colors.white)),
        content: Text(
          'Remove “$name” from your history? Past analysis reports stay available; you just won’t be able to reuse this clip.',
          style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: EkkoUText.labelMd(color: EkkoUColors.onSurfaceVariant)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: EkkoUText.labelMd(color: EkkoUColors.error)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _deleteVideo(id, type);
  }

  Future<void> _deleteVideo(String id, String type) async {
    setState(() => _deleting.add(id));
    try {
      final resp = await _api.delete('/videos/$id?video_type=$type');
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _videos = _videos.where((item) {
            if (item is! Map) return true;
            return item['id']?.toString() != id;
          }).toList();
          _deleting.remove(id);
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Video removed from history')),
        );
      } else {
        setState(() => _deleting.remove(id));
        String detail = 'Delete failed (HTTP ${resp.statusCode})';
        try {
          final body = jsonDecode(resp.body);
          if (body is Map && body['detail'] != null) detail = body['detail'].toString();
        } catch (_) {}
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(detail)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen));
    }
    if (_error != null) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: GlassPanel(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  Text(_error!, style: EkkoUText.bodyMd(color: EkkoUColors.error), textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen))),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (_videos.isEmpty) {
      return ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: GlassPanel(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Icon(Icons.videocam_outlined, size: 48, color: EkkoUColors.voltGreen),
                  const SizedBox(height: 12),
                  Text('No videos yet', style: EkkoUText.headlineMd(color: Colors.white), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  Text(
                    'Uploaded performance and reference clips appear here so you can replay them anytime.',
                    style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return RefreshIndicator(
      color: EkkoUColors.voltGreen,
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        itemCount: _videos.length,
        itemBuilder: (_, i) {
          final v = _videos[i] as Map<String, dynamic>;
          final id = v['id']?.toString() ?? '';
          final type = v['video_type'] as String? ?? 'user';
          final label = type == 'user' ? 'Your Performance' : 'Player Reference';
          final name = v['original_filename'] as String? ?? label;
          final streamUrl = v['stream_url'] as String?;
          final thumb = v['thumbnail_url'] as String?;
          final date = v['created_at']?.toString().split('T').first ?? '';
          final duration = (v['duration_seconds'] as num?)?.toDouble();
          final status = v['status'] as String? ?? '';
          final deleting = _deleting.contains(id);

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: GlassPanel(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                            Text(name, style: EkkoUText.bodyMd(color: Colors.white), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('$date${duration != null ? ' · ${duration.toStringAsFixed(1)}s' : ''}', style: EkkoUText.labelSm()),
                          ],
                        ),
                      ),
                      if (status != 'ready')
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: EkkoUColors.surfaceVariant,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(status.toUpperCase(), style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant)),
                        ),
                      IconButton(
                        tooltip: 'Delete',
                        onPressed: deleting || id.isEmpty ? null : () => _confirmDelete(v),
                        icon: deleting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: EkkoUColors.error),
                              )
                            : const Icon(Icons.delete_outline, color: EkkoUColors.error, size: 22),
                      ),
                    ],
                  ),
                  if (streamUrl != null && streamUrl.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    EkkoUVideoPlayer(url: streamUrl, height: 180),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () => openVideoPlayer(
                            context,
                            title: name,
                            streamUrl: streamUrl,
                            subtitle: label,
                          ),
                          icon: const Icon(Icons.fullscreen, size: 18, color: EkkoUColors.voltGreen),
                          label: Text('Full screen', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                        ),
                        TextButton.icon(
                          onPressed: deleting ? null : () => _confirmDelete(v),
                          icon: const Icon(Icons.delete_outline, size: 18, color: EkkoUColors.error),
                          label: Text('Delete', style: EkkoUText.labelSm(color: EkkoUColors.error)),
                        ),
                      ],
                    ),
                  ] else if (thumb != null) ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(
                        thumb,
                        height: 120,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: deleting ? null : () => _confirmDelete(v),
                        icon: const Icon(Icons.delete_outline, size: 18, color: EkkoUColors.error),
                        label: Text('Delete', style: EkkoUText.labelSm(color: EkkoUColors.error)),
                      ),
                    ),
                  ] else ...[
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: deleting ? null : () => _confirmDelete(v),
                        icon: const Icon(Icons.delete_outline, size: 18, color: EkkoUColors.error),
                        label: Text('Delete', style: EkkoUText.labelSm(color: EkkoUColors.error)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
