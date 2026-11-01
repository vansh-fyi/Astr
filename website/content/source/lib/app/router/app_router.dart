import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/catalog/presentation/screens/catalog_screen.dart';
import '../../features/catalog/presentation/screens/object_detail_screen.dart';
import '../../features/dashboard/presentation/home_screen.dart';
import '../../features/forecast/presentation/forecast_screen.dart';
import '../../features/profile/domain/entities/user_location.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/providers/tos_provider.dart';
import '../../features/profile/presentation/screens/add_location_screen.dart';
import '../../features/profile/presentation/screens/locations_screen.dart';
import '../../features/profile/presentation/screens/tos_screen.dart';
import '../../features/splash/presentation/providers/initialization_provider.dart';
import '../../features/splash/presentation/splash_screen.dart';
import 'scaffold_with_nav_bar.dart';

part 'app_router.g.dart';

@riverpod
GoRouter goRouter(Ref ref) {
  final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<NavigatorState> shellNavigatorHomeKey = GlobalKey<NavigatorState>(debugLabel: 'shellHome');
  final GlobalKey<NavigatorState> shellNavigatorCatalogKey = GlobalKey<NavigatorState>(debugLabel: 'shellCatalog');
  final GlobalKey<NavigatorState> shellNavigatorForecastKey = GlobalKey<NavigatorState>(debugLabel: 'shellForecast');
  final GlobalKey<NavigatorState> shellNavigatorProfileKey = GlobalKey<NavigatorState>(debugLabel: 'shellProfile');

  // Built once. Redirects read the current Terms and startup state when they
  // run, and only a change of either one asks for a redirect, so progress
  // stages and late results never recreate the router or lose navigation.
  final ValueNotifier<int> redirects = ValueNotifier<int>(0);
  ref
    ..onDispose(redirects.dispose)
    ..listen<bool>(tosNotifierProvider, (bool? _, bool __) => redirects.value++)
    ..listen<bool>(initializationNotifierProvider.select((StartupState startup) => startup.usable),
        (bool? _, bool __) => redirects.value++);

  final GoRouter router = GoRouter(
    initialLocation: '/splash',
    navigatorKey: rootNavigatorKey,
    debugLogDiagnostics: true,
    refreshListenable: redirects,
    redirect: (BuildContext context, GoRouterState state) {
      final bool isSplashRoute = state.uri.path == '/splash';
      final bool isTosRoute = state.uri.path == '/tos';

      // Terms are enforced first; they need no location or sky data.
      if (!ref.read(tosNotifierProvider)) {
        return isTosRoute ? null : '/tos';
      }

      // Startup stays up only while real work keeps the app from being usable.
      if (!ref.read(initializationNotifierProvider).usable) {
        return isSplashRoute ? null : '/splash';
      }

      // Usable: a resolved place, or the shell's own manual/last-known choice
      // and GPS recovery. Only the startup and Terms routes are left; any
      // other route the user chose is never redirected.
      if (isTosRoute || isSplashRoute) return '/';

      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/splash',
        builder: (BuildContext context, GoRouterState state) => Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? child) =>
              SplashScreen(state: ref.watch(initializationNotifierProvider)),
        ),
      ),
      GoRoute(
        path: '/tos',
        builder: (BuildContext context, GoRouterState state) => const ToSScreen(),
      ),
      GoRoute(
        path: '/add-location',
        builder: (BuildContext context, GoRouterState state) => const AddLocationScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (BuildContext context, GoRouterState state, StatefulNavigationShell navigationShell) {
          return ScaffoldWithNavBar(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            navigatorKey: shellNavigatorHomeKey,
            routes: <RouteBase>[
              GoRoute(
                path: '/',
                pageBuilder: (BuildContext context, GoRouterState state) => const NoTransitionPage(
                  child: HomeScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: shellNavigatorCatalogKey,
            routes: <RouteBase>[
              GoRoute(
                path: '/catalog',
                pageBuilder: (BuildContext context, GoRouterState state) => const NoTransitionPage(
                  child: CatalogScreen(),
                ),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':objectId',
                    pageBuilder: (BuildContext context, GoRouterState state) {
                      final String objectId = state.pathParameters['objectId']!;
                      return MaterialPage(
                        child: ObjectDetailScreen(objectId: objectId),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: shellNavigatorForecastKey,
            routes: <RouteBase>[
              GoRoute(
                path: '/forecast',
                pageBuilder: (BuildContext context, GoRouterState state) => const NoTransitionPage(
                  child: ForecastScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: shellNavigatorProfileKey,
            routes: <RouteBase>[
              GoRoute(
                path: '/settings',
                pageBuilder: (BuildContext context, GoRouterState state) => const NoTransitionPage(
                  child: ProfileScreen(),
                ),
                routes: <RouteBase>[
                  GoRoute(
                    path: 'locations',
                    pageBuilder: (BuildContext context, GoRouterState state) => const MaterialPage(
                      child: LocationsScreen(),
                    ),
                    routes: <RouteBase>[
                      GoRoute(
                        path: 'add',
                        pageBuilder: (BuildContext context, GoRouterState state) {
                          final UserLocation? locationToEdit = state.extra as UserLocation?;
                          return MaterialPage(
                            child: AddLocationScreen(locationToEdit: locationToEdit),
                          );
                        },
                      ),
                    ],
                  ),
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
}
