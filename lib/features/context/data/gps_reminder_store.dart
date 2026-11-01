import 'package:get_storage/get_storage.dart';

/// The preference key the GPS-off reminder owns. The version lives inside the
/// value, so a later format is read beside this one; the key is never deleted
/// to resume reminders.
const String kGpsReminderStorageKey = 'gps_reminder_v1';

/// The durable GPS-off reminder choice (D-06). Only an explicit **Ignore** sets
/// [ignored]; only an explicit current-location attempt clears it. Reminder
/// timing is not stored: it belongs to the open app, never to a background job.
class GpsReminderSuppression {
  const GpsReminderSuppression({required this.ignored, this.changedAt});

  /// The format this build writes.
  static const int version = 1;

  /// No stored choice: reminders are allowed.
  static const GpsReminderSuppression none =
      GpsReminderSuppression(ignored: false);

  final bool ignored;

  /// When the user made this choice, if known.
  final DateTime? changedAt;

  Map<String, Object?> toStored() => <String, Object?>{
        'version': version,
        'ignored': ignored,
        'changedAt': changedAt?.toUtc().toIso8601String(),
      };

  /// Compatibility reader. This or a later version keeps its explicit
  /// `ignored` choice. Anything malformed is unreadable (null): it is left in
  /// place, never deleted or reinterpreted as a different choice.
  static GpsReminderSuppression? fromStored(Object? value) {
    if (value is! Map<Object?, Object?>) return null;
    final Object? stored = value['version'];
    final Object? ignored = value['ignored'];
    if (stored is! int || stored < 1 || ignored is! bool) return null;
    final Object? changedAt = value['changedAt'];
    return GpsReminderSuppression(
        ignored: ignored,
        changedAt: changedAt is String ? DateTime.tryParse(changedAt) : null);
  }
}

/// Injectable persistence for [GpsReminderSuppression].
abstract interface class GpsReminderStore {
  /// The stored choice, or null when nothing valid is stored. Throws when
  /// storage cannot be read.
  Future<GpsReminderSuppression?> read();

  /// Completes only once the value is stored; throws otherwise, so a failed
  /// write is never reported as a durable choice.
  Future<void> write(GpsReminderSuppression value);
}

/// [GpsReminderStore] on the app's GetStorage box. Both operations wait for the
/// box to load first, so an early read cannot miss a stored Ignore.
class StoredGpsReminder implements GpsReminderStore {
  StoredGpsReminder(this.storage);
  final GetStorage storage;

  @override
  Future<GpsReminderSuppression?> read() async {
    await storage.initStorage;
    return GpsReminderSuppression.fromStored(
        storage.read<Object?>(kGpsReminderStorageKey));
  }

  @override
  Future<void> write(GpsReminderSuppression value) async {
    await storage.initStorage;
    await storage.write(kGpsReminderStorageKey, value.toStored());
  }
}
