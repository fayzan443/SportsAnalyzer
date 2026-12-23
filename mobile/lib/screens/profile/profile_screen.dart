import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/ekkou_navigation.dart';
import '../../core/ekkou_theme.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_client.dart';
import '../../widgets/ekkou_widgets.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _api = ApiClient();
  Map<String, dynamic>? _subscription;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _loadSubscription();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    final resp = await _api.get('/notifications/unread-count');
    if (resp.statusCode == 200 && mounted) {
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      setState(() => _unreadNotifications = (data['count'] as num?)?.toInt() ?? 0);
    }
  }

  Future<void> _loadSubscription() async {
    final resp = await _api.get('/subscriptions/me');
    if (resp.statusCode == 200 && mounted) {
      setState(() => _subscription = jsonDecode(resp.body) as Map<String, dynamic>);
    }
  }

  String _subscriptionLabel() {
    if (_subscription?['status'] == 'active') {
      final name = _subscription?['plan_name'] ?? 'EkkoU Pro';
      if (_subscription?['billing_type'] == 'lifetime') return '$name · unlocked';
      final oneTime = _subscription?['price_one_time_cents'] as int?;
      if (oneTime != null && oneTime > 0) {
        return '$name · \$${(oneTime / 100).toStringAsFixed(2)} lifetime';
      }
      return name;
    }
    return 'Free — unlock Pro for \$5';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.user;
    final goals = (user?['training_goals'] as List?) ?? [];

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      body: MeshBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 100),
          children: [
            Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      EkkoUColors.voltGreen.withValues(alpha: 0.35),
                      EkkoUColors.dataBlue.withValues(alpha: 0.35),
                    ],
                  ),
                  border: Border.all(color: EkkoUColors.voltGreen, width: 2),
                ),
                child: Center(
                  child: Text(
                    (user?['name'] ?? 'A')[0].toUpperCase(),
                    style: EkkoUText.headlineLg(color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(user?['name'] ?? '', style: EkkoUText.headlineMd(color: Colors.white), textAlign: TextAlign.center),
            Text(
              user?['email'] ?? '',
              style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            if (goals.isNotEmpty) ...[
              const SizedBox(height: 24),
              const SectionLabel('TRAINING GOALS', color: EkkoUColors.voltGreen),
              const SizedBox(height: 8),
              ...goals.asMap().entries.map((entry) {
                final color = EkkoUColors.accentAt(entry.key);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassPanel(
                    padding: const EdgeInsets.all(16),
                    borderColor: color.withValues(alpha: 0.4),
                    tint: color.withValues(alpha: 0.07),
                    child: Row(
                      children: [
                        Icon(Icons.flag, color: color, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(entry.value.toString(), style: EkkoUText.bodyMd(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
            const SizedBox(height: 24),
            const SectionLabel('ACCOUNT', color: EkkoUColors.violet),
            const SizedBox(height: 8),
            GlassPanel(
              padding: EdgeInsets.zero,
              borderColor: EkkoUColors.violet.withValues(alpha: 0.3),
              child: Column(
                children: [
                  _ProfileTile(
                    icon: Icons.settings_outlined,
                    color: EkkoUColors.dataBlue,
                    title: 'Account Settings',
                    subtitle: 'Name, sports, password',
                    onTap: () => goFast(context, '/profile/settings'),
                  ),
                  const Divider(height: 1, color: EkkoUColors.outlineMuted),
                  _ProfileTile(
                    icon: Icons.card_membership,
                    color: EkkoUColors.warmOrange,
                    title: 'EkkoU Pro',
                    subtitle: _subscriptionLabel(),
                    onTap: () async {
                      HapticFeedback.selectionClick();
                      await context.push('/profile/subscription');
                      _loadSubscription();
                    },
                  ),
                  const Divider(height: 1, color: EkkoUColors.outlineMuted),
                  _ProfileTile(
                    icon: Icons.notifications_outlined,
                    color: EkkoUColors.softTeal,
                    title: 'Notifications',
                    subtitle: _unreadNotifications > 0 ? '$_unreadNotifications unread' : null,
                    onTap: () async {
                      HapticFeedback.selectionClick();
                      await context.push('/profile/notifications');
                      _loadUnread();
                    },
                  ),
                  const Divider(height: 1, color: EkkoUColors.outlineMuted),
                  _ProfileTile(
                    icon: Icons.shield_outlined,
                    color: EkkoUColors.voltGreen,
                    title: 'Privacy & Data',
                    subtitle: 'What we collect and your controls',
                    onTap: () => goFast(context, '/profile/privacy'),
                  ),
                  const Divider(height: 1, color: EkkoUColors.outlineMuted),
                  _ProfileTile(
                    icon: Icons.help_outline,
                    color: EkkoUColors.violet,
                    title: 'Help & Support',
                    onTap: () => goFast(context, '/profile/help'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            VoltButton(
              label: 'LOG OUT',
              outlined: true,
              onPressed: () async {
                await auth.logout();
                if (context.mounted) context.go('/auth/login');
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.icon,
    required this.title,
    required this.color,
    this.subtitle,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final Color color;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(title, style: EkkoUText.bodyMd(color: Colors.white)),
      subtitle: subtitle != null ? Text(subtitle!, style: EkkoUText.labelSm()) : null,
      trailing: Icon(Icons.chevron_right, color: color.withValues(alpha: 0.8)),
    );
  }
}
