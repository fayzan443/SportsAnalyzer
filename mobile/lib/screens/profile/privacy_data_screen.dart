import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/ekkou_theme.dart';
import '../../services/legal_links.dart';
import '../../widgets/ekkou_widgets.dart';

/// In-app data transparency aligned with Google Play Data safety (Sep 2026 policy).
class PrivacyDataScreen extends StatelessWidget {
  const PrivacyDataScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text('Privacy & Data', style: EkkoUText.headlineMd(color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'EkkoU collects only what is needed to analyse your movement and manage your account.',
            style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          const _DataSection(
            title: 'Data we collect',
            items: [
              'Account: email, name, and optional profile details you provide',
              'Videos: performance and reference clips you upload or record for analysis',
              'Usage: analysis scores, progress history, and subscription status',
              'Sign-in: Google/Apple ID tokens when you use social login (no password stored by us for OAuth)',
              'Purchases: Google Play receipt data when you unlock EkkoU Pro',
            ],
          ),
          const SizedBox(height: 16),
          const _DataSection(
            title: 'How we use it',
            items: [
              'Run AI pose comparison and coaching reports',
              'Sync your progress across devices on your account',
              'Verify EkkoU Pro purchase and restore access',
              'Respond to support requests you send us',
            ],
          ),
          const SizedBox(height: 16),
          const _DataSection(
            title: 'Your controls',
            items: [
              'Delete your account anytime in Account Settings (removes personal data from our service)',
              'Camera and gallery are only used when you choose to record or pick a video',
              'We do not sell your personal data',
            ],
          ),
          const SizedBox(height: 20),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.privacy_tip_outlined, color: EkkoUColors.voltGreen),
                  title: Text('Privacy Policy', style: EkkoUText.bodyMd(color: Colors.white)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () async {
                    try {
                      await openPrivacyPolicy();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.gavel_outlined, color: EkkoUColors.dataBlue),
                  title: Text('Terms of Service', style: EkkoUText.bodyMd(color: Colors.white)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () async {
                    try {
                      await openTermsOfService();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.mail_outline, color: EkkoUColors.softTeal),
                  title: Text('Contact: ${ApiConfig.supportEmail}', style: EkkoUText.bodyMd(color: Colors.white)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () async {
                    try {
                      await openSupportEmail();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Policy URL: ${ApiConfig.privacyPolicyUrl}',
            style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _DataSection extends StatelessWidget {
  const _DataSection({required this.title, required this.items});

  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
          const SizedBox(height: 8),
          ...items.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Icon(Icons.circle, size: 6, color: EkkoUColors.voltGreen),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t, style: EkkoUText.bodyMd(color: Colors.white))),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
