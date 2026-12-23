import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../../core/config.dart';
import '../../core/ekkou_theme.dart';
import '../../services/api_client.dart';
import '../../services/legal_links.dart';
import '../../services/play_billing_service.dart';
import '../../widgets/ekkou_widgets.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final _api = ApiClient();
  Map<String, dynamic>? _subscription;
  Map<String, dynamic>? _plan;
  ProductDetails? _playProduct;
  bool _loading = true;
  bool _purchasing = false;
  String? _billingNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    PlayBillingService.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await PlayBillingService.init();

    final subResp = await _api.get('/subscriptions/me');
    final plansResp = await _api.get('/plans', auth: true);

    ProductDetails? playProduct;
    String? billingNote;
    if (PlayBillingService.isAndroid) {
      try {
        final productId = ApiConfig.googlePlayProductId;
        playProduct = await PlayBillingService.loadProduct(productId);
        if (playProduct == null) {
          billingNote = 'Play product "$productId" not found — create it as a one-time in-app product.';
        }
      } catch (e) {
        billingNote = e.toString();
      }
    }

    if (mounted) {
      setState(() {
        if (subResp.statusCode == 200) {
          _subscription = jsonDecode(subResp.body) as Map<String, dynamic>;
        }
        if (plansResp.statusCode == 200) {
          final plans = jsonDecode(plansResp.body) as List;
          if (plans.isNotEmpty) {
            _plan = plans.firstWhere(
              (p) => (p as Map)['slug'] == 'ekkou_pro',
              orElse: () => plans.first,
            ) as Map<String, dynamic>;
          }
        }
        _playProduct = playProduct;
        _billingNote = billingNote;
        _loading = false;
      });
    }
  }

  int? get _oneTimeCents {
    final fromPlan = _plan?['price_one_time_cents'] as int?;
    if (fromPlan != null && fromPlan > 0) return fromPlan;
    return 500;
  }

  String _formatPrice() {
    if (_playProduct != null) return _playProduct!.price;
    final cents = _oneTimeCents ?? 500;
    return '\$${(cents / 100).toStringAsFixed(2)}';
  }

  String get _productId {
    final fromPlan = _plan?['google_play_product_id']?.toString();
    if (fromPlan != null && fromPlan.isNotEmpty) return fromPlan;
    return ApiConfig.googlePlayProductId;
  }

  bool get _isLifetime {
    return _subscription?['billing_type'] == 'lifetime' ||
        (_plan?['billing_type'] == 'lifetime') ||
        (_plan?['price_one_time_cents'] as int? ?? 0) > 0;
  }

  Future<void> _purchase() async {
    setState(() => _purchasing = true);
    try {
      if (PlayBillingService.isAndroid) {
        await PlayBillingService.purchase(
          productId: _productId,
          planSlug: _plan?['slug']?.toString() ?? 'ekkou_pro',
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('EkkoU Pro unlocked — thank you!')),
        );
        await _load();
        return;
      }

      if (kReleaseMode) {
        throw StateError('In-app purchase is not available on this platform yet.');
      }
      final resp = await _api.post('/subscriptions/activate', {
        'plan_slug': _plan?['slug'] ?? 'ekkou_pro',
      });
      if (!mounted) return;
      if (resp.statusCode == 200) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('EkkoU Pro unlocked (dev mode)!')),
        );
        await _load();
      } else {
        final err = jsonDecode(resp.body);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err['detail']?.toString() ?? 'Purchase failed')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is StateError ? e.message : 'Purchase failed';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _purchasing = false);
    }
  }

  Future<void> _restore() async {
    setState(() => _purchasing = true);
    try {
      await PlayBillingService.restore(
        productId: _productId,
        planSlug: _plan?['slug']?.toString() ?? 'ekkou_pro',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('EkkoU Pro restored!')),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      final msg = e is StateError ? e.message : 'Restore failed';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } finally {
      if (mounted) setState(() => _purchasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isActive = _subscription?['status'] == 'active';
    final limits = _plan?['limits'] as Map<String, dynamic>? ?? {};
    final maxAnalyses = limits['analyses_per_month'];
    final used = _subscription?['analyses_used'] as int? ?? 0;
    final unlimited = maxAnalyses == -1 || maxAnalyses == null;

    return Scaffold(
      backgroundColor: EkkoUColors.surface,
      appBar: AppBar(
        backgroundColor: EkkoUColors.surfaceGlass,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: EkkoUColors.onSurface),
          onPressed: () => context.pop(),
        ),
        title: Text('Unlock EkkoU Pro', style: EkkoUText.headlineMd(color: EkkoUColors.voltGreen)),
      ),
      body: MeshBackground(
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: EkkoUColors.voltGreen))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  GlassPanel(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_plan?['name']?.toString() ?? 'EkkoU Pro', style: EkkoUText.headlineLg(color: Colors.white)),
                        const SizedBox(height: 8),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(_formatPrice(), style: EkkoUText.headlineLg(color: EkkoUColors.voltGreen)),
                            Text(' one-time', style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant)),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const _FeatureRow('Lifetime access — pay once, keep forever'),
                        const _FeatureRow('Video pose comparison (MediaPipe + DTW)'),
                        const _FeatureRow('Detailed joint-angle coaching reports'),
                        _FeatureRow(unlimited ? 'Unlimited video analyses' : '$maxAnalyses analyses per month'),
                        const _FeatureRow('Upload your clip + player reference'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isActive) ...[
                    GlassPanel(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.check_circle, color: EkkoUColors.voltGreen),
                              const SizedBox(width: 8),
                              Text('UNLOCKED', style: EkkoUText.labelMd(color: EkkoUColors.voltGreen)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Plan: ${_subscription?['plan_name'] ?? 'EkkoU Pro'}',
                            style: EkkoUText.bodyMd(color: Colors.white),
                          ),
                          if (_isLifetime)
                            Text('Lifetime access', style: EkkoUText.labelSm())
                          else if (!unlimited)
                            Text('Analyses used: $used / $maxAnalyses this month', style: EkkoUText.labelSm())
                          else
                            Text('Analyses run: $used', style: EkkoUText.labelSm()),
                        ],
                      ),
                    ),
                  ] else ...[
                    Text(
                      'Unlock EkkoU Pro with a single \$5 payment to run AI video comparisons and full coaching reports.',
                      style: EkkoUText.bodyMd(color: EkkoUColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    VoltButton(
                      label: _purchasing ? 'PROCESSING...' : 'UNLOCK — ${_formatPrice()}',
                      icon: Icons.lock_open,
                      enabled: !_purchasing,
                      onPressed: _purchasing ? null : _purchase,
                    ),
                  ],
                  if (PlayBillingService.isAndroid) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton(
                        onPressed: _purchasing ? null : _restore,
                        child: Text(
                          'Restore purchase',
                          style: EkkoUText.labelSm(color: EkkoUColors.voltGreen),
                        ),
                      ),
                    ),
                    Center(
                      child: TextButton(
                        onPressed: _purchasing
                            ? null
                            : () async {
                                try {
                                  await openGooglePlayPurchases();
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(e.toString())),
                                    );
                                  }
                                }
                              },
                        child: Text(
                          'Manage purchases on Google Play',
                          style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    PlayBillingService.isAndroid
                        ? 'One-time purchase through Google Play. No recurring charges.'
                        : 'Dev builds can unlock without payment. Production Android uses Google Play Billing.',
                    style: EkkoUText.labelSm(color: EkkoUColors.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  if (_billingNote != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _billingNote!,
                      style: EkkoUText.labelSm(color: EkkoUColors.error),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.check, size: 18, color: EkkoUColors.voltGreen),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: EkkoUText.bodyMd(color: Colors.white))),
        ],
      ),
    );
  }
}
