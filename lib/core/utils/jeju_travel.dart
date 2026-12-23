import 'dart:math' as math;

typedef GeoPoint = ({double lat, double lng});

/// 제주 본섬과 부속 섬이 들어가는 범위. 여행 전에 육지에서 연 위치를 걸러 낸다.
bool isOnJeju(GeoPoint point) =>
    point.lat > 33.1 &&
    point.lat < 33.6 &&
    point.lng > 126.1 &&
    point.lng < 127.0;

const _hallasan = (lat: 33.3617, lng: 126.5292);

/// 한라산 정상에서 이 거리 안으로는 지나는 길이 없다고 보고 돌아간다.
const _mountainKm = 11.0;

/// 굽은 길 때문에 길어지는 비율. 두 값은 터미널·공항에서 협재, 서귀포, 오설록 등
/// 일곱 구간의 실제 도로 거리에 맞췄다. 평균 오차는 4%이고 직선거리는 21%였다.
const _winding = 1.14;

/// 두 곳 사이의 도로 거리 추정값(km).
///
/// 제주는 한가운데에 한라산이 있어 남북을 오가는 길이 직선거리보다 훨씬 길다.
double roadKm(GeoPoint from, GeoPoint to) {
  final a = kmFromSummit(from);
  final b = kmFromSummit(to);
  final detour = _detour(a, b);
  if (detour == null) {
    return _length((x: a.x - b.x, y: a.y - b.y)) * _winding;
  }
  final (:radius, start: _, :sweep) = detour;
  // 산에 닿는 곳까지 곧게 가고, 산 둘레를 돌아, 다시 곧게 간다
  double tangent(double distance) =>
      math.sqrt(math.max(0, distance * distance - radius * radius));
  return _winding *
      (tangent(_length(a)) + tangent(_length(b)) + radius * sweep.abs());
}

/// [roadKm]이 재는 길을 지도에 그릴 점들.
List<GeoPoint> roadPath(GeoPoint from, GeoPoint to) {
  final detour = _detour(kmFromSummit(from), kmFromSummit(to));
  if (detour == null) return [from, to];
  final (:radius, :start, :sweep) = detour;
  final steps = math.max(1, (sweep.abs() / 0.12).ceil());
  return [
    from,
    for (var i = 0; i <= steps; i++)
      _toPoint(
        radius * math.cos(start + sweep * i / steps),
        radius * math.sin(start + sweep * i / steps),
      ),
    to,
  ];
}

/// 곧게 가면 산을 지나게 될 때 돌아가는 원호. 지나지 않으면 null이다.
({double radius, double start, double sweep})? _detour(
    ({double x, double y}) a, ({double x, double y}) b) {
  final straight = _length((x: a.x - b.x, y: a.y - b.y));
  if (straight == 0) return null;
  final fromA = _length(a);
  final fromB = _length(b);
  // 산 안쪽에 있는 곳은 그 높이에서부터 돌아 내려온다
  final radius = math.min(_mountainKm, math.min(fromA, fromB));
  final along = -(a.x * (b.x - a.x) + a.y * (b.y - a.y)) / straight / straight;
  final nearest = _length((
    x: a.x + (b.x - a.x) * along,
    y: a.y + (b.y - a.y) * along,
  ));
  if (radius == 0 || along <= 0 || along >= 1 || nearest >= radius) {
    return null;
  }
  final angle = math.acos(
    ((a.x * b.x + a.y * b.y) / (fromA * fromB)).clamp(-1.0, 1.0),
  );
  final leave = math.acos(radius / fromA);
  final around = math.max(0.0, angle - leave - math.acos(radius / fromB));
  final turn = a.x * b.y - a.y * b.x < 0 ? -1.0 : 1.0;
  return (
    radius: radius,
    start: math.atan2(a.y, a.x) + turn * leave,
    sweep: turn * around,
  );
}

final _kmPerLng = 111.32 * math.cos(_hallasan.lat * math.pi / 180);
const _kmPerLat = 110.9;

GeoPoint _toPoint(double x, double y) => (
      lat: _hallasan.lat + y / _kmPerLat,
      lng: _hallasan.lng + x / _kmPerLng,
    );

/// 한라산 정상을 가운데에 놓은 평면 위의 자리(km). x는 동쪽, y는 북쪽으로 커진다.
({double x, double y}) kmFromSummit(GeoPoint point) => (
      x: (point.lng - _hallasan.lng) * _kmPerLng,
      y: (point.lat - _hallasan.lat) * _kmPerLat,
    );

/// 두 곳 사이의 직선거리(km)
double straightKm(GeoPoint from, GeoPoint to) {
  final a = kmFromSummit(from);
  final b = kmFromSummit(to);
  return _length((x: a.x - b.x, y: a.y - b.y));
}

/// 점을 이은 길의 길이(km)
double pathKm(List<GeoPoint> path) {
  var km = 0.0;
  for (var i = 0; i + 1 < path.length; i++) {
    km += straightKm(path[i], path[i + 1]);
  }
  return km;
}

double _length(({double x, double y}) v) => math.sqrt(v.x * v.x + v.y * v.y);

/// 한 곳에서 다음 곳까지 가는 거리와 시간의 추정값.
class Travel {
  const Travel({required this.km, required this.minutes, required this.onFoot});

  final double km;
  final int minutes;
  final bool onFoot;
}

const _walkKmPerHour = 4.5;

/// 급행 101·102·181번의 시각표는 시속 29~48km다. 정류장이 많은 간선·지선도 타므로 낮게 잡는다.
const _busKmPerHour = 30.0;

/// 정류장까지 오가며 걷는 10분과 배차를 기다리는 10분
const _busOverheadMinutes = 20;

/// 걷기와 버스 중 빠른 쪽으로 어림한다. 버스 노선 자료가 닿지 않는 섬에서만 쓴다.
Travel estimateTravel(GeoPoint from, GeoPoint to) {
  final km = roadKm(from, to);
  final walk = (km / _walkKmPerHour * 60).ceil();
  final bus = _busOverheadMinutes + (km / _busKmPerHour * 60).round();
  return Travel(km: km, minutes: math.min(walk, bus), onFoot: walk <= bus);
}
