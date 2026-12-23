import 'dart:convert';
import 'dart:math' as math;

import '../constants/jeju_bus_data.dart';
import '../models/trip.dart';
import 'jeju_travel.dart';

/// 지도에 그릴 길. [rank]가 2이면 큰길이다.
typedef JejuRoad = ({int rank, List<GeoPoint> path});

/// 가까운 정류장의 순번과 직선거리(km)
typedef NearbyStop = ({int stop, double km});

/// 이보다 가까운 정류장끼리는 걸어서 갈아탈 수 있다.
const _transferKm = 0.3;

/// 이 안에 정류장이 있으면 그보다 먼 정류장은 찾지 않는다.
const _walkableKm = 1.4;

/// 정류장이 멀어도 이만큼까지는 걷는다.
const _farthestKm = 3.2;

/// 한 노선이 한 방향으로 서는 정류장과 걸리는 시간.
class BusPattern {
  BusPattern._({
    required this.number,
    required this.kind,
    required this.headsign,
    required this.headway,
    required this.stops,
    required this.shapes,
  }) {
    final (perKm, perStop) = switch (kind) {
      BusKind.express => (1.2, 0.5),
      // 300번대와 600번대는 신호와 정류장이 많은 시내를 다닌다
      _ when number.startsWith('3') || number.startsWith('6') => (1.9, 0.35),
      _ => (1.35, 0.35),
    };
    for (final shape in shapes) {
      final km = pathKm(shape);
      kmTo.add(kmTo.last + km);
      minutesTo.add(minutesTo.last + km * perKm + perStop);
    }
  }

  final String number;
  final BusKind kind;
  final String headsign;

  /// 배차 간격(분). 시각표가 아니라 어림한 값이다.
  final int headway;

  /// [TransitNetwork.stops]의 순번
  final List<int> stops;

  /// 정류장에서 다음 정류장까지의 길 모양
  final List<List<GeoPoint>> shapes;

  /// 첫 정류장에서 걸리는 시간과 거리
  final minutesTo = <double>[0];
  final kmTo = <double>[0];

  /// 평균으로 기다리는 시간. 버스 시각에 맞춰 나선다고 보고 12분을 넘기지 않는다.
  double get waitMinutes => math.min(12, headway / 2);
}

/// 실제 정류장과 노선으로 만든 제주 버스 노선망.
class TransitNetwork {
  TransitNetwork._({
    required this.stops,
    required this.patterns,
    required this.roads,
    required this.coast,
  }) {
    for (final (index, stop) in stops.indexed) {
      (_cells[_cellOf(stop.point)] ??= []).add(index);
    }
    transfers = [
      for (final (index, stop) in stops.indexed)
        [
          for (final near in _around(stop.point))
            if (near.stop != index && near.km < _transferKm) near,
        ],
    ];
  }

  factory TransitNetwork.parse(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final stops = [
      for (final [String name, int id, int lat, int lng] in data['stops'] as List)
        BusStop(name: name, id: 'JEB$id', point: _unpack([lat, lng])),
    ];
    final patterns = <BusPattern>[];
    for (final line in data['lines'] as List) {
      final both = line['stops'] as List;
      // 급행은 같은 길을 다니는 간선의 정류장을 따라 그린다
      final parents = [
        for (final parent in data['lines'] as List)
          if ((parent['no'] as List).first == line['follows'])
            parent['stops'] as List,
      ];
      for (final direction in const [0, 1]) {
        final sequence = (both[direction] as List).cast<int>();
        patterns.add(BusPattern._(
          number: (line['no'] as List)[direction] as String,
          kind: BusKind.values.byName(line['kind'] as String),
          headsign: (line['to'] as List)[direction] as String,
          headway: line['headway'] as int,
          stops: sequence,
          shapes: _shapesOf(stops, sequence, direction,
              shape: line['shape'] as List?,
              parent: [
                for (final both
                    in direction == 0 ? parents : parents.reversed)
                  ...(both[direction] as List).cast<int>(),
              ]),
        ));
      }
    }
    return TransitNetwork._(
      stops: stops,
      patterns: patterns,
      roads: [
        for (final [int rank, List path] in data['roads'] as List)
          (rank: rank, path: [for (final point in path) _unpack(point as List)]),
      ],
      coast: [
        for (final outline in data['coast'] as List)
          [for (final point in outline as List) _unpack(point as List)],
      ],
    );
  }

