/// The ISS observing site: the selected place with a WGS84 height, or why there
/// is none. Rules and evidence: docs/iss-elevation-qualification.md.
///
/// The height is `h = H + N`: the ground elevation of the weather forecast the
/// app already requests for these coordinates, on EGM2008, plus the geoid
/// undulation from a bundled grid. Only the ISS uses it. Home, extinction and
/// the other astronomy keep their own height rules.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/astronomy/domain/entities/astronomy_observer_site.dart';
import '../../features/context/domain/entities/astr_context.dart';
import '../../features/context/domain/entities/geo_location.dart';
import '../../features/context/presentation/providers/astr_context_provider.dart';
import '../../features/dashboard/data/repositories/cached_weather_repository.dart';
import '../../features/dashboard/data/repositories/weather_repository_impl.dart';
import '../../features/dashboard/domain/entities/weather_forecast.dart';
import '../../features/dashboard/domain/repositories/i_weather_repository.dart';
import '../../features/dashboard/presentation/providers/weather_provider.dart';
import '../data/data_envelope.dart';
import 'observer_input_provider.dart';

/// Why the ISS has no observing site here. Sea level is never assumed.
enum IssSiteRefusal {
  /// No ground elevation is held for these coordinates.
  elevationUnavailable,

  /// The held value is not from the qualified provider and schema, or not
  /// for this place.
  elevationUnqualified,

  /// The elevation, or the height from it, is outside the ground range.
  elevationOutOfRange,

  /// The bundled geoid grid cannot be read.
  conversionUnavailable,
}

/// A refused site carries no [AstronomyObserverSite], so nothing can be
/// computed from it by accident.
sealed class IssObserverSite extends Equatable {
  const IssObserverSite();
}

final class IssSiteQualified extends IssObserverSite {
  const IssSiteQualified({
    required this.site,
    required this.orthometricMetres,
    required this.undulationMetres,
    required this.elevationFetchedAt,
  });

  /// The selected coordinates with their verified WGS84 height.
  final AstronomyObserverSite site;

  /// Ground elevation above the EGM2008 geoid.
  final double orthometricMetres;

  /// EGM2008 geoid height above the WGS84 ellipsoid.
  final double undulationMetres;

  /// When the elevation was fetched; null when the record does not say.
  final DateTime? elevationFetchedAt;

  @override
  List<Object?> get props => <Object?>[site, orthometricMetres, undulationMetres, elevationFetchedAt];
}

/// The same height selection for approximate satellite positions on both screens.
AstronomyObserverSite satellitePositionSite(AstronomyObserverSite base, IssObserverSite? height) {
  if (height is IssSiteQualified &&
      height.site.latitudeDegrees == base.latitudeDegrees &&
      height.site.longitudeDegrees == base.longitudeDegrees &&
      height.site.timeZoneId == base.timeZoneId) {
    return height.site;
  }
  return base;
}

final class IssSiteUnavailable extends IssObserverSite {
  const IssSiteUnavailable(this.refusal, {this.reason});

  final IssSiteRefusal refusal;

  /// Why the weather request behind a missing elevation failed, when known.
  final FailureReason? reason;

  @override
  List<Object?> get props => <Object?>[refusal, reason];
}

/// EGM2008 geoid height above WGS84 on a 0.5 degree grid: little-endian 16-bit
/// centimetres, rows from latitude 90 south, columns from longitude -180 east
/// with 180 repeated. Built by scripts/ephemeris/qualify_iss_elevation.py; it
/// differs from the 2.5 minute source by at most 6.7 m.
final class Egm2008Grid {
  Egm2008Grid._(this._centimetres);

