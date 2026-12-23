import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../services/app_session_storage.dart';
import '../../widgets/ekkou_widgets.dart';

class SportSelectScreen extends StatefulWidget {
  const SportSelectScreen({super.key});

  @override
  State<SportSelectScreen> createState() => _SportSelectScreenState();
}

class _SportSelectScreenState extends State<SportSelectScreen> {
  final _api = ApiClient();
  final _session = AppSessionStorage();
  String? _selectedSportId;
  String? _selectedSportName;
  String? _selectedSkillId;
  String? _selectedSkillName;
  List<dynamic> _apiSports = [];
  List<dynamic> _skills = [];
  bool _loadingSkills = false;
  bool _loadingSports = true;
  String? _sportsError;
  String? _skillsError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadSports();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GoRouterState.of(context).matchedLocation.startsWith('/onboarding')) {
      _session.setOnboardingStep(AppSessionStorage.stepSport);
    }
  }

  Future<void> _loadSports() async {
    setState(() {
      _loadingSports = true;
      _sportsError = null;
    });
    try {
      final resp = await _api.get('/library/sports', auth: true);
      if (!mounted) return;
      if (resp.statusCode == 200) {
        setState(() {
          _apiSports = jsonDecode(resp.body) as List;
          _loadingSports = false;
          if (_apiSports.isEmpty) {
            _sportsError = 'No sports available yet. Ask an admin to seed the library.';
          }
        });
      } else {
        setState(() {
          _loadingSports = false;
          _sportsError = 'Could not load sports (HTTP ${resp.statusCode}). Check API connection.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingSports = false;
        _sportsError = 'Could not load sports. Check that the API is running on your LAN.';
      });
    }
  }

  Future<void> _loadSkills(String sportId) async {
    setState(() {
      _loadingSkills = true;
      _skills = [];
      _skillsError = null;
      _selectedSkillId = null;
      _selectedSkillName = null;
    });
    try {
      final resp = await _api.get('/library/skills?sport_id=$sportId', auth: true);
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final list = jsonDecode(resp.body) as List;
        setState(() {
          _skills = list;
          _loadingSkills = false;
          if (list.isEmpty) {
            _skillsError = 'No skills found for this sport.';
          }
        });
      } else {
        setState(() {
          _loadingSkills = false;
          _skillsError = 'Could not load skills (HTTP ${resp.statusCode}).';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingSkills = false;
        _skillsError = 'Could not load skills. Check API connection.';
      });
    }
  }

  IconData _iconForSlug(String slug) {
    switch (slug.toLowerCase()) {
      case 'cricket':
        return Icons.sports_cricket;
      case 'basketball':
        return Icons.sports_basketball;
      case 'tennis':
        return Icons.sports_tennis;
      case 'golf':
        return Icons.sports_golf;
      case 'football':
      case 'soccer':
        return Icons.sports_soccer;
      default:
        return Icons.sports;
    }
  }

  Future<void> _onContinue(bool isOnboarding) async {
    if (_selectedSportId == null || _selectedSkillId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a sport and a skill to continue.')),
      );
      return;
    }

    final ctx = {
      'sport_id': _selectedSportId,
      'skill_id': _selectedSkillId,
      'sport_name': _selectedSportName,
      'skill_name': _selectedSkillName,
    };

    if (isOnboarding) {
      setState(() => _saving = true);
      // Persist step before profile update so GoRouter refresh keeps resume on video.
      await _session.setOnboardingStep(AppSessionStorage.stepVideo);
      await _session.saveAnalysisContext(ctx);
      final ok = await context.read<AuthProvider>().updateProfile({
        'sport_preference_ids': [_selectedSportId],
      });
      if (!mounted) return;
      setState(() => _saving = false);
      if (!ok) {
        final detail = context.read<AuthProvider>().error;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(detail ?? 'Could not save sport preference.')),
        );
        return;
      }
    }

    if (!mounted) return;
    context.go('/analyze/video', extra: ctx);
  }

  @override
  Widget build(BuildContext context) {
    final isOnboarding = GoRouterState.of(context).matchedLocation.startsWith('/onboarding');

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: EkkoUHeader(stepLabel: isOnboarding ? 'Step 3 of 4' : null, progress: isOnboarding ? 0.75 : null),
      body: MeshBackground(
        child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            children: [
              const SizedBox(height: 24),
              Text('Select Your Sport', style: EkkoUText.headlineLg(color: Colors.white), textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(
                'Choose your sport so we can coach the right movements.',
                style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              if (_loadingSports)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen)),
                )
              else if (_sportsError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    children: [
                      Text(_sportsError!, style: EkkoUText.bodyMd(color: EkkoUColors.error), textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _loadSports,
                        child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      ),
                    ],
                  ),
                ),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                children: _apiSports.asMap().entries.map((entry) {
                  final i = entry.key;
                  final s = entry.value;
                  final id = s['id'].toString();
                  final name = (s['name'] as String? ?? 'Sport').toUpperCase();
                  final slug = s['slug'] as String? ?? '';
                  final selected = _selectedSportId == id;
                  final accent = EkkoUColors.accentAt(i);
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        setState(() {
                          _selectedSportId = id;
                          _selectedSportName = s['name'] as String? ?? name;
                          _selectedSkillId = null;
                          _selectedSkillName = null;
                        });
                        _loadSkills(id);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        decoration: BoxDecoration(
                          color: selected ? accent.withValues(alpha: 0.12) : EkkoUColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected ? accent : EkkoUColors.outlineMuted,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _iconForSlug(slug),
                              size: 40,
                              color: selected ? accent : EkkoUColors.onSurfaceVariant,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              name,
                              style: EkkoUText.labelMd(color: selected ? accent : EkkoUColors.onSurface),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              if (_selectedSportId != null) ...[
                const SizedBox(height: 32),
                const SectionLabel('SELECT SKILL', color: EkkoUColors.warmOrange),
                const SizedBox(height: 4),
                Text(
                  'Choose the movement you want to compare in your videos.',
                  style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                if (_loadingSkills)
                  const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
                else if (_skillsError != null)
                  Column(
                    children: [
                      Text(_skillsError!, style: EkkoUText.bodyMd(color: EkkoUColors.error)),
                      TextButton(
                        onPressed: _selectedSportId == null ? null : () => _loadSkills(_selectedSportId!),
                        child: Text('Retry', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                      ),
                    ],
                  )
                else
                  ..._skills.asMap().entries.map((entry) {
                    final sk = entry.value;
                    final id = sk['id'].toString();
                    final selected = _selectedSkillId == id;
                    final accent = EkkoUColors.accentAt(entry.key + 2);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GlassPanel(
                        padding: const EdgeInsets.all(16),
                        borderColor: selected ? accent : EkkoUColors.outlineMuted,
                        tint: selected ? accent.withValues(alpha: 0.1) : null,
                        onTap: () => setState(() {
                          _selectedSkillId = id;
                          _selectedSkillName = sk['name'] as String? ?? '';
                        }),
                        child: Row(
                          children: [
                            Icon(
                              selected ? Icons.check_circle : Icons.circle_outlined,
                              color: selected ? accent : EkkoUColors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(sk['name'] as String? ?? '', style: EkkoUText.bodyMd(color: Colors.white)),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
              const SizedBox(height: 32),
              VoltButton(
                label: _saving ? 'SAVING...' : 'CONTINUE',
                icon: Icons.arrow_forward,
                enabled: _selectedSportId != null && _selectedSkillId != null && !_saving,
                onPressed: _selectedSportId == null || _selectedSkillId == null || _saving
                    ? null
                    : () => _onContinue(isOnboarding),
              ),
              const SizedBox(height: 16),
              Text(
                'YOU CAN CHANGE THIS LATER IN PROFILE SETTINGS',
                style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant.withValues(alpha: 0.6)),
                textAlign: TextAlign.center,
              ),
            ],
          ),
      ),
    );
  }
}
