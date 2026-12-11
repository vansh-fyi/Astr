// ignore_for_file: always_put_control_body_on_new_line

import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stack_trace/stack_trace.dart' as stack_trace;
import 'package:timezone/data/latest.dart' as tz;

import 'app/bootstrap.dart';
import 'constants/strings.dart';
import 'core/platform/background_sync_handler.dart';
import 'hive/hive.dart';
// Platform-specific imports - only import on non-web platforms
import 'main_mobile.dart' if (dart.library.html) 'main_web.dart';
import 'my_app.dart';

/// Try using const constructors as much as possible!

void main() async {
  /// Initialize packages
  WidgetsFlutterBinding.ensureInitialized();
  // Inter is bundled under the SIL OFL 1.1, which requires its notice to ship with it.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(<String>['Inter'], await rootBundle.loadString('assets/fonts/Inter-OFL.txt'));
    yield LicenseEntryWithLineBreaks(<String>['Sky map assets'],
        await rootBundle.loadString('assets/sky_map/README.md'));
    yield LicenseEntryWithLineBreaks(<String>['Constellation artwork · Johan Meuris (Stellarium), adapted by Astr'],
        await rootBundle.loadString('assets/sky_map/Free-Art-License-1.3.txt'));
  });

  if (kReleaseMode) {
    /// Disable debugPrint in release mode
    /// This will prevent any debugPrint statements from being executed
    /// and will not print anything to the console.
    /// You can also use a custom implementation if needed
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  // The work the app shell cannot be built without is required: a failure
  // there shows the shared startup Retry instead of an endless launch screen.
  // Everything else is optional and never keeps startup busy. See
  // docs/runtime-contracts.md, Startup and readiness.
  final AppBootstrap bootstrap = AppBootstrap(
    required: <BootstrapTask>[
      const BootstrapTask('time zones', tz.initializeTimeZones),
      const BootstrapTask('localization', EasyLocalization.ensureInitialized),
      const BootstrapTask('storage', initHive),
    ],
    optional: <BootstrapTask>[
      // Story 3.4: retires WorkManager/BGTaskScheduler work from earlier versions.
      const BootstrapTask('background sync retirement', initializeBackgroundSync),
      const BootstrapTask('orientation', setPreferredOrientations),
      // Platform-specific initialization (Android high refresh rate, etc.)
      const BootstrapTask('platform display', initializePlatformSpecific),
    ],
  );

  // The first attempt runs behind the static native launch screen, as the
  // same work did before. Only a failure, or a retry, draws the Flutter
  // startup here; a successful start goes straight to the app.
  await bootstrap.start();

  // Astronomy Service initialization now handled by SplashScreen
  final ProviderContainer container = ProviderContainer();

  // Configure Microsoft Clarity
  final ClarityConfig clarityConfig = ClarityConfig(
    projectId: 'zrenesc32b',
    logLevel: LogLevel.None, // Use LogLevel.Verbose for debugging
  );

  runApp(
    BootstrapHost(
      bootstrap: bootstrap,
      // Clarity wraps the same app as before; the recovery surface above is
      // drawn before it exists.
      app: (BuildContext context) => ClarityWidget(
        clarityConfig: clarityConfig,
        app: UncontrolledProviderScope(
          container: container,
          child: EasyLocalization(
            supportedLocales: const <Locale>[
              /// Add your supported locales here
              Locale('en'),
              Locale('tr'),
            ],
            path: Strings.localizationsPath,
            fallbackLocale: const Locale('en'),
            child: const MyApp(),
          ),
        ),
      ),
    ),
  );

  /// Add this line to get the error stack trace in release mode
  FlutterError.demangleStackTrace = (StackTrace stack) {
    if (stack is stack_trace.Trace) return stack.vmTrace;
    if (stack is stack_trace.Chain) return stack.toTrace().vmTrace;
    return stack;
  };
}
