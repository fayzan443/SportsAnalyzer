import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// Registers device token for push notifications (FCM scaffold).
class PushNotificationService {
  Future<void> registerIfNeeded() async {
    if (kIsWeb) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('push_registered') == true) return;
    final token = 'dev_${DateTime.now().millisecondsSinceEpoch}';
    final api = ApiClient();
    final resp = await api.post('/notifications/device-token', {
      'token': token,
      'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    });
    if (resp.statusCode == 200) {
      await prefs.setBool('push_registered', true);
    }
  }
}
