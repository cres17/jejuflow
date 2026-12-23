import 'dart:math' as math;

import '../models/forecast.dart';
import 'weather_utils.dart';

/// 기상청 단기예보의 발표 시각과 예보 시각은 모두 한국 시간이다.
/// 해외에서 여행을 준비하는 기기에서도 같은 값을 쓰도록 기기 시간대 대신 UTC+9로 계산한다.
DateTime kstNow([DateTime? now]) =>
    (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));

/// [kst]에 조회할 수 있는 가장 최근 발표 시각. 발표 자료는 정시에서 약 10분 뒤에 올라온다.
Map<String, String> kmaBaseDateTime(DateTime kst) {
  const baseHours = [23, 20, 17, 14, 11, 8, 5, 2];
  final ref = kst.subtract(const Duration(minutes: 10));
  for (final hour in baseHours) {
    if (ref.hour >= hour) return _slot(ref, hour);
  }
  return _slot(ref.subtract(const Duration(days: 1)), 23);
}

Map<String, String> _slot(DateTime day, int hour) => {
      'date': '${day.year}${_two(day.month)}${_two(day.day)}',
      'time': '${_two(hour)}00',
    };

/// 예보 시각의 키. 한국 시간의 연월일시다.
String kmaHourKey(DateTime kst) =>
    '${kst.year}${_two(kst.month)}${_two(kst.day)}${_two(kst.hour)}';

/// 단기예보 응답을 시각별로 묶는다. 하늘·강수·바람이 다 있는 시각만 쓴다.
///
/// 한 번에 받는 개수에 걸려 마지막 시각의 항목이 잘리면 비가 맑음으로 읽힐 수 있다.
Map<String, HourForecast> hourlyForecast(List<dynamic> items) {
  final slots = <String, Map<String, String>>{};
  for (final item in items.whereType<Map<dynamic, dynamic>>()) {
    final slot = '${item['fcstDate']}${item['fcstTime']}';
    if (slot.length != 12) continue;
    (slots[slot.substring(0, 10)] ??= {})['${item['category']}'] =
        '${item['fcstValue']}';
  }
  final hours = <String, HourForecast>{};
  for (final MapEntry(key: hour, value: values) in slots.entries) {
    final (rain, sky) = (values['PTY'], values['SKY']);
    final wind = double.tryParse(values['WSD'] ?? '');
    if (rain == null || sky == null || wind == null) continue;
    final temperature = values['TMP'];
    hours[hour] = HourForecast(
      condition: classifyWeather(rain, wind, sky),
      temperature: temperature == null ? null : '$temperature°C',
      wind: wind,
    );
  }
  return hours;
}

/// 위도와 경도를 기상청 동네예보 격자로 바꾼다. 기상청이 공개한 람베르트 정각원추도법 식이다.
({int nx, int ny}) kmaGrid(double lat, double lng) {
  const radian = math.pi / 180;
  const earth = 6371.00877 / 5;
  const parallel1 = 30 * radian;
  const parallel2 = 60 * radian;
  double half(double angle) => math.tan(math.pi / 4 + angle / 2);
  final n = math.log(math.cos(parallel1) / math.cos(parallel2)) /
      math.log(half(parallel2) / half(parallel1));
  final f = math.pow(half(parallel1), n) * math.cos(parallel1) / n;
  double radius(double angle) => earth * f / math.pow(half(angle), n);
  final r = radius(lat * radian);
  final theta = (lng - 126) * radian * n;
  return (
    nx: (r * math.sin(theta) + 43.5).floor(),
    ny: (radius(38 * radian) - r * math.cos(theta) + 136.5).floor(),
  );
}

String _two(int value) => value.toString().padLeft(2, '0');
