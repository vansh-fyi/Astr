import '../../../../core/data/data_envelope.dart';
import '../../../../core/providers/observer_input_provider.dart';
import '../entities/daily_forecast.dart';

abstract class IForecastRepository {
  /// One state per night in [nights], from the weather fact the caller decided
  /// for each night ([weather], in the same order) and the zone input. The
  /// Moon is calculated here for each night. Every input keeps its own
  /// availability, reason and provenance; a missing one withholds only what
  /// depends on it. The envelope is available when every night is fully
  /// rated, partial when some fact or rating is missing or pending, and
  /// unavailable when no night has any fact; its provenance and reason are
  /// the weather's. [key] tags every fact.
  Future<DataEnvelope<List<ForecastDayState>>> getForecastData({
    required ObserverInputKey? key,
    required List<DateTime> nights,
    required List<CurrentInput<ForecastWeather>> weather,
    required ForecastZone zone,
  });
}
