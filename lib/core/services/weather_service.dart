import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;

import '../constants/api_keys.dart';
import '../models/forecast.dart';
import '../models/weather.dart' as model;
import '../utils/kma_forecast.dart';
import '../utils/weather_themes.dart';
import '../utils/weather_utils.dart';
import 'api_http.dart';
import 'cache_service.dart';

class WeatherService {
  static final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
    headers: {'Content-Type': 'application/json'},
    responseType: ResponseType.json,
  ));

  /// [zone]의 시간별 예보. 새 발표가 나온 뒤에만 다시 받고, 받지 못하면 지난 발표를 쓴다.
  static Future<ZoneForecast?> fetchForecast(WeatherZone zone) async {
    final cacheKey = 'forecast:${zone.name}';
    final base = kmaBaseDateTime(kstNow());
    final issued = '${base['date']}${base['time']}';
    final saved = await CacheService.getStale<ZoneForecast>(
        cacheKey, ZoneForecast.fromJson);
    if (saved != null && saved.issued == issued) return saved;

    final grid = kmaGrid(zone.lat, zone.lng);
    try {
      // Use the decoded service key and let Uri encode it exactly once.
      final uri = Uri.https('apis.data.go.kr',
          '/1360000/VilageFcstInfoService_2.0/getVilageFcst', {
        'serviceKey': ApiKeys.weatherServiceKey,
        'pageNo': '1',
        // 한 시각에 열두 항목이라 사흘 남짓이 담긴다
        'numOfRows': '1000',
        'dataType': 'JSON',
        'base_date': base['date'],
        'base_time': base['time'],
        'nx': '${grid.nx}',
        'ny': '${grid.ny}',
      });

      final res = await ApiHttp.getUri(_dio, uri);
      final body = res.data?['response']?['body'];
      final itemsWrapper = body?['items'];
      if (itemsWrapper is! Map) throw Exception('No items in response');
      final hours = hourlyForecast((itemsWrapper['item'] as List?) ?? []);
      if (hours.isEmpty) throw Exception('No forecast in response');

      final forecast = ZoneForecast(
          issued: issued, fetchedAt: DateTime.now(), hours: hours);
      await CacheService.set(cacheKey, forecast.toJson());
      return forecast;
    } catch (e) {
      debugPrint('Weather API Error: $e');
      return saved;
    }
  }

  /// [forecast]에서 지금 날씨를 꺼낸다. 지금 시각의 예보가 없으면 실제 날씨처럼 보이지 않게 표시한다.
  static model.WeatherData currentWeather(ZoneForecast? forecast) {
    final now = DateTime.now();
    final hour = forecast?.at(now);
    final condition = hour?.condition ?? model.WeatherCondition.clear;
    final theme = getWeatherTheme(condition, detectTimeOfDay());
    return model.WeatherData(
      condition: condition,
      temperature: hour?.temperature,
      wind: hour?.wind ?? 0,
      updatedAt: forecast?.fetchedAt ?? now,
      fromCache: false,
      isFallback: hour == null,
      bgColor: theme.bgColor,
      accentColor: theme.accentColor,
    );
  }
}
