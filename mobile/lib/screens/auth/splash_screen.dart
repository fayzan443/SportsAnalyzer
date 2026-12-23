import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/push_notification_service.dart';
import '../../widgets/ekkou_widgets.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final AnimationController _scanController;
  double _progress = 0;
  Timer? _progressTimer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
    _scanController = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (!mounted) return;
      setState(() {
        _progress = (_progress + 8 + (DateTime.now().millisecond % 7)).clamp(0, 100);
        if (_progress >= 100) {
          _progressTimer?.cancel();
          Future.delayed(const Duration(milliseconds: 800), _navigate);
        }
      });
    });
  }

  void _navigate() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    while (!auth.initialized && mounted) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted) return;
    if (!auth.isAuthenticated) {
      context.go('/welcome');
      return;
    }
    PushNotificationService().registerIfNeeded();
    context.go(auth.resumeRoute ?? '/home');
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    _pulseController.dispose();
    _scanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: Stack(
        children: [
          const MeshBackground(showGrid: true, child: SizedBox.expand()),
          AnimatedBuilder(
            animation: _scanController,
            builder: (_, __) {
              final y = _scanController.value * MediaQuery.sizeOf(context).height;
              return Positioned(
                top: y,
                left: 0,
                right: 0,
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        EkkoUColors.voltGreen.withValues(alpha: 0.15),
                        Colors.transparent,
                      ],
                    ),
                    boxShadow: [BoxShadow(color: EkkoUColors.voltGreen.withValues(alpha: 0.3), blurRadius: 15)],
                  ),
                ),
              );
            },
          ),
          Center(
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (_, __) => Stack(
                alignment: Alignment.center,
                children: [
                  for (final size in [400.0, 600.0, 800.0])
                    _PulseRing(size: size, controller: _pulseController, delay: size / 800),
                ],
              ),
            ),
          ),
          ..._cornerBrackets(),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.biotech_outlined, size: 64, color: EkkoUColors.voltGreen.withValues(alpha: 0.9)),
                const SizedBox(height: 16),
                Text(
                  'EKKOU',
                  style: EkkoUText.headlineLg(color: EkkoUColors.voltGreen).copyWith(
                    fontSize: 40,
                    letterSpacing: 8,
                  ),
                ),
                const SizedBox(height: 8),
                Text('ANALYTICAL VELOCITY', style: EkkoUText.labelMd()),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 48,
            child: Column(
              children: [
                SizedBox(
                  width: 280,
                  height: 1,
                  child: Stack(
                    children: [
                      Container(color: EkkoUColors.outlineVariant.withValues(alpha: 0.3)),
                      FractionallySizedBox(
                        widthFactor: _progress / 100,
                        child: Container(color: EkkoUColors.voltGreen),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 280,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome, size: 14, color: EkkoUColors.voltGreen),
                          const SizedBox(width: 4),
                          Text('POWERED BY EKKOU AI', style: EkkoUText.labelSm(color: EkkoUColors.voltGreen)),
                        ],
                      ),
                      Text('${_progress.toInt().toString().padLeft(2, '0')}%', style: EkkoUText.labelSm()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _cornerBrackets() => [
        Positioned(top: 48, left: 48, child: _CornerBracket(top: true, left: true)),
        Positioned(top: 48, right: 48, child: _CornerBracket(top: true, left: false)),
        Positioned(bottom: 48, left: 48, child: _CornerBracket(top: false, left: true)),
        Positioned(bottom: 48, right: 48, child: _CornerBracket(top: false, left: false)),
      ];
}

class _PulseRing extends StatelessWidget {
  const _PulseRing({required this.size, required this.controller, required this.delay});
  final double size;
  final AnimationController controller;
  final double delay;

  @override
  Widget build(BuildContext context) {
    final t = ((controller.value + delay) % 1.0);
    final scale = 0.33 + t * 0.77;
    final opacity = (1 - t) * 0.2;
    return Transform.scale(
      scale: scale,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: EkkoUColors.voltGreen.withValues(alpha: opacity)),
        ),
      ),
    );
  }
}

class _CornerBracket extends StatelessWidget {
  const _CornerBracket({required this.top, required this.left});
  final bool top;
  final bool left;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        border: Border(
          top: top ? const BorderSide(color: EkkoUColors.voltGreen, width: 2) : BorderSide.none,
          bottom: !top ? const BorderSide(color: EkkoUColors.voltGreen, width: 2) : BorderSide.none,
          left: left ? const BorderSide(color: EkkoUColors.voltGreen, width: 2) : BorderSide.none,
          right: !left ? const BorderSide(color: EkkoUColors.voltGreen, width: 2) : BorderSide.none,
        ),
      ),
    );
  }
}
