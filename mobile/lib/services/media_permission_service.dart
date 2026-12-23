import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ekkou_theme.dart';
import 'legal_links.dart';

/// Google Play / Data safety: explain camera and gallery access before first use.
enum MediaAccessKind { camera, gallery }

class MediaPermissionService {
  static const _cameraKey = 'media_consent_camera_v1';
  static const _galleryKey = 'media_consent_gallery_v1';

  static Future<bool> ensureConsent(BuildContext context, MediaAccessKind kind) async {
    final prefs = await SharedPreferences.getInstance();
    final key = kind == MediaAccessKind.camera ? _cameraKey : _galleryKey;
    if (prefs.getBool(key) == true) return true;
    if (!context.mounted) return false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _MediaConsentDialog(kind: kind),
    );
    if (accepted == true) {
      await prefs.setBool(key, true);
      return true;
    }
    return false;
  }
}

class _MediaConsentDialog extends StatelessWidget {
  const _MediaConsentDialog({required this.kind});

  final MediaAccessKind kind;

  String get _title =>
      kind == MediaAccessKind.camera ? 'Camera & microphone access' : 'Video library access';

  String get _body => kind == MediaAccessKind.camera
      ? 'EkkoU uses your camera and microphone only when you record a training clip. '
          'Videos are uploaded to your account for pose analysis — we do not access your camera in the background.'
      : 'EkkoU accesses videos you select so you can compare your form to a player reference. '
          'We only upload the clips you choose; we do not scan your entire library.';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: EkkoUColors.surfaceContainer,
      title: Text(_title, style: EkkoUText.headlineMd(color: Colors.white)),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_body, style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
            const SizedBox(height: 12),
            Text(
              'See our Privacy Policy for how we handle your data.',
              style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                try {
                  await openPrivacyPolicy();
                } catch (_) {}
              },
              child: Text('Privacy Policy', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Continue', style: TextStyle(color: EkkoUColors.voltGreen)),
        ),
      ],
    );
  }
}
