import '../utils/jeju_travel.dart';
import '../utils/kma_forecast.dart';
import 'weather.dart';

/// 제주의 날씨를 나눠 보는 네 지역. 한라산을 사이에 두고 날씨가 다를 때가 많다.
///
/// 위치는 기상청 제주·성산·서귀포·고산 관측 지점이다.
enum WeatherZone {
  north(33.5141, 126.5297),
  east(33.3868, 126.8802),
  south(33.2461, 126.5653),
  west(33.2938, 126.1628);

  const WeatherZone(this.lat, this.lng);

  final double lat;
  final double lng;

  GeoPoint get point => (lat: lat, lng: lng);

  /// 산을 돌아가는 거리로 가장 가까운 지역
  static WeatherZone of(GeoPoint point) => values.reduce(
        (a, b) => roadKm(point, a.point) <= roadKm(point, b.point) ? a : b,
      );
}

/// 한 시각의 예보.
class HourForecast {
  const HourForecast({
    required this.condition,
    required this.temperature,
    required this.wind,
  });

  final WeatherCondition condition;
  final String? temperature;
  final double wind;
}

/// 한 지역의 시간별 예보. [hours]의 키는 [kmaHourKey]다.
class ZoneForecast {
  const ZoneForecast({
    required this.issued,
    required this.fetchedAt,
    required this.hours,
  });

  factory ZoneForecast.fromJson(dynamic json) {
    final map = json as Map<String, dynamic>;
    return ZoneForecast(
      issued: map['issued'] as String,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(map['fetchedAt'] as int),
      hours: {
        for (final MapEntry(:key, :value)
            in (map['hours'] as Map<String, dynamic>).entries)
          if (value case [final int condition, final String? temperature, final num wind])
            key: HourForecast(
              condition: WeatherCondition.values[condition],
              temperature: temperature,
              wind: wind.toDouble(),
            ),
      },
    );
  }

  /// 발표 시각. 새 발표가 나왔는지 비교할 때 쓴다.
  final String issued;
  final DateTime fetchedAt;
  final Map<String, HourForecast> hours;

  Map<String, dynamic> toJson() => {
        'issued': issued,
        'fetchedAt': fetchedAt.millisecondsSinceEpoch,
        'hours': {
          for (final MapEntry(:key, :value) in hours.entries)
            key: [value.condition.index, value.temperature, value.wind],
        },
      };

  /// [instant]의 예보. 예보가 없는 날이면 null이다.
  ///
  /// 발표 직후에는 지금 시각의 예보가 빠져 있고 나흘째부터는 세 시간 간격이라,
  /// 그 시각이 없으면 두 시간 안에서 가까운 것을 쓴다.
  HourForecast? at(DateTime instant) {
    final kst = kstNow(instant);
    for (final offset in const [0, 1, -1, 2, -2]) {
      final hour = hours[kmaHourKey(kst.add(Duration(hours: offset)))];
      if (hour != null) return hour;
    }
    return null;
  }
}
