import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart' show Color;
import '../constants/api_keys.dart';
import '../models/weather.dart' as model;
import '../models/spot.dart';
import 'cache_service.dart';
import '../utils/weather_utils.dart';
import '../utils/kma_forecast.dart';
import '../utils/weather_themes.dart';
import 'api_http.dart';

class WeatherService {
  static final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
    headers: {'Content-Type': 'application/json'},
    responseType: ResponseType.json,
  ));

  static Future<model.WeatherData> fetchWeather(SpotRegion region) async {
    final cacheKey = 'weather:${region.name}';
    final cached = await CacheService.get<model.WeatherData>(
        cacheKey, CacheService.tenMin, _fromJson);
    if (cached != null) return cached;

    final grid = (region == SpotRegion.jejuCity)
        ? {'nx': 53, 'ny': 38}
        : {'nx': 52, 'ny': 33};
    final kst = kstNow();
    final kmaTime = kmaBaseDateTime(kst);

    try {
      // Use the decoded service key and let Uri encode it exactly once.
      final uri = Uri.https('apis.data.go.kr',
          '/1360000/VilageFcstInfoService_2.0/getVilageFcst', {
        'serviceKey': ApiKeys.weatherServiceKey,
        'pageNo': '1',
        'numOfRows': '100',
        'dataType': 'JSON',
        'base_date': kmaTime['date'],
        'base_time': kmaTime['time'],
        'nx': grid['nx'].toString(),
        'ny': grid['ny'].toString(),
      });

      final res = await ApiHttp.getUri(_dio, uri);
      final body = res.data?['response']?['body'];
      final itemsWrapper = body?['items'];

      if (itemsWrapper is! Map) throw Exception('No items in response');

      final items = (itemsWrapper['item'] as List?) ?? [];
      final result = _parseItems(items, kst, detectTimeOfDay());

      await CacheService.set(cacheKey, _toJson(result));
      return result;
    } catch (e) {
      debugPrint('Weather API Error: $e');
      return (await CacheService.getStale<model.WeatherData>(
              cacheKey, _fromJson)) ??
          _fallbackWeather(detectTimeOfDay());
    }
  }

  static model.WeatherData _parseItems(
      List items, DateTime kst, model.TimeOfDay timeOfDay) {
    final forecast = forecastAt(items, kst);
    final wsd = double.tryParse(forecast['WSD'] ?? '') ?? 0;
    final condition =
        classifyWeather(forecast['PTY'] ?? '0', wsd, forecast['SKY'] ?? '1');
    final theme = getWeatherTheme(condition, timeOfDay);
    return model.WeatherData(
      condition: condition,
      temperature: '${forecast['TMP'] ?? '--'}°C',
      wind: wsd,
      updatedAt: DateTime.now(),
      fromCache: false,
      bgColor: theme.bgColor,
      accentColor: theme.accentColor,
    );
  }

  static model.WeatherData _fallbackWeather(model.TimeOfDay timeOfDay) {
    final theme = getWeatherTheme(model.WeatherCondition.clear, timeOfDay);
    return model.WeatherData(
      condition: model.WeatherCondition.clear,
      temperature: '22°C',
      wind: 3.2,
      updatedAt: DateTime.now(),
      fromCache: false,
      isFallback: true,
      bgColor: theme.bgColor,
      accentColor: theme.accentColor,
    );
  }

  static Map<String, dynamic> _toJson(model.WeatherData w) => {
        'conditionIndex': w.condition.index,
        'temperature': w.temperature,
        'wind': w.wind,
        'updatedAt': w.updatedAt.millisecondsSinceEpoch,
        'bgColorValue': w.bgColor.toARGB32(),
        'accentValue': w.accentColor.toARGB32(),
      };

  static model.WeatherData _fromJson(dynamic j) {
    final m = j as Map<String, dynamic>;
    return model.WeatherData(
      condition: model.WeatherCondition.values[m['conditionIndex']],
      temperature: m['temperature'],
      wind: (m['wind'] as num).toDouble(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(m['updatedAt']),
      fromCache: true,
      bgColor: Color(m['bgColorValue']),
      accentColor: Color(m['accentValue']),
    );
  }
}
