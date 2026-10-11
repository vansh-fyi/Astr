import 'dart:io' show Platform;

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';


/// Unique task name for weather sync.
const String kWeatherSyncTaskName = 'com.astr.weatherSync';

/// Unique task key for WorkManager.
const String kWeatherSyncTaskKey = 'weatherSyncTask';

/// WorkManager callback dispatcher.
///
/// This MUST be a top-level function (not a method).
///
/// Deliberately a no-op. A background isolate has its own Hive instance, and
/// Hive does not coordinate writes to an ordinary box across isolates, so a
/// refresh here could corrupt or silently overwrite the foreground weather
/// cache. Foreground refresh (open/resume and every 30 minutes) owns the
/// cache until a single-writer design exists. Tasks registered by earlier
/// versions land here and finish without touching storage.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((String task, Map<String, dynamic>? inputData) async {
    debugPrint('WorkManager: Ignoring task $task (background sync deferred)');
    return true;
  });
}

/// Retires background sync registered by earlier versions.
///
/// Call this from main.dart during app initialization. Safe to call
/// repeatedly; nothing is scheduled.
Future<void> initializeBackgroundSync() async {
  // BGTaskScheduler throws a native NSException on the iOS Simulator
  // that cannot be caught by Dart try-catch, causing a crash (SIGABRT).
  // Skip WorkManager entirely on the simulator.
  if (Platform.isIOS) {
    final IosDeviceInfo deviceInfo = await DeviceInfoPlugin().iosInfo;
    if (!deviceInfo.isPhysicalDevice) {
      debugPrint('Background sync: Skipping on iOS Simulator');
      return;
    }
  }

  try {
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: kDebugMode,
    );
    await Workmanager().cancelByUniqueName(kWeatherSyncTaskName);
    debugPrint('Background sync: deferred, existing task cancelled');
  } catch (e) {
    // Silent fail - background sync is best-effort
    debugPrint('Background sync: Failed to retire WorkManager task: $e');
  }
}

/// Cancels all scheduled background sync tasks.
///
/// Useful for testing or when user opts out.
Future<void> cancelBackgroundSync() async {
  try {
    await Workmanager().cancelByUniqueName(kWeatherSyncTaskName);
    debugPrint('Background sync: Cancelled');
  } catch (e) {
    debugPrint('Background sync: Failed to cancel: $e');
  }
}
