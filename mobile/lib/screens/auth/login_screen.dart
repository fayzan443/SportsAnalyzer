import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/google_auth_service.dart';
import '../../services/legal_links.dart';
import '../../widgets/ekkou_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();

  Future<void> _googleSignIn() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final token = await GoogleAuthService.getIdToken();
      if (!mounted) return;
      final ok = await context.read<AuthProvider>().googleLogin(token);
      if (ok && mounted) {
        context.go(context.read<AuthProvider>().resumeRoute ?? '/home');
      } else if (mounted) {
        final err = context.read<AuthProvider>().error;
        messenger.showSnackBar(SnackBar(content: Text(err ?? 'Google sign-in failed')));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is StateError ? e.message : 'Google sign-in failed';
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        showGrid: true,
        child: Column(
          children: [
            _LoginHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Welcome Back', style: EkkoUText.displayLg(context)),
                    const SizedBox(height: 8),
                    Text(
                      'Sign in to continue your training.',
                      style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    GlassPanel(
                      child: Column(
                        children: [
                          _LoginField(
                            label: 'EMAIL',
                            controller: _email,
                            icon: Icons.person_outline,
                            keyboardType: TextInputType.emailAddress,
                            hint: 'you@example.com',
                          ),
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('PASSWORD', style: EkkoUText.labelMd()),
                              GestureDetector(
                                onTap: () => context.push('/auth/forgot-password'),
                                child: Text(
                                  'Forgot password?',
                                  style: EkkoUText.labelSm(color: EkkoUColors.voltGreen),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _LoginField(
                            controller: _password,
                            icon: Icons.lock_outline,
                            obscureText: true,
                            hint: '••••••••',
                          ),
                          if (auth.error != null) ...[
                            const SizedBox(height: 12),
                            Text(auth.error!, style: const TextStyle(color: EkkoUColors.error)),
                          ],
                          const SizedBox(height: 24),
                          VoltButton(
                            label: 'SIGN IN',
                            icon: Icons.arrow_forward,
                            enabled: !auth.loading,
                            onPressed: auth.loading
                                ? null
                                : () async {
                                    final email = _email.text.trim();
                                    final ok = await auth.login(email, _password.text);
                                    if (ok && context.mounted) {
                                      context.go(auth.resumeRoute ?? '/home');
                                    } else if (context.mounted &&
                                        auth.error?.contains('not verified') == true) {
                                      final result = await auth.resendOtp(email);
                                      if (context.mounted) {
                                        context.push('/auth/otp', extra: {
                                          'email': email,
                                          'dev_otp': result.devOtp,
                                          'dev_mode': result.devMode,
                                        });
                                      }
                                    }
                                  },
                          ),
                          if (auth.loading)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: LinearProgressIndicator(color: EkkoUColors.voltGreen),
                            ),
                          const SizedBox(height: 32),
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: EkkoUColors.outlineVariant.withValues(alpha: 0.3),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Text(
                                  'OR',
                                  style: EkkoUText.labelSm(
                                    color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: EkkoUColors.outlineVariant.withValues(alpha: 0.3),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          if (!kIsWeb)
                            _SocialButton(
                              label: 'Continue with Google',
                              icon: Icons.g_mobiledata,
                              onTap: auth.loading ? () {} : _googleSignIn,
                            ),
                          if (!kIsWeb) ...[
                            const SizedBox(height: 12),
                            FutureBuilder<bool>(
                              future: SignInWithApple.isAvailable(),
                              builder: (context, snap) {
                                if (snap.data != true) return const SizedBox.shrink();
                                return _SocialButton(
                                  label: 'Continue with Apple',
                                  icon: Icons.apple,
                                  onTap: auth.loading
                                      ? () {}
                                      : () async {
                                          try {
                                            final credential =
                                                await SignInWithApple.getAppleIDCredential(
                                              scopes: [
                                                AppleIDAuthorizationScopes.email,
                                                AppleIDAuthorizationScopes.fullName,
                                              ],
                                            );
                                            final token = credential.identityToken;
                                            if (token == null) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      'Apple Sign-In is not configured yet. Use email login.',
                                                    ),
                                                  ),
                                                );
                                              }
                                              return;
                                            }
                                            final authProv = context.read<AuthProvider>();
                                            final ok = await authProv.appleLogin(token);
                                            if (ok && context.mounted) {
                                              context.go('/home');
                                            }
                                          } catch (_) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                const SnackBar(content: Text('Apple sign-in failed')),
                                              );
                                            }
                                          }
                                        },
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    Center(
                      child: Text.rich(
                        TextSpan(
                          text: "Don't have an account? ",
                          style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                          children: [
                            WidgetSpan(
                              child: GestureDetector(
                                onTap: () => context.push('/auth/register'),
                                child: Text(
                                  'Sign up',
                                  style: EkkoUText.bodyMd(color: EkkoUColors.voltGreen)
                                      .copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: Text.rich(
                        TextSpan(
                          style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                          children: [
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
                            const TextSpan(text: ' · '),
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
                          ],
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
    );
  }
}

class _LoginHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: EkkoUColors.outlineMuted)),
          color: Color(0x80111415),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 56,
            child: Row(
              children: [
                const Icon(Icons.bolt, color: EkkoUColors.voltGreen),
                const SizedBox(width: 8),
                Text('EkkoU', style: EkkoUText.headlineMd(color: Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.controller,
    required this.icon,
    this.label,
    this.obscureText = false,
    this.keyboardType,
    this.hint,
  });

  final String? label;
  final TextEditingController controller;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) ...[
          Text(label!, style: EkkoUText.labelMd()),
          const SizedBox(height: 8),
        ],
        Container(
          decoration: BoxDecoration(
            color: EkkoUColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: EkkoUColors.outlineVariant.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              const SizedBox(width: 16),
              Icon(icon, color: EkkoUColors.onSurfaceVariant, size: 20),
              Expanded(
                child: TextField(
                  controller: controller,
                  obscureText: obscureText,
                  keyboardType: keyboardType,
                  style: EkkoUText.bodyMd(),
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: hint,
                    hintStyle: EkkoUText.bodyMd(
                      color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.3),
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 14),
        side: BorderSide(color: EkkoUColors.outlineVariant.withValues(alpha: 0.4)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: EkkoUColors.onSurface),
          const SizedBox(width: 8),
          Text(label, style: EkkoUText.labelMd(color: EkkoUColors.onSurface)),
        ],
      ),
    );
  }
}
