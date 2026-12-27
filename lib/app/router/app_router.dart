import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../features/catalog/data/legacy/legacy_route_id.dart';
import '../../features/catalog/data/repositories/celestrak_orbit_client.dart' show NoradCatalogNumber;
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
import '../../features/sky_map/sky_map_screen.dart';
import '../../features/splash/presentation/providers/initialization_provider.dart';
import '../../features/splash/presentation/providers/startup_intro_provider.dart';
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

  // Built once. Redirects read the current Terms, startup and sequence state
  // when they run, and only a change of one of them asks for a redirect, so
  // progress stages and late results never recreate the router or lose
  // navigation.
  final ValueNotifier<int> redirects = ValueNotifier<int>(0);
  ref
    ..onDispose(redirects.dispose)
    ..listen<bool>(tosNotifierProvider, (bool? _, bool __) => redirects.value++)
    ..listen<bool>(initializationNotifierProvider.select((StartupState startup) => startup.usable),
        (bool? _, bool __) => redirects.value++)
    ..listen<bool>(startupIntroProvider, (bool? _, bool __) => redirects.value++);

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

      // Startup stays up while real work keeps the app from being usable, and
      // until the brand sequence has finished, even when the app is usable at
      // once (owner decision, docs/runtime-contracts.md).
      if (!ref.read(initializationNotifierProvider).usable || !ref.read(startupIntroProvider)) {
        return isSplashRoute ? null : '/splash';
      }

      // Usable and the sequence finished: a resolved place, or the shell's own
      // manual/last-known choice and GPS recovery. Only the startup and Terms
      // routes are left; any other route the user chose is never redirected.
      if (isTosRoute || isSplashRoute) return '/';

      return null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/splash',
        builder: (BuildContext context, GoRouterState state) => Consumer(
          builder: (BuildContext context, WidgetRef ref, Widget? child) {
            final StartupState startup = ref.watch(initializationNotifierProvider);
            return SplashScreen(
              state: startup,
              ready: startup.usable,
              onFinished: ref.read(startupIntroProvider.notifier).finish,
            );
          },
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
      GoRoute(
        path: '/sky-map',
        builder: (BuildContext context, GoRouterState state) => SkyMapScreen(
          showIss: state.uri.queryParameters['iss'] == '1',
          passId: int.tryParse(state.uri.queryParameters['pass'] ?? ''),
          // Only an exact NORAD number is a hand-over; any other text is ignored.
          satellite: NoradCatalogNumber.tryParse(state.uri.queryParameters['satellite'] ?? '')?.value,
          // An Objects page asking the Map to point at the object by its name; anything long is ignored.
          find: switch (state.uri.queryParameters['find']?.trim()) {
            final String text when text.isNotEmpty && text.length <= 80 => text,
            _ => null,
          },
        ),
      ),
      StatefulShellRoute.indexedStack(
        // Home appears as the startup screen fades out: a 300 ms fade, none
        // under reduced motion.
        pageBuilder: (BuildContext context, GoRouterState state, StatefulNavigationShell navigationShell) {
          final bool still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
          return CustomTransitionPage<void>(
            key: state.pageKey,
            transitionDuration: still ? Duration.zero : const Duration(milliseconds: 300),
            reverseTransitionDuration: Duration.zero,
            transitionsBuilder: (BuildContext context, Animation<double> animation, Animation<double> secondary,
                    Widget child) =>
                FadeTransition(opacity: animation, child: child),
            child: ScaffoldWithNavBar(navigationShell: navigationShell),
          );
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
                pageBuilder: (BuildContext context, GoRouterState state) => NoTransitionPage(
                  // The Sky Map's text arrives as the `q` query (and its hand-over mark as `h`).
                  child: CatalogScreen(handoff: CatalogueHandoff.fromUri(state.uri)),
                ),
                routes: <RouteBase>[
                  GoRoute(
                    path: ':objectId',
                    pageBuilder: (BuildContext context, GoRouterState state) {
                      final String objectId = routeObjectKey(state.pathParameters['objectId']!);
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
