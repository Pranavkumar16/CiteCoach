import '../features/thinkly/access.dart';
import 'package:citecoach/core/widgets/liquid_glass.dart';
import '../core/database/database_provider.dart';
import '../features/thinkly/scan.dart';
import '../features/thinkly/ask.dart';
import '../features/thinkly/setup.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/constants/constants.dart';
import '../features/chat/presentation/chat_screen.dart';
import '../features/compare/presentation/compare_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/learn/presentation/learn_screen.dart';
import '../features/verify/presentation/verify_screen.dart';
import '../features/library/presentation/library_screen.dart';
import '../features/processing/presentation/document_ready_screen.dart';
import '../features/processing/presentation/processing_screen.dart';
import '../features/reader/presentation/reader_screen.dart';
import '../features/settings/presentation/download_required_screen.dart';
import '../features/settings/presentation/model_info_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/setup/domain/setup_state.dart';
import '../features/setup/presentation/splash_screen.dart';
import '../features/setup/providers/setup_provider.dart';
import '../features/voice/presentation/voice_overlay_screen.dart';

/// Route paths as constants for type-safe navigation.
abstract final class AppRoutes {
  // Setup flow
  static const String splash = '/';
  static const String privacy = '/setup/privacy';
  static const String modelSetup = '/setup/model';
  static const String downloadProgress = '/setup/download';
  static const String setupComplete = '/setup/complete';

  // Main app
  static const String home = '/home';
  static const String verify = '/verify';
  static const String compare = '/compare';
  static const String learn = '/learn';
  static const String library = '/library';
  static const String settings = '/settings';
  static const String modelInfo = '/settings/model-info';

  // Document specific
  static const String processing = '/document/:id/processing';
  static const String documentReady = '/document/:id/ready';
  static const String reader = '/document/:id/reader';
  static const String chat = '/document/:id/chat';

  // Voice overlay
  static const String voice = '/voice';
  static const String voiceInput = '/voice-input';

  // Download required (when user chose "Download Later")
  static const String downloadRequired = '/download-required';

  // Helper to build document routes
  static String documentProcessing(String documentId) =>
      '/document/$documentId/processing';
  static String documentReader(String documentId) =>
      '/document/$documentId/reader';
  static String documentChat(String documentId) => '/document/$documentId/chat';
}

/// Provider for the GoRouter instance.
final appRouterProvider = Provider<GoRouter>((ref) {
  return createRouter(ref);
});

