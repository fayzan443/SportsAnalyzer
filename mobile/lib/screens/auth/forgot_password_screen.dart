import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_errors.dart';
import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _api = ApiClient();
  final _email = TextEditingController();
  final _token = TextEditingController();
  final _newPassword = TextEditingController();
  bool _loading = false;
  String? _message;
  bool _emailSent = false;

  @override
  void dispose() {
    _email.dispose();
    _token.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _requestReset() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    final resp = await _api.post('/auth/forgot-password', {'email': _email.text.trim()}, auth: false);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _emailSent = resp.statusCode == 200;
      _message = _emailSent
          ? 'If that email exists, a reset link was sent. In dev, check API console logs for the reset URL.'
          : 'Could not send reset email';
    });
  }

  Future<void> _resetPassword() async {
    setState(() {
      _loading = true;
      _message = null;
    });
    final resp = await _api.post('/auth/reset-password', {
      'token': _token.text.trim(),
      'new_password': _newPassword.text,
    }, auth: false);
    if (!mounted) return;
    if (resp.statusCode == 200) {
      context.go('/auth/login');
      return;
    }
    final err = jsonDecode(resp.body);
    setState(() {
      _loading = false;
      _message = parseApiError(err, fallback: 'Reset failed');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text('Reset Password', style: EkkoUText.headlineMd(color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step 1 — Request reset link', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  style: EkkoUText.bodyMd(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                VoltButton(
                  label: _loading ? 'SENDING...' : 'SEND RESET LINK',
                  icon: Icons.mail_outline,
                  enabled: !_loading,
                  onPressed: _loading ? null : _requestReset,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Step 2 — Set new password', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                const SizedBox(height: 12),
                TextField(
                  controller: _token,
                  style: EkkoUText.bodyMd(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Reset token from email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newPassword,
                  obscureText: true,
                  style: EkkoUText.bodyMd(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'New password', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                VoltButton(
                  label: _loading ? 'UPDATING...' : 'UPDATE PASSWORD',
                  icon: Icons.lock_reset,
                  outlined: true,
                  enabled: !_loading,
                  onPressed: _loading ? null : _resetPassword,
                ),
              ],
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
          ],
        ],
      ),
    );
  }
}
