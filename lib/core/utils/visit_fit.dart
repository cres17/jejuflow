import 'dart:math' as math;

import '../models/forecast.dart';
import '../models/place_kind.dart';
import 'daylight.dart';
import 'jeju_travel.dart';

/// 문 닫기 이만큼 전에는 도착해야 들를 수 있다고 본다.
const _lastEntryMinutes = 30;

/// 머무는 동안 이 간격으로 날씨와 해를 살핀다.
const _stepMinutes = 30;

/// 한 곳에 머무는 동안 겪는 일. 도착한 순간만 보면 곧 비가 오거나 해가 지는 것을 놓친다.
class VisitFit {
  const VisitFit._({
    required this.arrival,
    required this.departure,
    required this.weather,
    required this.wetShare,
    required this.darkShare,
    required this.isClosed,
    required this.cutShare,
  });

  factory VisitFit({
    required GeoPoint point,
    required PlaceKind kind,
    required bool isOutdoor,
    required DateTime arrival,
    required int stayMinutes,
    String? hours,
    Map<WeatherZone, ZoneForecast> forecasts = const {},
  }) {
    final forecast = forecasts[WeatherZone.of(point)];
    var steps = 0, wet = 0, dark = 0;
    for (var minute = 0; minute < stayMinutes; minute += _stepMinutes) {
      final at = arrival.add(Duration(minutes: minute));
      steps++;
      if (!isOutdoor) continue;
      if (forecast?.at(at)?.condition.isBad ?? false) wet++;
      if (kind.needsDaylight && Daylight.on(at).isDark(at)) dark++;
    }
    return VisitFit._(
      arrival: arrival,
      departure: arrival.add(Duration(minutes: stayMinutes)),
      weather: forecast?.at(arrival),
      wetShare: steps == 0 ? 0 : wet / steps,
      darkShare: steps == 0 ? 0 : dark / steps,
      isClosed: !isOpenAt(hours, arrival),
      cutShare: _cutShare(arrival, stayMinutes, hours, kind),
    );
  }

  final DateTime arrival;
  final DateTime departure;

  /// 도착할 때의 날씨. 예보가 없으면 null이다.
  final HourForecast? weather;

  /// 야외에서 비나 강풍을 맞는 시간의 비율
  final double wetShare;

  /// 볼 것이 없을 만큼 어두운 시간의 비율
  final double darkShare;

  /// 알려진 영업시간으로 볼 때 문을 닫았거나 곧 닫는지
  final bool isClosed;

  /// 문을 닫아 다 보지 못하는 시간의 비율. 영업시간을 모르면 보통의 시간으로 어림한다.
  final double cutShare;

  /// 이동 시간으로 바꾼 불편. 내내 비를 맞는 야외는 이동 90분, 깜깜한 야외는 120분, 문을 닫은
  /// 곳은 110분과 같게 본다.
  double get penalty =>
      (wetShare == 0 ? 0 : 30 + 60 * wetShare) +
      (darkShare == 0 ? 0 : 20 + 100 * darkShare) +
      110 * cutShare;
}

/// 머무는 시간 가운데 문을 닫아 못 보는 비율. 늘 열려 있는 곳이면 0이다.
double _cutShare(
    DateTime arrival, int stayMinutes, String? hours, PlaceKind kind) {
  final usual = hours?.toLowerCase() == 'all day' ? null : kind.usualHours;
  final span = _parse(hours) ??
      (usual == null ? null : (usual.$1 * 60, usual.$2 * 60));
  if (span == null) return 0;
  final from = arrival.hour * 60 + arrival.minute;
  final open = math.min(from + stayMinutes, span.$2) - math.max(from, span.$1);
  return (1 - open / stayMinutes).clamp(0.0, 1.0);
}

(int, int)? _parse(String? hours) {
  final match =
      RegExp(r'^(\d{2}):(\d{2})-(\d{2}):(\d{2})$').firstMatch(hours ?? '');
  if (match == null) return null;
  int at(int group) => int.parse(match.group(group)!);
  return (at(1) * 60 + at(2), at(3) * 60 + at(4));
}

/// [hours]가 '09:00-18:00' 꼴이고 그 밖의 시각에 도착할 때만 false다.
bool isOpenAt(String? hours, DateTime arrival) {
  final known = _parse(hours);
  if (known == null) return true;
  final minute = arrival.hour * 60 + arrival.minute;
  return minute >= known.$1 && minute <= known.$2 - _lastEntryMinutes;
}
