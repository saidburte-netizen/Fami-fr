import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_screens.dart';
import '../features/devices/connected_devices_screen.dart';
import '../features/devices/device_detail_screen.dart';
import '../features/devices/device_hub_screen.dart';
import '../features/devices/processor_detail_screen.dart';
import '../features/diagnostics/recovery_screens.dart';
import '../features/home/dashboard_screen.dart';
import '../features/jobs/customer_edit_screen.dart';
import '../features/jobs/job_detail_screen.dart';
import '../features/jobs/job_edit_screen.dart';
import '../features/jobs/jobs_screen.dart';
import '../features/library/downloads_screen.dart';
import '../features/library/firmware_screens.dart';
import '../features/library/knowledge_screens.dart';
import '../features/library/library_screen.dart';
import '../features/library/workflows_screens.dart';
import '../features/more/about_screen.dart';
import '../features/more/more_screen.dart';
import '../features/more/profile_screen.dart';
import '../features/shell/root_shell.dart';
import '../state/auth_controller.dart';
import '../state/core_providers.dart';
import '../state/settings_controller.dart';
import 'routes.dart';

class _RouterRefresh extends ChangeNotifier {
  void ping() => notifyListeners();
}

/// Single app router. Auth/settings changes re-evaluate [GoRouter.redirect].
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh();
  ref.listen<AuthState>(authControllerProvider, (_, __) => refresh.ping());
  ref.listen<SettingsState>(
      settingsControllerProvider, (_, __) => refresh.ping());
  ref.onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final boot = ref.read(bootstrapProvider);
      final loc = state.matchedLocation;
      if (boot.database == null) {
        return loc == Routes.splash ? null : Routes.splash;
      }
      final settings = ref.read(settingsControllerProvider);
      final auth = ref.read(authControllerProvider);
      if (!settings.initialized || !auth.restored) {
        return loc == Routes.splash ? null : Routes.splash;
      }
      // Account creation is administrator-controlled and has no screen or route. Old
      // links to the removed sign-up page land on sign-in (or home when already signed in).
      if (loc == '/register' || loc == '/signup') {
        return auth.isAuthed ? Routes.home : Routes.login;
      }
      final isPublic = loc == Routes.splash ||
          loc == Routes.onboarding ||
          loc == Routes.login ||
          loc == Routes.forgot;
      if (!auth.isAuthed && !isPublic) return Routes.login;
      return null;
    },
    routes: [
      GoRoute(
          path: Routes.splash,
          builder: (context, state) => const SplashScreen()),
      GoRoute(
          path: Routes.onboarding,
          builder: (context, state) => const OnboardingScreen()),
      GoRoute(
          path: Routes.login, builder: (context, state) => const LoginScreen()),
      GoRoute(
          path: Routes.forgot,
          builder: (context, state) => const ForgotPasswordScreen()),

      // ---- Recovery assistant (full-screen flows outside the tab shell)
      GoRoute(
        path: '/recovery/result/:sessionId',
        builder: (context, state) =>
            RecoveryResultScreen(sessionId: state.pathParameters['sessionId']!),
      ),
      GoRoute(
        path: '/recovery/:slug/session',
        builder: (context, state) =>
            RecoverySessionScreen(slug: state.pathParameters['slug']!),
      ),
      GoRoute(
        path: '/recovery/:slug',
        builder: (context, state) =>
            RecoveryAssistantScreen(slug: state.pathParameters['slug']!),
      ),

      // ---- Main tab shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            RootShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                  path: Routes.home,
                  builder: (context, state) => const DashboardScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.devices,
                builder: (context, state) => const DeviceHubScreen(),
                routes: [
                  GoRoute(
                    path: 'processor/:id',
                    builder: (context, state) => ProcessorDetailScreen(
                        processorId: state.pathParameters['id']!),
                  ),
                  GoRoute(
                    path: 'model/:id',
                    builder: (context, state) => DeviceDetailScreen(
                        deviceId: state.pathParameters['id']!),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.jobs,
                builder: (context, state) => const JobsHubScreen(),
                routes: [
                  GoRoute(
                      path: 'history',
                      builder: (context, state) => const RepairHistoryScreen()),
                  GoRoute(
                      path: 'job/:id',
                      builder: (context, state) =>
                          JobDetailScreen(jobId: state.pathParameters['id']!)),
                  GoRoute(
                    path: 'job-edit',
                    builder: (context, state) {
                      final q = state.uri.queryParameters;
                      return JobEditScreen(
                        jobId: q['id'],
                        customerId: q['customerId'],
                        prefillDevice: q['device'],
                        prefillBrand: q['brand'],
                        prefillModel: q['model'],
                        prefillIssue: q['issue'],
                        prefillDiagnosis: q['diagnosis'],
                      );
                    },
                  ),
                  GoRoute(
                    path: 'customer-edit',
                    builder: (context, state) => CustomerEditScreen(
                        customerId: state.uri.queryParameters['id']),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.library,
                builder: (context, state) => const LibraryScreen(),
                routes: [
                  GoRoute(
                      path: 'knowledge',
                      builder: (context, state) => const KnowledgeBaseScreen()),
                  GoRoute(
                      path: 'guide/:slug',
                      builder: (context, state) => GuideDetailScreen(
                          slug: state.pathParameters['slug']!)),
                  GoRoute(
                      path: 'firmware',
                      builder: (context, state) =>
                          const FirmwareCenterScreen()),
                  GoRoute(
                      path: 'firmware/:id',
                      builder: (context, state) => FirmwareDetailScreen(
                          firmwareId: state.pathParameters['id']!)),
                  GoRoute(
                      path: 'firmware-edit',
                      builder: (context, state) => FirmwareEditScreen(
                          firmwareId: state.uri.queryParameters['id'])),
                  GoRoute(
                      path: 'flashing',
                      builder: (context, state) =>
                          const FlashingCenterScreen()),
                  GoRoute(
                      path: 'unlocking',
                      builder: (context, state) =>
                          const UnlockingCenterScreen()),
                  GoRoute(
                      path: 'drivers',
                      builder: (context, state) => const DriverLibraryScreen()),
                  GoRoute(
                      path: 'fault-codes',
                      builder: (context, state) => const FaultCodesScreen()),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.more,
                builder: (context, state) => const MoreScreen(),
                routes: [
                  GoRoute(
                      path: 'connected',
                      builder: (context, state) =>
                          const ConnectedDevicesScreen()),
                  GoRoute(
                    path: 'downloads',
                    builder: (context, state) => const DownloadsScreen(),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        builder: (context, state) => DownloadEditScreen(
                            recordId: state.uri.queryParameters['id']),
                      ),
                    ],
                  ),
                  GoRoute(
                      path: 'sync',
                      builder: (context, state) => const SyncCenterScreen()),
                  GoRoute(
                      path: 'settings',
                      builder: (context, state) => const SettingsScreen()),
                  GoRoute(
                      path: 'profile',
                      builder: (context, state) => const ProfileScreen()),
                  GoRoute(
                      path: 'about',
                      builder: (context, state) => const AboutScreen()),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