/// Creates the app router with all routes and guards.
GoRouter createRouter(Ref ref) {
  return GoRouter(
    navigatorKey: rootNav,
    initialLocation: AppRoutes.splash,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final setupState = ref.read(setupProvider);
      final currentPath = state.uri.path;

      final setupPaths = [
        AppRoutes.splash,
        AppRoutes.privacy,
        AppRoutes.modelSetup,
        AppRoutes.downloadProgress,
        AppRoutes.setupComplete,
      ];

      final isSetupPath = setupPaths.contains(currentPath);
      final isSetupCompleted = setupState.currentStep == SetupStep.done;

      if (currentPath == AppRoutes.splash &&
          !isSetupCompleted &&
          setupState.currentStep != SetupStep.splash) {
        return setupState.currentStep.routePath;
      }
      if (isSetupCompleted && isSetupPath) return AppRoutes.home;
      if (!isSetupCompleted && !isSetupPath)
        return setupState.currentStep.routePath;

      return null;
    },
    routes: [
      // Setup Flow
      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.privacy,
        name: 'privacy',
        builder: (context, state) => const OfflineSetup(),
      ),
      GoRoute(
        path: AppRoutes.modelSetup,
        name: 'modelSetup',
        builder: (context, state) => const OfflineSetup(),
      ),
      GoRoute(
        path: AppRoutes.downloadProgress,
        name: 'downloadProgress',
        builder: (context, state) => const OfflineSetup(),
      ),
      GoRoute(
        path: AppRoutes.setupComplete,
        name: 'setupComplete',
        builder: (context, state) => const OfflineSetup(),
      ),

      // Main App - Shell Route for bottom navigation
      ShellRoute(
        builder: (context, state, child) {
          return _MainShell(child: child);
        },
        routes: [
          GoRoute(
            path: AppRoutes.home,
            name: 'home',
            builder: (context, state) => const AskScreen(),
          ),
          GoRoute(
              path: '/scan', builder: (context, state) => const ScanScreen()),
          GoRoute(path: '/ask', redirect: (_, __) => '/home'),
          GoRoute(
            path: '/tools',
            builder: (context, state) => const HomeScreen(),
          ),
          GoRoute(
            path: AppRoutes.learn,
            name: 'learn',
            builder: (context, state) => const LearnScreen(),
          ),
          GoRoute(
            path: AppRoutes.compare,
            name: 'compare',
            builder: (context, state) => const CompareScreen(),
          ),
          GoRoute(
            path: AppRoutes.verify,
            name: 'verify',
            builder: (context, state) => const VerifyScreen(),
          ),
          GoRoute(
            path: AppRoutes.library,
            name: 'library',
            builder: (context, state) => const LibraryScreen(),
          ),
          GoRoute(
            path: AppRoutes.settings,
            name: 'settings',
            builder: (context, state) => const SettingsScreen(),
          ),
        ],
      ),

      // Settings sub-routes
      GoRoute(
        path: AppRoutes.modelInfo,
        name: 'modelInfo',
        builder: (context, state) => const ModelInfoScreen(),
      ),

      // Document routes
      GoRoute(
        path: '/document/:id/processing',
        name: 'processing',
        builder: (context, state) {
          final documentId = int.parse(state.pathParameters['id']!);
          return ProcessingScreen(documentId: documentId);
        },
      ),
      GoRoute(
        path: '/document/:id/ready',
        name: 'documentReady',
        builder: (context, state) {
          final documentId = int.parse(state.pathParameters['id']!);
          return DocumentReadyScreen(documentId: documentId);
        },
      ),
      GoRoute(
        path: '/document/:id/reader',
        name: 'reader',
        builder: (context, state) {
          final documentId = int.parse(state.pathParameters['id']!);
          final pageStr = state.uri.queryParameters['page'];
          final initialPage = pageStr != null ? int.tryParse(pageStr) : null;
          return ReaderScreen(documentId: documentId, initialPage: initialPage);
        },
      ),
      GoRoute(
        path: '/document/:id/chat',
        name: 'chat',
        builder: (context, state) {
          final documentId = int.parse(state.pathParameters['id']!);
          // Guard: require model for chat
          final setupState = ref.read(setupProvider);
          if (!setupState.isModelDownloaded) {
            return const DownloadRequiredScreen();
          }
          return ChatScreen(documentId: documentId);
        },
      ),

      // Voice Input
      GoRoute(
        path: AppRoutes.voiceInput,
        name: 'voiceInput',
        builder: (context, state) {
          final documentIdStr = state.uri.queryParameters['documentId'];
          final documentId =
              documentIdStr != null ? int.tryParse(documentIdStr) ?? 0 : 0;
          return VoiceOverlayScreen(documentId: documentId);
        },
      ),

      // Download Required
      GoRoute(
        path: AppRoutes.downloadRequired,
        name: 'downloadRequired',
        builder: (context, state) => const DownloadRequiredScreen(),
      ),
    ],
    errorBuilder: (context, state) => _ErrorScreen(error: state.error),
  );
}

/// Shell widget for main app screens with bottom navigation.
class _MainShell extends ConsumerWidget {
  const _MainShell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(databaseProvider);
    final location = GoRouterState.of(context).uri.path;
    if (!db.hasValue && location != '/scan' && location != '/settings') {
      return Scaffold(
          body: Center(
              child: db.hasError
                  ? FilledButton(
                      onPressed: () => ref.invalidate(databaseProvider),
                      child: const Text('Retry opening local library'))
                  : const CircularProgressIndicator()));
    }
    const paths = [AppRoutes.home, '/scan', AppRoutes.library, AppRoutes.learn];
    final index = paths.indexOf(location);
    if (index < 0) return child;
    return Scaffold(
        extendBody: false,
        body: child,
        bottomNavigationBar: SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: LiquidGlass(
                bar: true,
                radius: 32,
                child: NavigationBar(
                    height: 70,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    surfaceTintColor: Colors.transparent,
                    selectedIndex: index,
                    onDestinationSelected: (i) {
                      if (i != index) context.go(paths[i]);
                    },
                    destinations: const [
                      NavigationDestination(
                          icon: Icon(Icons.chat_bubble_outline), label: 'Chat'),
                      NavigationDestination(
                          icon: Icon(Icons.camera_alt_outlined), label: 'Scan'),
                      NavigationDestination(
                          icon: Icon(Icons.auto_stories_outlined),
                          label: 'Library'),
                      NavigationDestination(
                          icon: Icon(Icons.school_outlined), label: 'Learn')
                    ]))));
  }
}

/// Error screen for unknown routes.
class _ErrorScreen extends StatelessWidget {
  const _ErrorScreen({this.error});
  final Exception? error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Error')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Page not found',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            if (error != null)
              Text(
                error.toString(),
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => context.go(AppRoutes.library),
              child: const Text('Go to Library'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Extension methods for easier navigation.
extension GoRouterExtension on BuildContext {
  void goToChat(String documentId) => go(AppRoutes.documentChat(documentId));

  void goToReader(String documentId, {int? page}) {
    final uri = page != null
        ? '${AppRoutes.documentReader(documentId)}?page=$page'
        : AppRoutes.documentReader(documentId);
    go(uri);
  }

  void goToProcessing(String documentId) =>
      go(AppRoutes.documentProcessing(documentId));
}
