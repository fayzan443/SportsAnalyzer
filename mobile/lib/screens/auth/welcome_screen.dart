import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_theme.dart';
import '../../widgets/ekkou_widgets.dart';

const _heroImageUrl =
    'https://lh3.googleusercontent.com/aida-public/AB6AXuBNQzi_oYdlV92pUHh_ZgTeQcgRk6lrG3E1EOTCzL5csPi6iNXvhLiJ_B2eoGDqKMCrBSpmeH8UITLOfymp9RPN312y-RtNQKdUluXc2nc6Ta4diDgBd59iInGjraxdDRV27KL-NeFoXeKDRZJT-IfA3RrG1KrsFU2xGp6CRS4WTHuNMhNPORuoIawhAG6ZEhGoHLXauzYPJDEL1psXEp3EBEpFXL6g9hIKqnFGQvQ6amzFZGTKVaHGog6roONuoku0HvxZykZV-2s';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));
    _fade = CurvedAnimation(parent: _entryController, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(begin: const Offset(0, 0.08), end: Offset.zero).animate(_fade);
    Future.delayed(const Duration(milliseconds: 300), () => _entryController.forward());
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.network(_heroImageUrl, fit: BoxFit.cover, scale: 1.05),
          Container(color: Colors.black.withValues(alpha: 0.4)),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [EkkoUColors.surface, EkkoUColors.surface.withValues(alpha: 0.4), Colors.transparent],
                stops: const [0, 0.4, 1],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('EkkoU', style: EkkoUText.headlineMd(color: Colors.white)),
                  Text('PROTOCOL V4.2', style: EkkoUText.labelMd()),
                ],
              ),
            ),
          ),
          Center(
            child: Opacity(
              opacity: 0.2,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 384,
                    height: 384,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 0.5),
                    ),
                    child: Center(
                      child: Container(
                        width: 256,
                        height: 256,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white.withValues(alpha: 0.3), width: 0.5),
                        ),
                      ),
                    ),
                  ),
                  const Positioned(top: 0, child: _CrosshairBar(vertical: true)),
                  const Positioned(bottom: 0, child: _CrosshairBar(vertical: true)),
                  const Positioned(left: 0, child: _CrosshairBar(vertical: false)),
                  const Positioned(right: 0, child: _CrosshairBar(vertical: false)),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: FadeTransition(
              opacity: _fade,
              child: SlideTransition(
                position: _slide,
                child: GlassPanel(
                  padding: const EdgeInsets.all(24),
                  borderRadius: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(color: EkkoUColors.voltAccent, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text('SYSTEM READY: SCANNING', style: EkkoUText.labelSm(color: EkkoUColors.voltAccent)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      RichText(
                        text: TextSpan(
                          style: EkkoUText.displayLg(context).copyWith(color: Colors.white),
                          children: [
                            const TextSpan(text: 'Master Your\n'),
                            TextSpan(
                              text: 'Motion',
                              style: EkkoUText.displayLg(context).copyWith(
                                color: EkkoUColors.voltAccent,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'AI-powered biomechanics analysis for elite performance. Decipher the physics of speed and precision.',
                        style: EkkoUText.bodyLg(),
                      ),
                      const SizedBox(height: 24),
                      VoltButton(
                        label: 'GET STARTED',
                        icon: Icons.arrow_forward,
                        onPressed: () => context.push('/auth/register'),
                      ),
                      const SizedBox(height: 12),
                      VoltButton(
                        label: 'LOGIN',
                        outlined: true,
                        onPressed: () => context.push('/auth/login'),
                      ),
                      const SizedBox(height: 24),
                      const Divider(color: Color(0x1AFFFFFF)),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('NEURAL PROCESSING', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.6))),
                              Text('120 FPS Real-time', style: EkkoUText.labelSm(color: EkkoUColors.onSurface)),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text('ACCURACY RATE', style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.6))),
                              Text('99.8% Precision', style: EkkoUText.labelSm(color: EkkoUColors.voltAccent)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrosshairBar extends StatelessWidget {
  const _CrosshairBar({required this.vertical});
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: vertical ? 4 : 32,
      height: vertical ? 32 : 4,
      color: EkkoUColors.voltAccent,
    );
  }
}
