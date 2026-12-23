import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/weather.dart';
import 'package:jejuflow/core/utils/kma_forecast.dart';

/// 14시 발표처럼 [firstHour]시부터 시작하는 응답을 만든다.
List<Map<String, String>> forecast(String date, int firstHour,
        {required String pty, int hours = 3}) =>
    [
      for (var hour = firstHour; hour < firstHour + hours; hour++)
        for (final (category, value) in [
          ('TMP', '${hour - 4}'),
          ('SKY', '4'),
          ('PTY', pty),
          ('WSD', '3.5'),
        ])
          {
            'fcstDate': date,
            'fcstTime': '${hour.toString().padLeft(2, '0')}00',
            'category': category,
            'fcstValue': value,
          },
    ];

void main() {
  // 한국 시각을 실제 시점으로 바꾼다
  DateTime korea(int day, int hour, [int minute = 0]) =>
      DateTime.utc(2026, 12, day, hour - 9, minute);

  ZoneForecast zone(List<Map<String, String>> items) => ZoneForecast(
        issued: '202612231400',
        fetchedAt: korea(23, 14),
        hours: hourlyForecast(items),
      );

  group('ZoneForecast.at', () {
    test('발표 직후에는 다음 정시 예보를 써서 비를 맑음으로 바꾸지 않는다', () {
      final hour = zone(forecast('20261223', 15, pty: '1')).at(korea(23, 14, 20));
      expect(hour?.condition, WeatherCondition.rain);
      expect(hour?.temperature, '11°C');
    });

    test('그 시각의 예보가 있으면 그 값을 쓴다', () {
      final hour = zone(forecast('20261223', 15, pty: '0')).at(korea(23, 16, 59));
      expect(hour?.temperature, '12°C');
    });

    test('같은 시각이라도 다른 날짜의 예보는 쓰지 않는다', () {
      final hour = zone([
        ...forecast('20261222', 9, pty: '1'),
        ...forecast('20261223', 9, pty: '0'),
      ]).at(korea(23, 9));
      expect(hour?.condition, WeatherCondition.cloudy);
    });

    test('예보가 없는 때는 맑음으로 채우지 않는다', () {
      expect(zone(const []).at(korea(23, 23)), isNull);
      expect(zone(forecast('20261223', 9, pty: '0')).at(korea(23, 23)), isNull);
    });

    test('항목이 잘린 시각은 비가 없는 것으로 읽지 않는다', () {
      final items = forecast('20261223', 15, pty: '1', hours: 1)
        ..removeWhere((item) => item['category'] == 'PTY');
      expect(hourlyForecast(items), isEmpty);
    });

    test('저장했다가 읽어도 같은 예보다', () {
      final saved = zone(forecast('20261223', 15, pty: '1')).toJson();
      final restored = ZoneForecast.fromJson(jsonDecode(jsonEncode(saved)));
      expect(restored.issued, '202612231400');
      expect(restored.hours, hasLength(3));
      expect(restored.at(korea(23, 15))?.condition, WeatherCondition.rain);
      expect(restored.at(korea(23, 15))?.wind, 3.5);
    });
  });

  test('기상청이 공개한 격자 좌표와 같다', () {
    // 서울시청, 제주시청, 부산시청
    expect(kmaGrid(37.5665, 126.9780), (nx: 60, ny: 127));
    expect(kmaGrid(33.4996, 126.5312), (nx: 53, ny: 38));
    expect(kmaGrid(35.1796, 129.0756), (nx: 98, ny: 76));
  });

  group('kmaBaseDateTime', () {
    test('발표 자료가 올라오는 정시 10분 뒤부터 새 발표를 쓴다', () {
      expect(kmaBaseDateTime(DateTime.utc(2026, 12, 23, 14, 9)),
          {'date': '20261223', 'time': '1100'});
      expect(kmaBaseDateTime(DateTime.utc(2026, 12, 23, 14, 10)),
          {'date': '20261223', 'time': '1400'});
    });

    test('새벽 첫 발표 전에는 전날 23시 발표를 쓴다', () {
      expect(kmaBaseDateTime(DateTime.utc(2027, 1, 1, 1, 30)),
          {'date': '20261231', 'time': '2300'});
    });
  });

  test('kstNow는 기기 시간대와 무관하게 한국 시각을 돌려준다', () {
    // 뉴욕 12월 22일 오전 9시 20분 = 한국 12월 22일 오후 11시 20분
    final instant = DateTime.utc(2026, 12, 22, 14, 20);
    for (final now in [instant, instant.toLocal()]) {
      final kst = kstNow(now);
      expect((kst.day, kst.hour, kst.minute), (22, 23, 20));
      expect(kmaBaseDateTime(kst), {'date': '20261222', 'time': '2300'});
    }
  });
}
