import 'dart:math' as math;

import '../models/trip.dart';
import 'jeju_travel.dart';
import 'route_utils.dart';

/// 두 장소 사이에서 하는 일.
enum JourneyMove { walking, waiting, riding }

/// 어느 시각에 하루 동선의 어디쯤 있는지.
class JourneyMoment {
  const JourneyMoment({
    required this.point,
    required this.stop,
    this.move,
    this.line,
    this.arrived = false,
    this.eastward = true,
  });

  final GeoPoint point;

  /// 머무는 장소의 순번. 아직 도착하지 않았으면 가고 있는 장소다.
  final int stop;

  /// 두 장소 사이를 가는 중이면 무엇을 하는지. 머무는 중이면 null이다.
  final JourneyMove? move;

  /// 타고 있거나 기다리는 버스 번호. 어떤 버스인지 모르면 null이다.
  final String? line;
  final bool arrived;

  /// 동쪽을 보고 있는지
  final bool eastward;
}

/// 이동의 한 부분. 버스를 기다리는 동안에는 [path]가 한 점이다.
class JourneyLeg {
  const JourneyLeg({
    required this.move,
    required this.start,
    required this.end,
    required this.path,
    this.line,
  });

  final JourneyMove move;
  final DateTime start;
  final DateTime end;
  final List<GeoPoint> path;
  final String? line;
}

class JourneyStop {
  const JourneyStop({
    required this.index,
    required this.point,
    required this.arrival,
    required this.leaving,
    required this.legs,
  });

  /// 하루 일정에서의 순번
  final int index;
  final GeoPoint point;
  final DateTime arrival;

  /// 다음 장소로 나서는 시각. 마지막 장소면 null이다.
  final DateTime? leaving;

  /// 다음 장소까지 걷고 기다리고 타는 순서. 마지막 장소면 비어 있다.
  final List<JourneyLeg> legs;
}

/// 하루 일정을 시각에 따라 따라간다. 위치를 모르는 장소는 건너뛴다.
class Journey {
  factory Journey(List<DayPlanItem> plan) {
    final placed = [
      for (final (index, item) in plan.indexed)
        if (item.point != null) (index: index, item: item),
    ];
    return Journey._([
      for (final (i, (:index, :item)) in placed.indexed)
        if (i + 1 < placed.length)
          JourneyStop(
            index: index,
            point: item.point!,
            arrival: item.arrival,
            leaving: placed[i + 1].item.setOff,
            legs: _legsOf(placed[i + 1].item),
          )
        else
          JourneyStop(
            index: index,
            point: item.point!,
            arrival: item.arrival,
            leaving: null,
            legs: const [],
          ),
    ]);
  }

  const Journey._(this.stops);

  final List<JourneyStop> stops;

  /// 위치를 아는 장소가 하나도 없으면 null이다.
  JourneyMoment? at(DateTime time) {
    if (stops.isEmpty) return null;
    final first = stops.first;
    if (time.isBefore(first.arrival)) {
      return JourneyMoment(point: first.point, stop: first.index);
    }
    for (var i = 0; i + 1 < stops.length; i++) {
      final stop = stops[i];
      final next = stops[i + 1];
      final eastward = next.point.lng >= stop.point.lng;
      if (time.isBefore(stop.leaving!)) {
        return JourneyMoment(
          point: stop.point,
          stop: stop.index,
          arrived: true,
          eastward: eastward,
        );
      }
      if (time.isBefore(next.arrival)) {
        final leg = stop.legs
            .firstWhere((leg) => time.isBefore(leg.end), orElse: () => stop.legs.last);
        final total = leg.end.difference(leg.start).inSeconds;
        final passed = time.difference(leg.start).inSeconds;
        final (:point, eastward: facing) =
            _along(leg.path, total == 0 ? 1 : passed / total);
        return JourneyMoment(
          point: point,
          stop: next.index,
          move: leg.move,
          line: leg.line,
          eastward: facing ?? eastward,
        );
      }
    }
    return JourneyMoment(
      point: stops.last.point,
      stop: stops.last.index,
      arrived: true,
    );
  }
}

/// [item]까지 오는 길을 시각이 붙은 단계로 나눈다.
List<JourneyLeg> _legsOf(DayPlanItem item) {
  final trip = item.travel!;
  var clock = item.setOff!;
  JourneyLeg leg(JourneyMove move, int minutes, List<GeoPoint> path,
      [String? line]) {
    final start = clock;
    clock = clock.add(Duration(minutes: minutes));
    return JourneyLeg(
        move: move, start: start, end: clock, path: path, line: line);
  }

  if (trip.isRough) {
    return [
      leg(trip.onFoot ? JourneyMove.walking : JourneyMove.riding, trip.minutes,
          trip.path),
    ];
  }
  return [
    for (final step in trip.steps)
      ...switch (step) {
        WalkStep() => [leg(JourneyMove.walking, step.minutes, step.path)],
        BusStep() => [
            leg(JourneyMove.waiting, step.waitMinutes, [step.board.point],
                step.lines.first),
            leg(JourneyMove.riding, step.minutes, step.path, step.lines.first),
          ],
      },
  ];
}

/// [path]를 [progress]만큼 간 자리와, 거기서 동쪽을 보고 가는지.
({GeoPoint point, bool? eastward}) _along(
    List<GeoPoint> path, double progress) {
  // 짧은 거리의 비율만 필요하므로 위도에 따른 경도의 길이만 맞춘다
  final lengths = [
    for (var i = 0; i + 1 < path.length; i++)
      math.sqrt(math.pow((path[i + 1].lng - path[i].lng) * 0.84, 2) +
          math.pow(path[i + 1].lat - path[i].lat, 2)),
  ];
  var left = lengths.fold(0.0, (sum, length) => sum + length) * progress;
  for (final (i, length) in lengths.indexed) {
    if (left < length) {
      final (from, to) = (path[i], path[i + 1]);
      final ratio = left / length;
      return (
        point: (
          lat: from.lat + (to.lat - from.lat) * ratio,
          lng: from.lng + (to.lng - from.lng) * ratio,
        ),
        eastward: to.lng == from.lng ? null : to.lng > from.lng,
      );
    }
    left -= length;
  }
  return (point: path.last, eastward: null);
}
