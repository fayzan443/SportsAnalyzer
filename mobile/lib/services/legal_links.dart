import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/ekkou_theme.dart';

Future<void> openPrivacyPolicy() => _openUrl(ApiConfig.privacyPolicyUrl);

Future<void> openTermsOfService() => _openUrl(ApiConfig.termsUrl);

/// Google Play payments policy: link to manage purchases on Play Store.
Future<void> openGooglePlayPurchases() =>
    _openUrl('https://play.google.com/store/account/orderhistory');

Future<void> openSupportEmail() async {
  final uri = Uri(
    scheme: 'mailto',
    path: ApiConfig.supportEmail,
    queryParameters: {'subject': 'EkkoU Support'},
  );
  await _openUri(uri);
}

Future<void> _openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null) {
    throw StateError('Invalid URL: $url');
  }
  await _openUri(uri);
}

Future<void> _openUri(Uri uri) async {
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok) {
    throw StateError('Could not open $uri');
  }
}

/// Tappable legal link styled for EkkoU screens.
class LegalLink extends StatelessWidget {
  const LegalLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        label,
        style: EkkoUText.labelSm(color: EkkoUColors.voltAccent).copyWith(
          decoration: TextDecoration.underline,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
