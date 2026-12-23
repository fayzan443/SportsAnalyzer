import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/ekkou_widgets.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.email,
    this.devOtp,
    this.devMode = false,
  });

  final String email;
  final String? devOtp;
  final bool devMode;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _otp = TextEditingController();
  String? _displayOtp;

  bool get _showDevOtp => kDebugMode && (widget.devMode || _displayOtp != null);

  @override
  void initState() {
    super.initState();
    if (kDebugMode) {
      _displayOtp = widget.devOtp;
      if (_displayOtp != null) _otp.text = _displayOtp!;
    }
  }

  Future<void> _resend() async {
    final result = await context.read<AuthProvider>().resendOtp(widget.email);
    if (!mounted) return;
    if (result.success) {
      if (kDebugMode) {
        setState(() => _displayOtp = result.devOtp);
        if (result.devOtp != null) _otp.text = result.devOtp!;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            kDebugMode && result.devOtp != null
                ? 'New code: ${result.devOtp}'
                : 'A new verification code was sent to your email.',
          ),
        ),
      );
    } else {
      final err = context.read<AuthProvider>().error;
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: const EkkoUHeader(),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Verify Identity', style: EkkoUText.headlineLg(color: Colors.white)),
            const SizedBox(height: 8),
            Text(
              'Enter the 6-digit code sent to ${widget.email}',
              style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
            ),
            if (_showDevOtp) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: EkkoUColors.voltGreen.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: EkkoUColors.voltGreen.withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DEV MODE — EMAIL NOT CONFIGURED',
                      style: EkkoUText.labelSm(color: EkkoUColors.voltGreen),
                    ),
                    const SizedBox(height: 8),
                    if (_displayOtp != null)
                      Row(
                        children: [
                          Text('Your code: ', style: EkkoUText.bodyMd()),
                          Text(
                            _displayOtp!,
                            style: EkkoUText.headlineMd(color: EkkoUColors.voltAccent),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy, size: 18, color: EkkoUColors.voltGreen),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _displayOtp!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Code copied')),
                              );
                            },
                          ),
                        ],
                      )
                    else
                      Text(
                        'Check the API server console for the verification code.',
                        style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            GlassPanel(
              child: EkkoUTextField(
                label: 'VERIFICATION CODE',
                controller: _otp,
                icon: Icons.pin_outlined,
                keyboardType: TextInputType.number,
              ),
            ),
            if (auth.error != null) ...[
              const SizedBox(height: 12),
              Text(auth.error!, style: const TextStyle(color: EkkoUColors.error)),
            ],
            const SizedBox(height: 24),
            VoltButton(
              label: 'VERIFY & CONTINUE',
              icon: Icons.arrow_forward,
              enabled: !auth.loading,
              onPressed: auth.loading
                  ? null
                  : () async {
                      final ok = await auth.verifyOtp(widget.email, _otp.text.trim());
                      if (ok && context.mounted) context.go('/onboarding/goals');
                    },
            ),
            const SizedBox(height: 16),
            Center(
              child: TextButton(
                onPressed: auth.loading ? null : _resend,
                child: Text('Resend code', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
