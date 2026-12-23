import '../utils/jeju_travel.dart';

/// 버스 정류장.
class BusStop {
  const BusStop({required this.name, required this.id, required this.point});

  final String name;

  /// 도착 정보를 조회할 때 쓰는 TAGO 정류소 번호
  final String id;
  final GeoPoint point;
}

/// 제주 버스의 종류. 급행은 큰 정류장에만 선다.
enum BusKind { express, trunk, branch }

/// 한 이동을 이루는 걷기나 버스 한 번.
sealed class TripStep {
  const TripStep({
    required this.minutes,
    required this.km,
    required this.path,
  });

  /// 걷거나 타고 있는 시간
  final int minutes;
  final double km;
  final List<GeoPoint> path;
}

class WalkStep extends TripStep {
  const WalkStep({
    required super.minutes,
    required super.km,
    required super.path,
  });
}

class BusStep extends TripStep {
  const BusStep({
    required super.minutes,
    required super.km,
    required super.path,
    required this.lines,
    required this.kind,
    required this.headsign,
    required this.board,
    required this.alight,
    required this.between,
    required this.waitMinutes,
  });

  /// 탈 수 있는 버스 번호. 같은 구간을 함께 다니는 노선도 들어 있다.
  final List<String> lines;
  final BusKind kind;

  /// 이 버스가 가는 끝 정류장
  final String headsign;
  final BusStop board;
  final BusStop alight;

  /// 타고 내리는 사이에 지나는 정류장
  final List<BusStop> between;

  /// 버스를 기다리는 시간. 배차 간격으로 어림한 값이다.
  final int waitMinutes;

  int get stopCount => between.length + 1;
}

/// 한 곳에서 다음 곳까지 걷기와 버스로 가는 방법 하나.
class Trip extends Travel {
  Trip(this.steps)
      : _roughPath = const [],
        super(
          km: steps.fold(0, (sum, step) => sum + step.km),
          minutes: steps.fold(
              0,
              (sum, step) =>
                  sum + step.minutes + (step is BusStep ? step.waitMinutes : 0)),
          onFoot: !steps.any((step) => step is BusStep),
        );

  /// 섬처럼 노선 자료가 닿지 않는 곳. 도로 거리로 어림한 시간만 안다.
  Trip.rough(Travel travel, this._roughPath)
      : steps = const [],
        super(
          km: travel.km,
          minutes: travel.minutes,
          onFoot: travel.onFoot,
        );

  final List<TripStep> steps;
  final List<GeoPoint> _roughPath;

  /// 어떤 버스를 타는지 모르는 이동인지
  bool get isRough => steps.isEmpty;

  Iterable<BusStep> get rides => steps.whereType<BusStep>();
  int get transfers => rides.isEmpty ? 0 : rides.length - 1;
  int get walkMinutes => steps
      .whereType<WalkStep>()
      .fold(0, (sum, step) => sum + step.minutes);

  List<GeoPoint> get path =>
      isRough ? _roughPath : [for (final step in steps) ...step.path];
}
