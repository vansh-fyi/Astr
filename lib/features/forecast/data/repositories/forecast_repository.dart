import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../../../../features/astronomy/domain/repositories/i_astro_engine.dart';
import '../../../../features/context/domain/entities/geo_location.dart';
import '../../../dashboard/domain/repositories/i_weather_repository.dart';
import '../../../dashboard/domain/entities/daily_weather_data.dart';
import '../../../astronomy/domain/entities/moon_phase_info.dart';
import '../../domain/entities/daily_forecast.dart';
import '../../domain/logic/forecast_logic.dart';
import '../../domain/repositories/i_forecast_repository.dart';

class ForecastRepository implements IForecastRepository {

  ForecastRepository(this._weatherService, this._astroEngine, this._forecastLogic);
  final IWeatherRepository _weatherService;
  final IAstroEngine _astroEngine;
  final ForecastLogic _forecastLogic;

  @override
  Future<Either<Failure, List<DailyForecast>>> get7DayForecast(GeoLocation location, int bortleClass) async {
    try {
      final Either<Failure, List<DailyWeatherData>> weatherResult = await _weatherService.getDailyForecast(location);
      final List<DailyWeatherData> days = weatherResult.fold((Failure f) => throw f, (List<DailyWeatherData> d) => d);
      final List<DailyForecast> forecasts = <DailyForecast>[];
      for (final DailyWeatherData day in days) {
          if (day.isStale) continue;
          final double cloudCover = day.weather.cloudCover;
          final int weatherCode = day.weatherCode;
          // 3. Get Moon Illumination for that night
          final DateTime date = day.date;
          // Set time to 22:00 for moon calculation
          final DateTime nightTime = day.date;

          final Either<Failure, MoonPhaseInfo> moonResult = await _astroEngine.getMoonPhaseInfo(time: nightTime);

          // Missing ephemerides cannot be interpreted as a moonless night.
          final double moonIllumination = moonResult.fold(
            (Failure failure) => throw failure,
            (MoonPhaseInfo r) => r.illumination
          );

          // 4. Calculate Star Rating
          final int starRating = _forecastLogic.calculateStarRating(
            cloudCoverAvg: cloudCover,
            moonIllumination: moonIllumination,
            bortleScale: bortleClass,
          );

          forecasts.add(DailyForecast(
            date: date,
            cloudCoverAvg: cloudCover,
            moonIllumination: moonIllumination,
            weatherCode: weatherCode,
            starRating: starRating,
          ));
      }

      return Right(forecasts);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
