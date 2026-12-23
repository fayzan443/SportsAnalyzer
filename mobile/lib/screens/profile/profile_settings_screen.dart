import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api_errors.dart';
import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/legal_links.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final _api = ApiClient();
  final _name = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  List<dynamic> _sports = [];
  final Set<String> _selectedSports = {};
  String? _skillLevel;
  String? _message;
  bool _saving = false;

  static const _skillLevels = ['beginner', 'intermediate', 'advanced', 'elite'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().user;
      _name.text = user?['name']?.toString() ?? '';
      _skillLevel = user?['skill_level']?.toString();
      for (final id in (user?['sport_preference_ids'] as List?) ?? []) {
        _selectedSports.add(id.toString());
      }
    });
    _loadSports();
  }

  @override
  void dispose() {
    _name.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _loadSports() async {
    final resp = await _api.get('/library/sports');
    if (resp.statusCode == 200 && mounted) {
      setState(() => _sports = jsonDecode(resp.body) as List);
    }
  }

  Future<void> _saveProfile() async {
    setState(() {
      _saving = true;
      _message = null;
    });
    final ok = await context.read<AuthProvider>().updateProfile({
      'name': _name.text.trim(),
      if (_skillLevel != null) 'skill_level': _skillLevel,
      if (_selectedSports.isNotEmpty) 'sport_preference_ids': _selectedSports.toList(),
    });
    if (mounted) {
      setState(() {
        _saving = false;
        _message = ok ? 'Profile updated' : 'Could not update profile';
      });
    }
  }

  Future<void> _changePassword() async {
    if (_newPassword.text.length < 8) {
      setState(() => _message = 'New password must be at least 8 characters');
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    final resp = await _api.post('/users/me/password', {
      'current_password': _currentPassword.text,
      'new_password': _newPassword.text,
    });
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (resp.statusCode == 200) {
        _message = 'Password updated';
        _currentPassword.clear();
        _newPassword.clear();
      } else {
        final err = jsonDecode(resp.body);
        _message = parseApiError(err, fallback: 'Password change failed');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surface,
        foregroundColor: Colors.white,
        title: Text('Account Settings', style: EkkoUText.headlineMd(color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('PROFILE', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
          const SizedBox(height: 8),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _name,
                  style: EkkoUText.bodyMd(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Display name', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: _skillLevel,
                  dropdownColor: EkkoUColors.surfaceContainer,
                  decoration: const InputDecoration(labelText: 'Skill level', border: OutlineInputBorder()),
                  items: _skillLevels
                      .map((l) => DropdownMenuItem(value: l, child: Text(l.toUpperCase(), style: EkkoUText.bodyMd())))
                      .toList(),
                  onChanged: (v) => setState(() => _skillLevel = v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('SPORTS', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
          const SizedBox(height: 8),
          GlassPanel(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _sports.map((s) {
                final id = s['id'].toString();
                final selected = _selectedSports.contains(id);
                return FilterChip(
                  label: Text(s['name']?.toString() ?? '', style: EkkoUText.labelSm(color: selected ? EkkoUColors.onPrimary : Colors.white)),
                  selected: selected,
                  selectedColor: EkkoUColors.voltGreen,
                  onSelected: (v) => setState(() {
                    if (v) {
                      _selectedSports.add(id);
                    } else {
                      _selectedSports.remove(id);
                    }
                  }),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 16),
          VoltButton(label: _saving ? 'SAVING...' : 'SAVE PROFILE', icon: Icons.save, enabled: !_saving, onPressed: _saveProfile),
          const SizedBox(height: 24),
          Text('SECURITY', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
          const SizedBox(height: 8),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _currentPassword,
                  obscureText: true,
                  style: EkkoUText.bodyMd(color: Colors.white),
                  decoration: const InputDecoration(labelText: 'Current password', border: OutlineInputBorder()),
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
                  label: 'CHANGE PASSWORD',
                  icon: Icons.lock,
                  outlined: true,
                  enabled: !_saving,
                  onPressed: _changePassword,
                ),
              ],
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, style: EkkoUText.labelSm(color: EkkoUColors.voltGreen), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 24),
          Text('LEGAL', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
          const SizedBox(height: 8),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.shield_outlined, color: EkkoUColors.voltGreen),
                  title: Text('Privacy & Data', style: EkkoUText.bodyMd(color: Colors.white)),
                  subtitle: Text(
                    'What we collect and how you control it',
                    style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => context.push('/profile/privacy'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined, color: EkkoUColors.dataBlue),
                  title: Text('Privacy Policy', style: EkkoUText.bodyMd(color: Colors.white)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () async {
                    try {
                      await openPrivacyPolicy();
                    } catch (e) {
                      if (context.mounted) {
                        setState(() => _message = e.toString());
                      }
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.gavel_outlined, color: EkkoUColors.violet),
                  title: Text('Terms of Service', style: EkkoUText.bodyMd(color: Colors.white)),
                  trailing: const Icon(Icons.open_in_new, size: 18),
                  onTap: () async {
                    try {
                      await openTermsOfService();
                    } catch (e) {
                      if (context.mounted) {
                        setState(() => _message = e.toString());
                      }
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('DANGER ZONE', style: EkkoUText.labelMd(color: EkkoUColors.error)),
          const SizedBox(height: 8),
          GlassPanel(
            padding: const EdgeInsets.all(16),
            borderColor: EkkoUColors.error.withValues(alpha: 0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Permanently delete your account, videos, and analysis history.',
                  style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                VoltButton(
                  label: 'DELETE ACCOUNT',
                  icon: Icons.delete_forever,
                  outlined: true,
                  enabled: !_saving,
                  onPressed: _saving ? null : _confirmDeleteAccount,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: EkkoUColors.surfaceContainer,
        title: Text('Delete account?', style: EkkoUText.headlineMd(color: Colors.white)),
        content: Text(
          'This cannot be undone. Your account and personal data will be removed.',
          style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: EkkoUColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _message = null;
    });
    final ok = await context.read<AuthProvider>().deleteAccount();
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      context.go('/auth/login');
    } else {
      setState(() => _message = context.read<AuthProvider>().error ?? 'Could not delete account');
    }
  }
}
