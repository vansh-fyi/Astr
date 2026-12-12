import 'package:dio/dio.dart';

/// RED skeleton: behaviour not yet implemented.
class NoaaSpaceWeatherService {
  NoaaSpaceWeatherService(this._dio, {DateTime Function()? now});
  final Dio _dio;
  static const int maxBytes = 0;
  static const int minDays = 0;
  static const int maxDays = 0;
  static const double fluxMin = 0;
  static const double fluxMax = 0;
  static const int maxNewestAgeDays = 0;
  Future<Map<String, dynamic>> getSolarFlux30Day() async =>
      <String, dynamic>{'time': <String>[], 'flux': <double>[], 'dio': _dio.hashCode};
}
