import 'dart:math' as math;

import 'kma_forecast.dart';

/// 하루 중 해가 떠 있는 때. 통신 없이 날짜로 계산한다.
///
/// 섬의 동쪽 끝과 서쪽 끝의 해 지는 시각이 3분도 차이 나지 않아 한가운데 값을 함께 쓴다.
class Daylight {
  const Daylight({required this.sunrise, required this.sunset});

  final DateTime sunrise;
  final DateTime sunset;

  /// 해가 뜨기 전과 진 뒤에도 이만큼은 둘러볼 만큼 밝다.
  static const twilight = Duration(minutes: 20);

  static const _lat = 33.38;
  static const _lng = 126.55;
  static final _days = <int, Daylight>{};

  /// [instant]가 든 날(한국 시간)의 해.
  factory Daylight.on(DateTime instant) {
    final kst = kstNow(instant);
    final midnight = DateTime.utc(kst.year, kst.month, kst.day);
    return _days[midnight.millisecondsSinceEpoch] ??= _compute(midnight);
  }

  // 미국 해양대기청(NOAA)의 어림식. 오차는 1~2분이다.
  static Daylight _compute(DateTime midnight) {
    final dayOfYear = midnight.difference(DateTime.utc(midnight.year)).inDays;
    final g = 2 * math.pi / 365 * dayOfYear;
    final equation = 229.18 *
        (0.000075 +
            0.001868 * math.cos(g) -
            0.032077 * math.sin(g) -
            0.014615 * math.cos(2 * g) -
            0.040849 * math.sin(2 * g));
    final tilt = 0.006918 -
        0.399912 * math.cos(g) +
        0.070257 * math.sin(g) -
        0.006758 * math.cos(2 * g) +
        0.000907 * math.sin(2 * g) -
        0.002697 * math.cos(3 * g) +
        0.00148 * math.sin(3 * g);
    const lat = _lat * math.pi / 180;
    final halfDay = math.acos(
          math.cos(90.833 * math.pi / 180) / (math.cos(lat) * math.cos(tilt)) -
              math.tan(lat) * math.tan(tilt),
        ) *
        180 /
        math.pi;
    DateTime at(double degrees) => midnight
        .add(Duration(seconds: ((720 - 4 * degrees - equation) * 60).round()))
        .toLocal();
    return Daylight(sunrise: at(_lng + halfDay), sunset: at(_lng - halfDay));
  }

  bool isDark(DateTime instant) =>
      instant.isBefore(sunrise.subtract(twilight)) ||
      instant.isAfter(sunset.add(twilight));
}
