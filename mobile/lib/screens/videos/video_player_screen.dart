import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../widgets/ekkou_video_player.dart';

class VideoPlayerScreen extends StatelessWidget {
  const VideoPlayerScreen({
    super.key,
    required this.title,
    required this.streamUrl,
    this.subtitle,
  });

  final String title;
  final String streamUrl;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text(title, style: EkkoUText.labelMd(color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (subtitle != null) ...[
            Text(subtitle!, style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
            const SizedBox(height: 12),
          ],
          EkkoUVideoPlayer(url: streamUrl, height: 240, autoPlay: true),
        ],
      ),
    );
  }
}

void openVideoPlayer(BuildContext context, {required String title, required String streamUrl, String? subtitle}) {
  context.push('/video/play', extra: {
    'title': title,
    'stream_url': streamUrl,
    if (subtitle != null) 'subtitle': subtitle,
  });
}
