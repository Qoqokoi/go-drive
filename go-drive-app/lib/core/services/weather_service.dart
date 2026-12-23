import 'package:dio/dio.dart';

class WeatherInfo {
  final double temperature;
  final int weatherCode;
  final double windSpeed;

  WeatherInfo({
    required this.temperature,
    required this.weatherCode,
    required this.windSpeed,
  });

  String get description {
    if (weatherCode == 0) return 'Cerah';
    if (weatherCode <= 3) return 'Berawan';
    if (weatherCode <= 48) return 'Berkabut';
    if (weatherCode <= 67) return 'Hujan';
    if (weatherCode <= 82) return 'Hujan Deras';
    return 'Badai Petir';
  }
}

class WeatherService {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  Future<WeatherInfo?> getPickupWeather({
    double lat = -7.8685,
    double lon = 111.4620,
  }) async {
    try {
      final res = await _dio.get(
        'https://api.open-meteo.com/v1/forecast',
        queryParameters: {
          'latitude': lat,
          'longitude': lon,
          'current_weather': true,
        },
      );
      final current = res.data['current_weather'];
      return WeatherInfo(
        temperature: (current['temperature'] as num).toDouble(),
        weatherCode: (current['weathercode'] as num).toInt(),
        windSpeed: (current['windspeed'] as num).toDouble(),
      );
    } catch (_) {
      return null;
    }
  }
}
