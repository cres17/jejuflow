import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/weather.dart';
import 'package:jejuflow/core/utils/kma_forecast.dart';
import 'package:jejuflow/core/utils/weather_utils.dart';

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
  group('forecastAt', () {
    test('발표 직후에는 다음 정시 예보를 써서 비를 맑음으로 바꾸지 않는다', () {
      final items = forecast('20261223', 15, pty: '1');
      final now = forecastAt(items, DateTime.utc(2026, 12, 23, 14, 20));
      expect(now['PTY'], '1');
      expect(now['TMP'], '11');
      expect(
        classifyWeather(now['PTY']!, double.parse(now['WSD']!), now['SKY']!),
        WeatherCondition.rain,
      );
    });

    test('현재 시각의 예보가 있으면 그 값을 쓴다', () {
      final items = forecast('20261223', 15, pty: '0');
      expect(forecastAt(items, DateTime.utc(2026, 12, 23, 16, 59))['TMP'], '12');
    });

    test('같은 시각이라도 지난 날짜의 예보는 쓰지 않는다', () {
      final items = [
        ...forecast('20261222', 9, pty: '1'),
        ...forecast('20261223', 9, pty: '0'),
      ];
      expect(forecastAt(items, DateTime.utc(2026, 12, 23, 9))['PTY'], '0');
    });

    test('현재 이후의 예보가 없으면 맑음으로 채우지 않고 실패로 알린다', () {
      final now = DateTime.utc(2026, 12, 23, 23);
      expect(() => forecastAt(const [], now), throwsFormatException);
      expect(() => forecastAt(forecast('20261223', 9, pty: '0'), now),
          throwsFormatException);
    });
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
