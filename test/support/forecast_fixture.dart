import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/weather.dart';
import 'package:jejuflow/core/utils/kma_forecast.dart';

/// [day]의 [from]시부터 [until]시 전까지만 비가 오는 하루 예보.
ZoneForecast rainyHours(DateTime day, {required int from, required int until}) =>
    ZoneForecast(
      issued: '202612240500',
      fetchedAt: day,
      hours: {
        for (var hour = 0; hour < 24; hour++)
          kmaHourKey(kstNow(day.add(Duration(hours: hour)))): HourForecast(
            condition: hour >= from && hour < until
                ? WeatherCondition.rain
                : WeatherCondition.clear,
            temperature: '9°C',
            wind: 3,
          ),
      },
    );
