import 'package:get_storage/get_storage.dart';

import '../domain/entities/geo_location.dart';

class LastLocation {
  const LastLocation(this.location, this.recordedAt);
  final GeoLocation location;
  final DateTime? recordedAt;
}

abstract interface class LastLocationStore {
  LastLocation? read();
  Future<void> write(LastLocation value);
}

class StoredLastLocation implements LastLocationStore {
  StoredLastLocation(this.storage);
  final GetStorage storage;

  @override
  LastLocation? read() {
    final Map<String, dynamic>? value =
        storage.read<Map<String, dynamic>>('observer_last_location_v1');
    final num? lat =
        value?['latitude'] as num? ?? storage.read<num>('last_latitude');
    final num? lon =
        value?['longitude'] as num? ?? storage.read<num>('last_longitude');
    if (lat == null ||
        lon == null ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) return null;
    return LastLocation(
      GeoLocation(
          latitude: lat.toDouble(),
          longitude: lon.toDouble(),
          name: value?['name'] as String? ??
              storage.read<String>('last_location_name')),
      DateTime.tryParse(value?['recordedAt'] as String? ?? ''),
    );
  }

  @override
  Future<void> write(LastLocation value) =>
      storage.write('observer_last_location_v1', <String, dynamic>{
        'latitude': value.location.latitude,
        'longitude': value.location.longitude,
        'name': value.location.placeName ?? value.location.name,
        'recordedAt': value.recordedAt?.toUtc().toIso8601String(),
      });
}
