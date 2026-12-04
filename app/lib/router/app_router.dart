import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/screens/appearance_screen.dart';
import 'package:nexus_driver/screens/auth_screen.dart';
import 'package:nexus_driver/screens/calculator_screen.dart';
import 'package:nexus_driver/screens/camera_settings_screen.dart';
import 'package:nexus_driver/screens/cdg_settings_screen.dart';
import 'package:nexus_driver/screens/copilot_screen.dart';
import 'package:nexus_driver/screens/dashboard_screen.dart';
import 'package:nexus_driver/screens/history_screen.dart';
import 'package:nexus_driver/screens/plans_screen.dart';
import 'package:nexus_driver/screens/profile_screen.dart';
import 'package:nexus_driver/screens/report_error_screen.dart';
import 'package:nexus_driver/screens/settings_screen.dart';
import 'package:nexus_driver/screens/tutorial_screen.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/shell/nexus_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

GoRouter buildRouter(NexusAuthService auth) {
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) {
      final logged = auth.isLoggedIn;
      final isAuth = state.matchedLocation == '/auth';
      if (!logged && !isAuth) return '/auth';
      if (logged && isAuth) return '/';

      return null;
    },
    routes: [
      GoRoute(
        path: '/auth',
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: '/tutorial',
        builder: (context, state) => const TutorialScreen(),
      ),
      GoRoute(
        path: '/calculator',
        builder: (context, state) => const Scaffold(
          body: SafeArea(child: CalculatorScreen()),
        ),
      ),
      GoRoute(
        path: '/cdg',
        builder: (context, state) => const CdgSettingsScreen(),
      ),
      GoRoute(
        path: '/appearance',
        builder: (context, state) => const AppearanceScreen(),
      ),
      GoRoute(
        path: '/camera',
        builder: (context, state) => const CameraSettingsScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/report',
        builder: (context, state) => const ReportErrorScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return NexusShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/copilot',
                builder: (context, state) => const CopilotScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/plans',
                builder: (context, state) => const PlansScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
