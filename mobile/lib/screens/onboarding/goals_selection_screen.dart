import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/app_session_storage.dart';
import '../../widgets/ekkou_widgets.dart';

class GoalsSelectionScreen extends StatefulWidget {
  const GoalsSelectionScreen({super.key});

  @override
  State<GoalsSelectionScreen> createState() => _GoalsSelectionScreenState();
}

class _GoalsSelectionScreenState extends State<GoalsSelectionScreen> {
  final Set<int> _selected = {};
  bool _saving = false;

  static const _goals = [
    _GoalData(Icons.architecture, 'Improve Form', 'Minimize energy leaks and optimize mechanical efficiency during high-intensity phases.'),
    _GoalData(Icons.speed, 'Increase Speed', 'Optimize acceleration curves and peak velocity through explosive power work.'),
    _GoalData(Icons.health_and_safety_outlined, 'Reduce Injury Risk', 'Identify biomechanical imbalances before they lead to structural fatigue.'),
    _GoalData(Icons.leaderboard_outlined, 'Competitive Benchmarking', 'Compare your movement against a reference athlete you choose to film.'),
  ];

  Future<void> _saveAndContinue() async {
    final goals = _selected.map((i) => _goals[i].title).toList();
    setState(() => _saving = true);
    final session = AppSessionStorage();
    await session.setOnboardingStep(AppSessionStorage.stepSport);
    final ok = await context.read<AuthProvider>().updateProfile({'training_goals': goals});
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      context.push('/onboarding/sport');
    } else {
      final detail = context.read<AuthProvider>().error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(detail ?? 'Could not save goals. Check your connection and try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: const EkkoUHeader(stepLabel: 'Step 2 of 4', progress: 0.5),
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment.center,
                  radius: 0.8,
                  colors: [EkkoUColors.voltGreen.withValues(alpha: 0.08), Colors.transparent],
                ),
              ),
            ),
          ),
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 120),
            children: [
              Text('What are your goals?', style: EkkoUText.headlineLg(color: Colors.white)),
              const SizedBox(height: 8),
              Text(
                'Select at least one focus area. EkkoU will emphasize matching findings in your coaching report.',
                style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
              ),
              const SizedBox(height: 24),
              ...List.generate(_goals.length, (i) {
                final g = _goals[i];
                final active = _selected.contains(i);
                final accent = EkkoUColors.accentAt(i);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() {
                        if (active) {
                          _selected.remove(i);
                        } else {
                          _selected.add(i);
                        }
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: active ? accent.withValues(alpha: 0.12) : EkkoUColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active ? accent : EkkoUColors.outlineMuted,
                            width: active ? 2 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(g.icon, color: accent),
                                ),
                                Icon(
                                  active ? Icons.check_circle : Icons.circle_outlined,
                                  color: active ? accent : EkkoUColors.onSurfaceVariant,
                                  size: 24,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Text(g.title, style: EkkoUText.headlineMd(color: Colors.white)),
                            const SizedBox(height: 4),
                            Text(
                              g.description,
                              style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant).copyWith(fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ClipRect(
              child: Container(
                decoration: const BoxDecoration(
                  color: EkkoUColors.surfaceGlass,
                  border: Border(top: BorderSide(color: EkkoUColors.outlineMuted)),
                ),
                padding: const EdgeInsets.all(24),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: _saving ? null : () => context.pop(),
                        child: Text('Back', style: EkkoUText.labelMd()),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 200,
                        child: VoltButton(
                          label: _saving ? 'SAVING...' : 'CONTINUE',
                          icon: Icons.arrow_forward,
                          enabled: _selected.isNotEmpty && !_saving,
                          onPressed: _selected.isEmpty || _saving ? null : _saveAndContinue,
                        ),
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

class _GoalData {
  const _GoalData(this.icon, this.title, this.description);
  final IconData icon;
  final String title;
  final String description;
}
