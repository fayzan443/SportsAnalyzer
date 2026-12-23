import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../core/config.dart';
import 'api_client.dart';

/// Google Play Billing wrapper for the EkkoU Pro lifetime unlock ($5 one-time).
class PlayBillingService {
  PlayBillingService._();

  static final _iap = InAppPurchase.instance;
  static final _api = ApiClient();
  static StreamSubscription<List<PurchaseDetails>>? _purchaseSub;
  static Completer<PurchaseDetails>? _pendingPurchase;
  static bool _initialized = false;

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;

  static Future<bool> isAvailable() async {
    if (!isAndroid) return false;
    return _iap.isAvailable();
  }

  static Future<void> init() async {
    if (!isAndroid || _initialized) return;
    _purchaseSub = _iap.purchaseStream.listen(
      _onPurchaseUpdate,
      onError: (Object e) {
        _pendingPurchase?.completeError(e);
        _pendingPurchase = null;
      },
    );
    _initialized = true;
  }

  static Future<void> dispose() async {
    await _purchaseSub?.cancel();
    _purchaseSub = null;
    _initialized = false;
  }

  static Future<ProductDetails?> loadProduct([String? productId]) async {
    final id = productId ?? ApiConfig.googlePlayProductId;
    if (!await isAvailable()) return null;
    final response = await _iap.queryProductDetails({id});
    if (response.error != null) {
      throw StateError(response.error!.message);
    }
    if (response.productDetails.isEmpty) return null;
    return response.productDetails.first;
  }

  static Future<Map<String, dynamic>> purchase({
    required String productId,
    String planSlug = 'ekkou_pro',
  }) async {
    if (!await isAvailable()) {
      throw StateError('Google Play Billing is not available on this device.');
    }
    final product = await loadProduct(productId);
    if (product == null) {
      throw StateError('In-app product "$productId" was not found in Play Console.');
    }

    _pendingPurchase = Completer<PurchaseDetails>();
    final param = PurchaseParam(productDetails: product);
    final started = await _iap.buyNonConsumable(purchaseParam: param);
    if (!started) {
      _pendingPurchase = null;
      throw StateError('Could not start Google Play purchase.');
    }

    final purchase = await _pendingPurchase!.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () => throw StateError('Purchase timed out.'),
    );

    return _verifyWithBackend(purchase, planSlug: planSlug);
  }

  static Future<Map<String, dynamic>> restore({
    required String productId,
    String planSlug = 'ekkou_pro',
  }) async {
    if (!await isAvailable()) {
      throw StateError('Google Play Billing is not available on this device.');
    }

    final restored = Completer<PurchaseDetails?>();
    late StreamSubscription<List<PurchaseDetails>> sub;
    sub = _iap.purchaseStream.listen((purchases) async {
      for (final p in purchases) {
        if (p.productID == productId &&
            (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored)) {
          if (!restored.isCompleted) restored.complete(p);
        }
      }
    });

    await _iap.restorePurchases();
    final purchase = await restored.future.timeout(
      const Duration(seconds: 30),
      onTimeout: () => null,
    );
    await sub.cancel();

    if (purchase == null) {
      throw StateError('No previous EkkoU Pro purchase found for this Google account.');
    }
    return _verifyWithBackend(purchase, planSlug: planSlug, restore: true);
  }

  static Future<void> _onPurchaseUpdate(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (purchase.status == PurchaseStatus.pending) continue;

      if (purchase.status == PurchaseStatus.error) {
        _pendingPurchase?.completeError(
          StateError(purchase.error?.message ?? 'Purchase failed'),
        );
        _pendingPurchase = null;
        continue;
      }

      if (purchase.status == PurchaseStatus.purchased ||
          purchase.status == PurchaseStatus.restored) {
        if (_pendingPurchase != null && !_pendingPurchase!.isCompleted) {
          _pendingPurchase!.complete(purchase);
          _pendingPurchase = null;
        }
      }

      if (purchase.pendingCompletePurchase) {
        await _iap.completePurchase(purchase);
      }
    }
  }

  static Future<Map<String, dynamic>> _verifyWithBackend(
    PurchaseDetails purchase, {
    required String planSlug,
    bool restore = false,
  }) async {
    final token = purchase.verificationData.serverVerificationData;
    if (token.isEmpty) {
      throw StateError('Google Play did not return a purchase token.');
    }

    final path = restore ? '/subscriptions/google/restore' : '/subscriptions/google/verify';
    final resp = await _api.post(path, {
      'product_id': purchase.productID,
      'purchase_token': token,
      'plan_slug': planSlug,
    });

    if (resp.statusCode != 200) {
      String message = 'Purchase verification failed';
      try {
        final err = jsonDecode(resp.body);
        message = err['detail']?.toString() ?? message;
      } catch (_) {}
      throw StateError(message);
    }

    if (purchase.pendingCompletePurchase) {
      await _iap.completePurchase(purchase);
    }

    return jsonDecode(resp.body) as Map<String, dynamic>;
  }
}
