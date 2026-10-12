import 'package:astr/features/astronomy/domain/entities/celestial_body.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failure.dart';
import '../../../astronomy/domain/services/i_observing_ephemeris.dart';
import '../../../context/domain/entities/geo_location.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/graph_point.dart';
import '../../domain/entities/time_range.dart';
import '../../domain/entities/visibility_graph_data.dart';
import '../../domain/services/i_visibility_service.dart';

/// Implementation of visibility service for calculating visibility graph data
class VisibilityServiceImpl implements IVisibilityService {

  const VisibilityServiceImpl(this._astronomyService);
  final IObservingEphemeris _astronomyService;

  @override
  Future<Either<Failure, VisibilityGraphData>> calculateVisibility({
    required CelestialObject object,
    required GeoLocation location,
    required DateTime startTime,
    DateTime? endTime,
  }) async {
    try {
      final Duration duration = endTime != null 
          ? endTime.difference(startTime) 
          : const Duration(hours: 12);

      // 1. Calculate Object Trajectory
      List<GraphPoint> objectCurve;
      
      // Check for Ephemeris ID first (Planets, Sun, Moon)
      if (object.ephemerisId != null) {
        final CelestialBody? body = _mapToCelestialBody(object);
        if (body != null) {
        objectCurve = await _astronomyService.calculateAltitudeTrajectory(
            body: body,
            startTime: startTime,
            lat: location.latitude,
            long: location.longitude,
            duration: duration,
          );
        } else {
           return Left(CalculationFailure('Failed to map object with ephemerisId to CelestialBody: ${object.name}'));
        }
      } 
      // Check for RA/Dec (Stars, DSOs)
      else if (object.ra != null && object.dec != null) {
        objectCurve = await _astronomyService.calculateFixedObjectTrajectory(
          ra: object.ra!,
          dec: object.dec!,
          startTime: startTime,
          lat: location.latitude,
          long: location.longitude,
          duration: duration,
        );
      } else {
        return Left(CalculationFailure('Unsupported celestial object: ${object.name} (No Ephemeris ID or RA/Dec)'));
      }

      // 2. Calculate Moon Trajectory
      final List<GraphPoint> moonCurve = await _astronomyService.calculateMoonTrajectory(
        startTime: startTime,
        lat: location.latitude,
        long: location.longitude,
        duration: duration,
      );

      // A short moon curve must not read as "no moonlight".
      if (moonCurve.length != objectCurve.length) {
        return const Left(CalculationFailure('Moon trajectory is incomplete for this window.'));
      }

      // 3. Calculate Optimal Windows
      // Logic: Object Altitude > 30 AND Moon Interference < 30 (arbitrary threshold, maybe 10?)
      // Let's use 30 for now as per previous mock logic.
      const double minObjectAltitude = 30;
      const double maxMoonInterference = 30;
      final List<TimeRange> optimalRanges = <TimeRange>[];
      DateTime? windowStart;

      for (int i = 0; i < objectCurve.length; i++) {
        final GraphPoint objectPoint = objectCurve[i];
        // Ensure we have a matching moon point (should be same length)
        final GraphPoint moonPoint = moonCurve[i];
        
        final double objectAlt = objectPoint.value;
        final double moonInterference = moonPoint.value;

        final bool isOptimal = objectAlt > minObjectAltitude && moonInterference < maxMoonInterference;

        if (isOptimal && windowStart == null) {
          windowStart = objectPoint.time;
        } else if (!isOptimal && windowStart != null) {
          optimalRanges.add(TimeRange(start: windowStart, end: objectPoint.time));
          windowStart = null;
        }
      }

      // Close open window
      if (windowStart != null) {
        optimalRanges.add(TimeRange(start: windowStart, end: objectCurve.last.time));
      }

      // 4. Calculate Sun/Moon Rise/Set Times
      final Map<String, DateTime?> sunTimes = await _astronomyService.calculateRiseSetTransit(
        body: CelestialBody.sun,
        date: startTime,
        lat: location.latitude,
        long: location.longitude,
      );
      
      final Map<String, DateTime?> moonTimes = await _astronomyService.calculateRiseSetTransit(
        body: CelestialBody.moon,
        date: startTime,
        lat: location.latitude,
        long: location.longitude,
      );

      return Right(VisibilityGraphData(
        objectCurve: objectCurve,
        moonCurve: moonCurve,
        optimalWindows: optimalRanges,
        sunRise: sunTimes['rise'],
        sunSet: sunTimes['set'],
        moonRise: moonTimes['rise'],
        moonSet: moonTimes['set'],
      ));
    } catch (e) {
      return Left(CalculationFailure('Error calculating visibility: $e'));
    }
  }

  CelestialBody? _mapToCelestialBody(CelestialObject object) {
    final String name = object.name.toLowerCase();
    switch (name) {
      case 'sun': return CelestialBody.sun;
      case 'moon': return CelestialBody.moon;
      case 'mercury': return CelestialBody.mercury;
      case 'venus': return CelestialBody.venus;
      case 'mars': return CelestialBody.mars;
      case 'jupiter': return CelestialBody.jupiter;
      case 'saturn': return CelestialBody.saturn;
      case 'uranus': return CelestialBody.uranus;
      case 'neptune': return CelestialBody.neptune;
      case 'pluto': return CelestialBody.pluto;
      default:
        return null;
    }
  }
}