  /// Refuses any other bytes: a damaged grid must not move an observer.
  factory Egm2008Grid.fromBytes(ByteData data) {
    final Uint8List bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.length != _rows * _columns * 2 || sha256.convert(bytes).toString() != _sha256) {
      throw const FormatException('Not the qualified geoid grid');
    }
    return Egm2008Grid._(ByteData.sublistView(bytes));
  }

  static const String asset = 'assets/data/egm2008_undulation_30min.bin';
  static const String _sha256 = 'f3400b7a21f86b109dcb57b497644f5a4f8a5bd5026204ba5e1aa44962fe2faa';
  static const int _rows = 361;
  static const int _columns = 721;

  final ByteData _centimetres;

  double _metres(int row, int column) => _centimetres.getInt16((row * _columns + column) * 2, Endian.little) / 100;

  /// Bilinear value in metres, positive where the geoid is above the ellipsoid.
  double undulationMetres(double latitude, double longitude) {
    if (!(latitude.abs() <= 90) || !(longitude.abs() <= 180)) {
      throw ArgumentError('Invalid coordinates');
    }
    final double row = (90 - latitude) * 2;
    final double column = (longitude + 180) * 2;
    final int i = math.min(row.floor(), _rows - 2);
    final int j = math.min(column.floor(), _columns - 2);
    final double y = row - i;
    final double x = column - j;
    final double top = _metres(i, j) * (1 - x) + _metres(i, j + 1) * x;
    final double bottom = _metres(i + 1, j) * (1 - x) + _metres(i + 1, j + 1) * x;
    return top * (1 - y) + bottom * y;
  }
}

final FutureProvider<Egm2008Grid> egm2008GridProvider =
    FutureProvider<Egm2008Grid>((Ref ref) async => Egm2008Grid.fromBytes(await rootBundle.load(Egm2008Grid.asset)));

/// The only elevation source and record version the qualification covers. A new
/// weather schema is refused until the evidence is read against it.
const String _qualifiedProvider = WeatherRepositoryImpl.providerId;
const int issQualifiedWeatherSchema = 1;

/// The weather grid cell is at most a few kilometres from the request; a cell
/// further than this belongs to another place.
const double _maximumCellOffsetDegrees = 0.5;

/// The elevation range the weather parser accepts, and the height range the
/// topocentric calculation is qualified for.
const double _minimumElevationMetres = -500;
const double _maximumElevationMetres = 9000;
const double _minimumHeightMetres = -600;
const double _maximumHeightMetres = 10000;

/// The site for exactly these coordinates from [forecast], which must be the
/// one retained or fetched for them.
IssObserverSite qualifyIssObserverSite({
  required double latitude,
  required double longitude,
  required String timeZoneId,
  required DataEnvelope<WeatherForecast> forecast,
  required Egm2008Grid geoid,
}) {
  final WeatherGrid? cell = forecast.payload?.grid;
  final double? elevation = cell?.elevationM;
  if (cell == null || elevation == null) {
    return IssSiteUnavailable(IssSiteRefusal.elevationUnavailable, reason: forecast.reason);
  }
  final Provenance? provenance = forecast.provenance;
  if (provenance == null ||
      provenance.provider != _qualifiedProvider ||
      provenance.schemaVersion != issQualifiedWeatherSchema ||
      !_near(latitude, longitude, cell)) {
    return const IssSiteUnavailable(IssSiteRefusal.elevationUnqualified);
  }
  // Written so that a value that is not finite is refused too.
  if (!(elevation >= _minimumElevationMetres && elevation <= _maximumElevationMetres)) {
    return const IssSiteUnavailable(IssSiteRefusal.elevationOutOfRange);
  }
  final double undulation = geoid.undulationMetres(latitude, longitude);
  final double height = elevation + undulation;
  if (!(height >= _minimumHeightMetres && height <= _maximumHeightMetres)) {
    return const IssSiteUnavailable(IssSiteRefusal.elevationOutOfRange);
  }
  return IssSiteQualified(
    site: AstronomyObserverSite(
      latitudeDegrees: latitude,
      longitudeDegrees: longitude,
      timeZoneId: timeZoneId,
      verifiedHeight: VerifiedEllipsoidalHeight(
        metres: height,
        source: 'Copernicus DEM elevation from Open-Meteo, EGM2008 to WGS84 (iss-height-v1)',
      ),
    ),
    orthometricMetres: elevation,
    undulationMetres: undulation,
    elevationFetchedAt: provenance.fetchedAt,
  );
}

