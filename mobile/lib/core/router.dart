import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../screens/analysis/analysis_processing_screen.dart';
import '../screens/analysis/camera_preview_screen.dart';
import '../screens/analysis/keyframe_marking_screen.dart';
import '../screens/analysis/report_compare_screen.dart';
import '../screens/analysis/report_screen.dart';
import '../screens/analysis/shared_report_screen.dart';
import '../screens/analysis/sport_select_screen.dart';
import '../screens/analysis/video_capture_screen.dart';
import '../screens/auth/forgot_password_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/otp_screen.dart';
import '../screens/auth/register_screen.dart';
import '../screens/auth/splash_screen.dart';
import '../screens/auth/welcome_screen.dart';
import '../screens/home/dashboard_screen.dart';
import '../screens/home/main_shell.dart';
import '../screens/library/library_screen.dart';
import '../screens/onboarding/goals_selection_screen.dart';
import '../screens/progress/progress_screen.dart';
import '../screens/profile/help_support_screen.dart';
import '../screens/profile/notifications_screen.dart';
import '../screens/profile/privacy_data_screen.dart';
import '../screens/profile/profile_settings_screen.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/profile/subscription_screen.dart';
import '../screens/videos/video_player_screen.dart';
import '../services/app_session_storage.dart';

GoRouter createAppRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: auth,
    redirect: (context, state) {
      final auth = context.read<AuthProvider>();
      final loc = state.matchedLocation;

      if (!auth.initialized) return null;

      final isPublic = loc == '/splash' || loc == '/welcome' || loc.startsWith('/auth') || loc.startsWith('/shared');
      // Onboarding requires auth; analyze requires auth (no anonymous mid-flow uploads).
      if (!auth.isAuthenticated && !isPublic) {
        return '/welcome';
      }

      if (auth.isAuthenticated && !auth.onboardingCompleted) {
        if (loc.startsWith('/auth') || loc == '/splash' || loc == '/welcome') {
          return auth.resumeRoute ?? '/onboarding/goals';
        }
      }

      if (auth.isAuthenticated && (loc.startsWith('/auth') || loc == '/splash' || loc == '/welcome')) {
        return auth.resumeRoute ?? (auth.onboardingCompleted ? '/home' : '/onboarding/goals');
      }

      if (auth.isAuthenticated && AppSessionStorage.isShellRoute(loc)) {
        auth.saveLastRoute(loc);
      }

      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, __) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, __) => const WelcomeScreen()),
      GoRoute(path: '/auth/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/auth/forgot-password', builder: (_, __) => const ForgotPasswordScreen()),
      GoRoute(path: '/auth/register', builder: (_, __) => const RegisterScreen()),
      GoRoute(
        path: '/auth/otp',
        builder: (_, state) {
          final extra = state.extra;
          var email = '';
          String? devOtp;
          var devMode = false;
          if (extra is Map) {
            email = extra['email'] as String? ?? '';
            devOtp = extra['dev_otp'] as String?;
            devMode = extra['dev_mode'] == true;
          } else if (extra is String) {
            email = extra;
          }
          return OtpScreen(email: email, devOtp: devOtp, devMode: devMode);
        },
      ),
      GoRoute(path: '/onboarding/goals', builder: (_, __) => const GoalsSelectionScreen()),
      GoRoute(path: '/onboarding/sport', builder: (_, __) => const SportSelectScreen()),
      GoRoute(
        path: '/shared/:token',
        builder: (_, state) => SharedReportScreen(token: state.pathParameters['token']!),
      ),
      ShellRoute(
        builder: (_, __, child) => MainShell(child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, __) => const DashboardScreen()),
          GoRoute(path: '/library', builder: (_, __) => const LibraryScreen()),
          GoRoute(path: '/progress', builder: (_, __) => const ProgressScreen()),
          GoRoute(path: '/profile', builder: (_, __) => const ProfileScreen()),
          GoRoute(path: '/profile/subscription', builder: (_, __) => const SubscriptionScreen()),
          GoRoute(path: '/profile/notifications', builder: (_, __) => const NotificationsScreen()),
          GoRoute(path: '/profile/help', builder: (_, __) => const HelpSupportScreen()),
          GoRoute(path: '/profile/settings', builder: (_, __) => const ProfileSettingsScreen()),
          GoRoute(path: '/profile/privacy', builder: (_, __) => const PrivacyDataScreen()),
          GoRoute(
            path: '/video/play',
            builder: (_, state) {
              final extra = state.extra;
              var title = 'Video';
              var streamUrl = '';
              String? subtitle;
              if (extra is Map) {
                title = extra['title'] as String? ?? title;
                streamUrl = extra['stream_url'] as String? ?? '';
                subtitle = extra['subtitle'] as String?;
              }
              return VideoPlayerScreen(title: title, streamUrl: streamUrl, subtitle: subtitle);
            },
          ),
          GoRoute(path: '/analyze/sport', builder: (_, __) => const SportSelectScreen()),
          GoRoute(path: '/analyze/video', builder: (_, __) => const VideoCaptureScreen()),
          GoRoute(
            path: '/analyze/keyframes',
            builder: (_, state) {
              final extra = state.extra;
              final args = extra is Map<String, dynamic>
                  ? extra
                  : (extra is Map ? Map<String, dynamic>.from(extra) : <String, dynamic>{});
              return KeyframeMarkingScreen(args: args);
            },
          ),
          GoRoute(path: '/analyze/camera', builder: (_, __) => const CameraPreviewScreen()),
          GoRoute(
            path: '/analyze/processing/:id',
            builder: (_, state) => AnalysisProcessingScreen(analysisId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/report/compare/:id',
            builder: (_, state) => ReportCompareScreen(baseReportId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/report/:id',
            builder: (_, state) => ReportScreen(reportId: state.pathParameters['id']!),
          ),
        ],
      ),
    ],
  );
}
