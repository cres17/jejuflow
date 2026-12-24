import 'dart:math' as math;

/// 하루 중 해가 떠 있는 때. 통신 없이 날짜로 계산한다.
///
/// 섬의 동쪽 끝과 서쪽 끝의 해 지는 시각이 3분도 차이 나지 않아 한가운데 값을 함께 쓴다.
///
/// 일정의 시각은 제주에서 볼 시계의 시각이다. 해외에서 여행을 준비하는 기기에서도 오후 1시
/// 일정을 밤으로 보지 않도록, 기기 시간대로 바꾸지 않고 시계에 적힌 숫자끼리 비교한다.
class Daylight {
  const Daylight({required this.sunrise, required this.sunset});

  final DateTime sunrise;
  final DateTime sunset;

  /// 해가 뜨기 전과 진 뒤에도 이만큼은 둘러볼 만큼 밝다.
  static const twilight = Duration(minutes: 20);

  static const _lat = 33.38;
  static const _lng = 126.55;
  static final _days = <int, Daylight>{};

  /// [time]이 든 날의 해.
  factory Daylight.on(DateTime time) =>
      _days[(time.year * 100 + time.month) * 100 + time.day] ??=
          _compute(time.year, time.month, time.day);

  // 미국 해양대기청(NOAA)의 어림식. 오차는 1~2분이다.
  static Daylight _compute(int year, int month, int day) {
    final dayOfYear =
        DateTime.utc(year, month, day).difference(DateTime.utc(year)).inDays;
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
    // 세계 표준시로 나온 분에 9시간을 더해 한국 시계의 시각으로 적는다
    DateTime at(double degrees) => DateTime(
        year, month, day, 9, 0, ((720 - 4 * degrees - equation) * 60).round());
    return Daylight(sunrise: at(_lng + halfDay), sunset: at(_lng - halfDay));
  }

  bool isDark(DateTime time) =>
      time.isBefore(sunrise.subtract(twilight)) ||
      time.isAfter(sunset.add(twilight));
}
