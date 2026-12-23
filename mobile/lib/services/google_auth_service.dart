import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/config.dart';

/// Google Sign-In helper. Requires a Web OAuth client ID as [ApiConfig.googleServerClientId]
/// so Android/iOS can obtain an ID token for the backend.
class GoogleAuthService {
  GoogleAuthService._();

  static bool get isConfigured => ApiConfig.googleServerClientId.isNotEmpty;

  static GoogleSignIn _client() {
    final serverId = ApiConfig.googleServerClientId;
    return GoogleSignIn(
      scopes: const ['email', 'profile'],
      serverClientId: serverId.isEmpty ? null : serverId,
    );
  }

  /// Returns a Google ID token for `POST /auth/google`, or throws a user-facing [StateError].
  static Future<String> getIdToken() async {
    if (!isConfigured) {
      throw StateError(
        'Google Sign-In is not configured. Use email login, or set GOOGLE_SERVER_CLIENT_ID when building the app.',
      );
    }
    final google = _client();
    await google.signOut();
    final account = await google.signIn();
    if (account == null) {
      throw StateError('Google sign-in was cancelled.');
    }
    final auth = await account.authentication;
    var token = auth.idToken;
    if (token == null || token.isEmpty) {
      // Retry once — some devices return the token only after a second auth fetch.
      final again = await account.authentication;
      token = again.idToken;
    }
    if (token == null || token.isEmpty) {
      throw StateError(
        'Google did not return an ID token. Check that GOOGLE_SERVER_CLIENT_ID is the Web client ID '
        'from Google Cloud Console, and that the Android SHA-1 is registered.',
      );
    }
    if (kDebugMode) {
      debugPrint('Google ID token acquired (${token.length} chars)');
    }
    return token;
  }
}