  static final instance = TransitNetwork.parse(jejuBusData);

  final List<BusStop> stops;
  final List<BusPattern> patterns;
  final List<JejuRoad> roads;

  /// 본섬과 우도의 해안선
  final List<List<GeoPoint>> coast;

  /// 정류장마다 걸어서 갈아탈 수 있는 정류장
  late final List<List<NearbyStop>> transfers;
  final _cells = <(int, int), List<int>>{};
  final _near = <GeoPoint, List<NearbyStop>>{};

  /// [point]에서 걸어갈 만한 정류장. 너무 멀면 비어 있다.
  ///
  /// 일정을 고칠 때마다 수천 곳을 다시 견주므로 찾은 것을 기억해 둔다.
  List<NearbyStop> stopsNear(GeoPoint point) {
    if (_near.length > 8000) _near.clear();
    return _near[point] ??= _findStopsNear(point);
  }

  List<NearbyStop> _findStopsNear(GeoPoint point) {
    final near = [
      for (final stop in _around(point))
        if (stop.km < _walkableKm) stop,
    ];
    final nearest = near.fold(_farthestKm, (km, stop) => math.min(km, stop.km));
    // 이 거리까지는 옆 칸만 봐도 빠지는 정류장이 없다
    if (nearest + 0.5 <= _walkableKm) return near;
    final all = [
      for (final (index, stop) in stops.indexed)
        (stop: index, km: straightKm(point, stop.point)),
    ];
    final first = all.fold(_farthestKm, (km, stop) => math.min(km, stop.km));
    return [
      for (final stop in all)
        if (stop.km < _walkableKm ||
            (stop.km < first + 0.5 && stop.km < _farthestKm))
          stop,
    ];
  }

  List<NearbyStop> _around(GeoPoint point) {
    final (column, row) = _cellOf(point);
    return [
      for (var x = column - 1; x <= column + 1; x++)
        for (var y = row - 1; y <= row + 1; y++)
          for (final stop in _cells[(x, y)] ?? const <int>[])
            (stop: stop, km: straightKm(point, stops[stop].point)),
    ];
  }

  static (int, int) _cellOf(GeoPoint point) {
    final (:x, :y) = kmFromSummit(point);
    return ((x / _walkableKm).floor(), (y / _walkableKm).floor());
  }
}

GeoPoint _unpack(List<dynamic> packed) =>
    (lat: 33 + (packed[0] as int) / 1e5, lng: 126 + (packed[1] as int) / 1e5);

List<List<GeoPoint>> _shapesOf(
  List<BusStop> stops,
  List<int> sequence,
  int direction, {
  List<dynamic>? shape,
  required List<int> parent,
}) {
  // 간선에서 가장 가까운 정류장의 순번
  final along = parent.isEmpty
      ? null
      : [
          for (final stop in sequence)
            List.generate(parent.length, (i) => i).reduce((a, b) =>
                straightKm(stops[stop].point, stops[parent[a]].point) <=
                        straightKm(stops[stop].point, stops[parent[b]].point)
                    ? a
                    : b),
        ];
  return [
    for (var i = 0; i + 1 < sequence.length; i++)
      [
        stops[sequence[i]].point,
        if (shape != null &&
            shape[0] == (direction == 0 ? i : sequence.length - 2 - i))
          ...switch ([for (final p in shape[1] as List) _unpack(p as List)]) {
            final points when direction == 0 => points,
            final points => points.reversed,
          },
        if (along != null)
          for (var at = along[i] + 1; at < along[i + 1]; at++)
            stops[parent[at]].point,
        stops[sequence[i + 1]].point,
      ],
  ];
}
