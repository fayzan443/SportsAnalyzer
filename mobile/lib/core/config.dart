import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// API base URL. Prefer `--dart-define=API_BASE_URL=...` at build time.
/// Users can override at runtime (saved) when needed.
class ApiConfig {
  static const _prefsKey = 'api_base_url';

  /// Production API via HTTPS gateway → FastAPI. Override at build time for staging.
  static const publicApiV1 = 'https://ekkou.tech/sportsanalyzer/api/v1';

  /// Legacy HTTP host used during local/dev testing only.
  static const devHttpApiV1 = 'http://149.102.159.253/sportsanalyzer/api/v1';

  /// Web OAuth client ID (Google Cloud → Credentials → OAuth 2.0 Client IDs → Web).
  /// Required for Google Sign-In ID tokens on Android/iOS.
  static const googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  /// Google Play one-time product ID (must match Play Console in-app product).
  static const googlePlayProductId = String.fromEnvironment(
    'GOOGLE_PLAY_PRODUCT_ID',
    defaultValue: 'ekkou_pro_lifetime',
  );

  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_URL',
    defaultValue: 'https://ekkou.tech/privacy.html',
  );

  static const termsUrl = String.fromEnvironment(
    'TERMS_URL',
    defaultValue: 'https://ekkou.tech/terms.html',
  );

  static const supportEmail = 'support@ekkou.com';

  static const _envDefault = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: publicApiV1,
  );

  static String? _override;
  static bool _loaded = false;

  /// Current base URL used by [ApiClient] (no trailing slash).
  static String get baseUrl {
    final raw = (_override ?? _envDefault).trim();
    if (raw.endsWith('/')) return raw.substring(0, raw.length - 1);
    return raw;
  }

  static String get compileTimeDefault => _envDefault;

  static Future<void> init() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey)?.trim();
    if (saved != null && saved.isNotEmpty) {
      // Migrate old local/LAN/broken public paths to the PHP gateway URL.
      final stale = saved.contains('127.0.0.1') ||
          saved.contains('localhost') ||
          saved.contains('10.0.2.2') ||
          saved.contains('192.168.') ||
          saved.contains(':8000') ||
          RegExp(r'149\.102\.159\.253/api(/|$)').hasMatch(saved) ||
          (saved.contains('149.102.159.253') && !saved.contains('/sportsanalyzer/api/v1'));
      if (stale && _envDefault == publicApiV1) {
        await prefs.setString(_prefsKey, publicApiV1);
        _override = publicApiV1;
      } else {
        _override = saved;
      }
    }
    _loaded = true;
  }

  /// Health URL for the current API base (…/api/v1 → …/api/health).
  static String get healthUrl {
    final base = baseUrl.replaceFirst(RegExp(r'/v1/?$'), '');
    return '$base/health';
  }

  /// Quick reachability check used by login / API server UI.
  static Future<String?> probeHealth({Duration timeout = const Duration(seconds: 20)}) async {
    try {
      final resp = await http.get(Uri.parse(healthUrl)).timeout(timeout);
      if (resp.statusCode != 200) {
        return 'Health check HTTP ${resp.statusCode} at $healthUrl';
      }
      final body = resp.body.trimLeft().toLowerCase();
      if (body.startsWith('<!doctype') || body.startsWith('<html')) {
        return 'Health URL returned HTML (wrong server path). Expected $publicApiV1';
      }
      if (!body.contains('healthy')) {
        return 'Unexpected health response from $healthUrl';
      }
      return null;
    } catch (e) {
      return 'Cannot open $healthUrl (${e.runtimeType}). Check phone network / Wi‑Fi.';
    }
  }

  static Future<void> setBaseUrl(String url) async {
    var cleaned = url.trim();
    if (cleaned.endsWith('/')) cleaned = cleaned.substring(0, cleaned.length - 1);
    if (!cleaned.endsWith('/v1')) {
      // Accept http://host:8000 and normalize to /v1
      cleaned = cleaned.replaceFirst(RegExp(r'/+$'), '');
      if (!cleaned.endsWith('/v1')) cleaned = '$cleaned/v1';
    }
    _override = cleaned;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, cleaned);
  }

  static Future<void> clearOverride() async {
    _override = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  /// Rewrite media/stream/upload URLs so phones hit the same public API host+path.
  /// Backend often returns `http://127.0.0.1:8000/v1/...` which fails on a device.
  static String resolveMediaUrl(String? url) {
    if (url == null || url.trim().isEmpty) return '';
    final media = Uri.tryParse(url.trim());
    final api = Uri.tryParse(baseUrl);
    if (media == null || api == null || !media.hasScheme || api.host.isEmpty) {
      return url.trim();
    }

    final isLoopback = media.host == '127.0.0.1' ||
        media.host == 'localhost' ||
        media.host == '0.0.0.0' ||
        media.host == '10.0.2.2';
    // Dart Uri.replace(port: null) keeps the old port — treat :8000 as must-rewrite.
    final badPort = media.hasPort && media.port == 8000 && !api.hasPort;
    final needsRewrite =
        isLoopback || media.host != api.host || badPort || media.hasPort != api.hasPort;

    // Public API lives under a path prefix, e.g. /sportsanalyzer/api/v1
    final apiPrefix = baseUrl.replaceFirst(RegExp(r'/v1/?$'), '');
    final prefixUri = Uri.tryParse(apiPrefix);
    final prefixPath = (prefixUri?.path ?? '').replaceAll(RegExp(r'/+$'), '');

    var path = media.path.replaceAll(RegExp(r'/v1/v1/'), '/v1/');
    if (prefixPath.isNotEmpty && path.startsWith('/v1')) {
      path = '$prefixPath$path';
    } else if (prefixPath.isNotEmpty && !path.startsWith(prefixPath)) {
      if (path.startsWith('/v1') || path.startsWith('/docs') || path.startsWith('/health')) {
        path = '$prefixPath$path';
      }
    }

    if (!needsRewrite && path == media.path) return url.trim();

    // Drop :8000 when targeting the public gateway (port 80/443).
    final cleared = media.replace(
      scheme: api.scheme.isEmpty ? media.scheme : api.scheme,
      host: api.host,
      path: path,
    );
    if (api.hasPort) {
      return cleared.replace(port: api.port).toString();
    }
    // Rebuild without an explicit port (Uri.replace cannot clear port via null).
    return Uri(
      scheme: cleared.scheme,
      host: cleared.host,
      path: cleared.path,
      query: cleared.hasQuery ? cleared.query : null,
      fragment: cleared.fragment.isEmpty ? null : cleared.fragment,
    ).toString();
  }
}