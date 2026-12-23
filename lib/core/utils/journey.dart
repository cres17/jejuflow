import 'dart:math' as math;

import 'jeju_travel.dart';
import 'route_utils.dart';

/// 어느 시각에 하루 동선의 어디쯤 있는지.
class JourneyMoment {
  const JourneyMoment({
    required this.point,
    required this.stop,
    this.walking = false,
    this.arrived = false,
    this.eastward = true,
  });

  final GeoPoint point;

  /// 머무는 장소의 순번. 아직 도착하지 않았으면 가고 있는 장소다.
  final int stop;

  /// 두 장소 사이를 가는 중인지
  final bool walking;
  final bool arrived;

  /// 동쪽을 보고 있는지
  final bool eastward;
}

class JourneyStop {
  const JourneyStop({
    required this.index,
    required this.point,
    required this.arrival,
    required this.leaving,
    required this.path,
  });

  /// 하루 일정에서의 순번
  final int index;
  final GeoPoint point;
  final DateTime arrival;

  /// 다음 장소로 나서는 시각. 마지막 장소면 null이다.
  final DateTime? leaving;

  /// 다음 장소로 가는 길. 마지막 장소면 비어 있다.
  final List<GeoPoint> path;
}

/// 하루 일정을 시각에 따라 따라간다. 위치를 모르는 장소는 건너뛴다.
class Journey {
  factory Journey(List<DayPlanItem> plan) {
    final placed = [
      for (final (index, item) in plan.indexed)
        if (item.point case final point?)
          (index: index, point: point, arrival: item.arrival),
    ];
    return Journey._([
      for (final (i, place) in placed.indexed)
        if (i + 1 < placed.length)
          JourneyStop(
            index: place.index,
            point: place.point,
            arrival: place.arrival,
            // 방문 시각까지 여유가 있으면 앞 장소에서 더 머물다 나선다
            leaving: placed[i + 1].arrival.subtract(Duration(
                minutes: estimateTravel(place.point, placed[i + 1].point)
                    .minutes)),
            path: roadPath(place.point, placed[i + 1].point),
          )
        else
          JourneyStop(
            index: place.index,
            point: place.point,
            arrival: place.arrival,
            leaving: null,
            path: const [],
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
        final total = next.arrival.difference(stop.leaving!).inSeconds;
        final passed = time.difference(stop.leaving!).inSeconds;
        return JourneyMoment(
          point: _along(stop.path, passed / total),
          stop: next.index,
          walking: true,
          eastward: eastward,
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

/// [path]를 [progress]만큼 간 자리.
GeoPoint _along(List<GeoPoint> path, double progress) {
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
        lat: from.lat + (to.lat - from.lat) * ratio,
        lng: from.lng + (to.lng - from.lng) * ratio,
      );
    }
    left -= length;
  }
  return path.last;
}
