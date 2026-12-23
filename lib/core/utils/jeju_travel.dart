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
  final a = _fromSummit(from);
  final b = _fromSummit(to);
  final straight = _length((x: a.x - b.x, y: a.y - b.y));
  if (straight == 0) return 0;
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
    return straight * _winding;
  }
  // 산에 닿는 곳까지 곧게 가고, 산 둘레를 돌아, 다시 곧게 간다
  final angle = math.acos(
    ((a.x * b.x + a.y * b.y) / (fromA * fromB)).clamp(-1.0, 1.0),
  );
  final around = angle - math.acos(radius / fromA) - math.acos(radius / fromB);
  return _winding *
      (math.sqrt(fromA * fromA - radius * radius) +
          math.sqrt(fromB * fromB - radius * radius) +
          radius * math.max(0, around));
}

({double x, double y}) _fromSummit(GeoPoint point) => (
      x: (point.lng - _hallasan.lng) *
          111.32 *
          math.cos(_hallasan.lat * math.pi / 180),
      y: (point.lat - _hallasan.lat) * 110.9,
    );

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

/// 걷기와 버스 중 빠른 쪽으로 어림한다. 실제 배차와 환승은 반영하지 않는다.
Travel estimateTravel(GeoPoint from, GeoPoint to) {
  final km = roadKm(from, to);
  final walk = (km / _walkKmPerHour * 60).ceil();
  final bus = _busOverheadMinutes + (km / _busKmPerHour * 60).round();
  return Travel(km: km, minutes: math.min(walk, bus), onFoot: walk <= bus);
}
