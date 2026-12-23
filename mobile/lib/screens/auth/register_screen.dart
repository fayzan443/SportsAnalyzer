import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/legal_links.dart';
import '../../widgets/ekkou_widgets.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _obscurePassword = true;
  bool _termsAccepted = false;
  String? _localError;

  String? _validateForm() {
    if (_name.text.trim().isEmpty) return 'Please enter your full name';
    if (_email.text.trim().isEmpty) return 'Please enter your email address';
    if (_password.text.length < 8) return 'Password must be at least 8 characters';
    if (_password.text != _confirmPassword.text) return 'Passwords do not match';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const SizedBox(height: 24),
                Text('EkkoU', style: EkkoUText.headlineMd(color: Colors.white)),
                const SizedBox(height: 8),
                Text('Create your account', style: EkkoUText.labelMd()),
                const SizedBox(height: 32),
                GlassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sign up', style: EkkoUText.headlineLg(color: Colors.white)),
                      const SizedBox(height: 4),
                      Text(
                        'Enter your details to get started.',
                        style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 24),
                      EkkoUTextField(label: 'FULL NAME', controller: _name, icon: Icons.person_outline),
                      const SizedBox(height: 20),
                      EkkoUTextField(
                        label: 'EMAIL ADDRESS',
                        controller: _email,
                        icon: Icons.alternate_email,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 20),
                      EkkoUTextField(
                        label: 'PASSWORD',
                        controller: _password,
                        icon: Icons.lock_outline,
                        obscureText: _obscurePassword,
                        suffix: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility : Icons.visibility_off,
                            color: EkkoUColors.onSurfaceVariant,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Minimum 8 characters',
                          style: EkkoUText.labelSm(
                            color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      EkkoUTextField(
                        label: 'CONFIRM PASSWORD',
                        controller: _confirmPassword,
                        icon: Icons.verified_user_outlined,
                        obscureText: true,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            value: _termsAccepted,
                            onChanged: (v) => setState(() => _termsAccepted = v ?? false),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Text.rich(
                                TextSpan(
                                  text: 'I agree to the ',
                                  style: EkkoUText.labelSm(),
                                  children: [
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.baseline,
                                      baseline: TextBaseline.alphabetic,
                                      child: LegalLink(
                                        label: 'Terms of Service',
                                        onTap: () async {
                                          try {
                                            await openTermsOfService();
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text(e.toString())),
                                              );
                                            }
                                          }
                                        },
                                      ),
                                    ),
                                    const TextSpan(text: ' and '),
                                    WidgetSpan(
                                      alignment: PlaceholderAlignment.baseline,
                                      baseline: TextBaseline.alphabetic,
                                      child: LegalLink(
                                        label: 'Privacy Policy',
                                        onTap: () async {
                                          try {
                                            await openPrivacyPolicy();
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text(e.toString())),
                                              );
                                            }
                                          }
                                        },
                                      ),
                                    ),
                                    const TextSpan(text: '.'),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_localError != null || auth.error != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _localError ?? auth.error!,
                          style: const TextStyle(color: EkkoUColors.error),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: auth.loading || !_termsAccepted
                              ? null
                              : () async {
                                  final validationError = _validateForm();
                                  if (validationError != null) {
                                    setState(() => _localError = validationError);
                                    return;
                                  }
                                  setState(() => _localError = null);
                                  final result = await auth.register(
                                    _email.text.trim(),
                                    _password.text,
                                    _name.text.trim(),
                                  );
                                  if (result.success && context.mounted) {
                                    context.push('/auth/otp', extra: {
                                      'email': _email.text.trim(),
                                      'dev_otp': result.devOtp,
                                      'dev_mode': result.devMode,
                                    });
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: EkkoUColors.voltAccent,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            shadowColor: EkkoUColors.voltAccent.withValues(alpha: 0.3),
                            elevation: 8,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.how_to_reg),
                              const SizedBox(width: 8),
                              Text('CREATE ACCOUNT', style: EkkoUText.headlineMd(color: Colors.black)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Divider(color: EkkoUColors.outlineMuted),
                      const SizedBox(height: 16),
                      Center(
                        child: Text.rich(
                          TextSpan(
                            text: 'Already have an account? ',
                            style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                            children: [
                              WidgetSpan(
                                child: GestureDetector(
                                  onTap: () => context.push('/auth/login'),
                                  child: Text(
                                    'Login',
                                    style: EkkoUText.bodyMd(color: EkkoUColors.voltAccent)
                                        .copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