bool _near(double latitude, double longitude, WeatherGrid cell) {
  final double north = (cell.latitude - latitude).abs();
  final double turn = (cell.longitude - longitude).abs() % 360;
  final double east = math.min(turn, 360 - turn) * math.cos(latitude * math.pi / 180);
  return north <= _maximumCellOffsetDegrees && east <= _maximumCellOffsetDegrees;
}

/// The app's one weather response for exactly these coordinates. No request is
/// made for elevation alone. The place is asked for by name rather than through
/// the selected forecast, so a late answer cannot belong to another selection.
///
/// Terrain does not go stale with the weather. The cache keeps a place's grid
/// cell, with its elevation, after every hour in it has expired, for as long as
/// it keeps the place: the selected one and two visited in the last six days.
/// That retained elevation is used first, so it also answers offline.
final Provider<Future<DataEnvelope<WeatherForecast>> Function(GeoLocation)> issElevationForecastProvider =
    Provider<Future<DataEnvelope<WeatherForecast>> Function(GeoLocation)>((Ref ref) {
  final IWeatherRepository repository = ref.watch(weatherRepositoryProvider);
  return (GeoLocation location) async {
    // Only the cache keys what it holds by the requested coordinates.
    if (repository is! CachedWeatherRepository) {
      return const DataEnvelope<WeatherForecast>.failed(FailureReason.unsupportedRequest);
    }
    final DataEnvelope<WeatherForecast>? held = repository.cachedForecast(location);
    if (held?.payload?.grid.elevationM != null) return held!;
    return repository.getForecast(location);
  };
});

/// The place only: neither the clock nor a display name changes the site.
final Provider<ObserverInputKey?> issObserverSiteInputKeyProvider = Provider<ObserverInputKey?>((Ref ref) {
  final AstrContext? observer = ref.watch(astrContextProvider).asData?.value;
  if (observer == null) return null;
  return ObserverInputKey.fromContext(observer, model: 'iss-site-v1', identity: observer.timezone);
});

final FutureProvider<CurrentInput<IssObserverSite>> issObserverSiteResultProvider =
    FutureProvider<CurrentInput<IssObserverSite>>((Ref ref) async {
  ref.watch(weatherRevisionProvider);
  final ObserverInputKey? key = ref.watch(issObserverSiteInputKeyProvider);
  if (key == null) return const CurrentInput<IssObserverSite>.pending(null);
  final Future<DataEnvelope<WeatherForecast>> Function(GeoLocation) forecastFor =
      ref.watch(issElevationForecastProvider);
  final Future<Egm2008Grid> grid = ref.watch(egm2008GridProvider.future);
  CurrentInput<IssObserverSite> ready(IssObserverSite site) => CurrentInput<IssObserverSite>.ready(key, site);

  final Egm2008Grid geoid;
  try {
    geoid = await grid;
  } on Object {
    return ready(const IssSiteUnavailable(IssSiteRefusal.conversionUnavailable));
  }
  try {
    final DataEnvelope<WeatherForecast> forecast =
        await forecastFor(GeoLocation(latitude: key.latitude, longitude: key.longitude));
    return ready(qualifyIssObserverSite(
      latitude: key.latitude,
      longitude: key.longitude,
      timeZoneId: key.identity!,
      forecast: forecast,
      geoid: geoid,
    ));
  } on Object {
    return ready(const IssSiteUnavailable(IssSiteRefusal.elevationUnavailable));
  }
});

/// The selected place's ISS site. Another place is pending at once.
final Provider<CurrentInput<IssObserverSite>> issObserverSiteProvider = Provider<CurrentInput<IssObserverSite>>(
    (Ref ref) =>
        settledForKey(ref.watch(issObserverSiteResultProvider), ref.watch(issObserverSiteInputKeyProvider)));
