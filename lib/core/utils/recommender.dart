import 'dart:math' as math;

import '../models/forecast.dart';
import '../models/place_kind.dart';
import '../models/spot.dart';
import 'daylight.dart';
import 'jeju_travel.dart';
import 'route_utils.dart';
import 'taste.dart';
import 'transit_network.dart';
import 'trip_finder.dart';
import 'visit_fit.dart';

/// 비슷한 곳의 순서를 새로 고칠 때마다 섞는 폭(분)
const _shuffleMinutes = 15;

/// 노을을 볼 수 있는 곳을 앞당기는 만큼(분)
const _sunsetMinutes = 20;

/// 제주에서 바다로 지는 해가 보이는 서쪽의 경계
const _westLng = 126.45;

/// 이 거리 안이면 같은 동네로 본다.
const _sameAreaKm = 2.5;

/// 바로 갈 때보다 이만큼까지 더 걸리면 가는 길에 있다고 본다. 한 번 더 타는 버스를 기다리는
/// 시간을 더한 값이다.
const _onTheWayMinutes = 25;

/// 비교해 볼 후보의 수. 이보다 뒤에 있는 곳은 어떤 순서로도 앞에 오기 어렵다.
const _candidates = 300;

/// 이 카드를 권하는 까닭. 가장 도움이 되는 하나만 보여 준다.
enum SpotReason {
  /// 노을이 질 때 도착한다
  sunset,

  /// 여기는 날씨가 나쁘지만 거기는 괜찮다
  clearThere,

  /// 다녀온 뒤에 비가 온다
  beforeRain,

  /// 비가 와도 실내라 괜찮다
  dryInside,

  /// 다음 일정으로 가는 길이다
  onTheWay,
  lunch,
  dinner,

  /// 머무는 동안은 밝고, 나오면 곧 해가 진다
  beforeDark,

  /// 자주 담은 종류다
  liked,
  nearby,
}

/// 도착할 때의 날씨와 가는 길을 함께 본 추천 장소.
class RankedSpot {
  const RankedSpot({
    required this.spot,
    required this.travel,
    required this.weather,
    this.reason,
  });

  final Spot spot;

  /// 출발하는 곳에서 가는 길. 일정에 끼워 넣을 때는 앞 장소에서 가는 길이다.
  final Travel travel;

  /// 도착할 때의 날씨. 예보가 없으면 null이다.
  final HourForecast? weather;
  final SpotReason? reason;
}

/// 다음에 가기로 한 곳. 그 전에 다녀올 수 있는 곳을 앞세운다.
class NextStop {
  const NextStop({required this.point, required this.arrival});

  final GeoPoint point;
  final DateTime arrival;

  @override
  bool operator ==(Object other) =>
      other is NextStop && other.point == point && other.arrival == arrival;

  @override
  int get hashCode => Object.hash(point, arrival);
}

/// [origin]에서 지금 나서면 갈 만한 곳을 고른다.
///
/// 장소마다 이동 시간에 불편을 분으로 바꿔 더하고, 작은 곳부터 하나씩 뽑는다.
///
/// - 머무는 동안 비를 맞거나, 어두워지거나, 문을 닫는 만큼 뒤로 민다.
/// - 끼니때가 아니면 음식점을 미루고, [mealTimes]에 가까운 때도 미룬다.
/// - [next]가 있으면 거기로 가는 길에 있고 늦지 않는 곳을 앞세운다.
/// - [taste]가 좋아하는 종류를 최대 20분 앞당긴다.
/// - 방금 뽑은 곳과 종류나 동네가 같으면 다음 차례로 미뤄 한쪽으로 쏠리지 않게 한다.
///
/// [seed]로 비슷한 곳의 순서를 섞어 새로 고칠 때마다 다른 곳이 나온다.
List<RankedSpot> rankSpots(
  Iterable<Spot> spots, {
  required GeoPoint origin,
  required DateTime now,
  required int seed,
  Map<WeatherZone, ZoneForecast> forecasts = const {},
  Taste taste = Taste.none,
  NextStop? next,
  Iterable<DateTime> mealTimes = const [],
  int limit = 20,
}) {
  final random = math.Random(seed);
  final trips = tripsFrom(origin);
  final onward = next == null ? null : tripsFrom(next.point);
  final direct = next == null ? 0 : trips.quickTo(next.point).minutes;

  final scored = <_Candidate>[];
  for (final spot in spots) {
    final point = (lat: spot.lat, lng: spot.lng);
    final near = TransitNetwork.instance.stopsNear(point);
    final minutes = trips.quickTo(point, near: near).minutes;
    final fit = _fitOf(spot, now.add(Duration(minutes: minutes)), forecasts);
    if (fit.isClosed) continue;

    var cost = fit.penalty + _mealCost(spot.kind, fit.arrival, mealTimes);
    int? detour;
    if (next == null) {
      cost += minutes;
    } else {
      final rest = onward!.quickTo(point, near: near).minutes;
      detour = math.max(0, minutes + rest - direct);
      cost += (minutes + detour) / 2;
      final late = fit.departure
          .add(Duration(minutes: rest))
          .difference(next.arrival)
          .inMinutes;
      if (late > 0) cost += math.min(120, late);
    }
    if (_meetsSunset(spot, fit)) cost -= _sunsetMinutes;
    cost -= taste.minutesFor(spot.kind);
    cost += random.nextDouble() * _shuffleMinutes;
    scored.add(_Candidate(spot, point, cost, detour));
  }
  scored.sort((a, b) => a.cost.compareTo(b.cost));

  final home = forecasts[WeatherZone.of(origin)];
  return [
    for (final picked in _spread(scored.take(_candidates).toList(), limit))
      () {
        // 고른 곳만 타고 갈 버스까지 찾는다
        final travel = trips.to(picked.point).first;
        final fit = _fitOf(
            picked.spot, now.add(Duration(minutes: travel.minutes)), forecasts);
        return RankedSpot(
          spot: picked.spot,
          travel: travel,
          weather: fit.weather,
          reason: _reasonFor(
            picked,
            fit,
            travel,
            forecasts,
            badHere: home?.at(fit.arrival)?.condition.isBad ?? false,
            likes: taste.minutesFor(picked.spot.kind) >= 6,
          ),
        );
      }(),
  ];
}

class _Candidate {
  const _Candidate(this.spot, this.point, this.cost, this.detour);

  final Spot spot;
  final GeoPoint point;

  /// 이동 시간과 불편을 더한 값(분)
  final double cost;

  /// 들렀다 다음 일정으로 갈 때 바로 갈 때보다 더 걸리는 시간
  final int? detour;
}

VisitFit _fitOf(Spot spot, DateTime arrival,
        Map<WeatherZone, ZoneForecast> forecasts) =>
    VisitFit(
      point: (lat: spot.lat, lng: spot.lng),
      kind: spot.kind,
      isOutdoor: spot.isOutdoor,
      arrival: arrival,
      stayMinutes: estimateVisitMinutes(spot),
      hours: spot.hours,
      forecasts: forecasts,
    );

/// 방금 뽑은 곳들과 겹치는 만큼 미루며 하나씩 뽑는다.
List<_Candidate> _spread(List<_Candidate> pool, int limit) {
  final picked = <_Candidate>[];
  while (picked.length < limit && pool.isNotEmpty) {
    var best = 0;
    var bestCost = double.infinity;
    for (final (index, candidate) in pool.indexed) {
      // 뒤로 갈수록 비싸지기만 하므로 겹침이 없어도 못 이기면 그만 본다
      if (candidate.cost >= bestCost) break;
      final cost = candidate.cost + _overlap(candidate, picked);
      if (cost < bestCost) {
        best = index;
        bestCost = cost;
      }
    }
    picked.add(pool.removeAt(best));
  }
  return picked;
}

double _overlap(_Candidate candidate, List<_Candidate> picked) {
  final kind = candidate.spot.kind;
  var cost = 0.0;
  for (var back = 1; back <= 5 && back <= picked.length; back++) {
    final before = picked[picked.length - back];
    if (kind == before.spot.kind && kind != PlaceKind.other) cost += 30 / back;
    if (roadKm(candidate.point, before.point) < _sameAreaKm) cost += 12 / back;
    // 끼니는 관광지 둘에 하나꼴로만 섞는다
    if (back <= 2 && kind.isMeal && before.spot.kind.isMeal) cost += 80;
  }
  return cost;
}

/// 끼니때에서 벗어난 만큼 음식점과 카페를 미룬다. 끼니때면 음수라 앞당긴다.
double _mealCost(
    PlaceKind kind, DateTime arrival, Iterable<DateTime> mealTimes) {
  if (!kind.isMeal) return 0;
  final hour = arrival.hour + arrival.minute / 60;
  final double cost;
  if (kind == PlaceKind.cafe) {
    cost = hour >= 13.5 && hour < 17
        ? -5
        : hour >= 9.5 && hour < 20.5
            ? 10
            : 40;
  } else {
    cost = _isLunch(hour) || _isDinner(hour)
        ? -15
        : hour >= 10.5 && hour < 20.5
            ? 20
            : 40;
  }
  final alreadyEats = kind == PlaceKind.restaurant &&
      mealTimes.any((time) => time.difference(arrival).inMinutes.abs() < 120);
  return alreadyEats ? cost + 40 : cost;
}

bool _isLunch(double hour) => hour >= 11 && hour < 13.5;
bool _isDinner(double hour) => hour >= 17 && hour < 19.5;

bool _meetsSunset(Spot spot, VisitFit fit) {
  if (!spot.kind.seesSunset || spot.lng > _westLng) return false;
  if (fit.wetShare > 0) return false;
  final sunset = Daylight.on(fit.arrival).sunset;
  return !fit.arrival.isAfter(sunset.subtract(const Duration(minutes: 5))) &&
      !fit.departure.isBefore(sunset.subtract(const Duration(minutes: 30)));
}

SpotReason? _reasonFor(
  _Candidate candidate,
  VisitFit fit,
  Travel travel,
  Map<WeatherZone, ZoneForecast> forecasts, {
  required bool badHere,
  required bool likes,
}) {
  final spot = candidate.spot;
  final enjoyable = fit.wetShare == 0 && fit.darkShare == 0;
  if (_meetsSunset(spot, fit)) return SpotReason.sunset;
  if (spot.isOutdoor && enjoyable && fit.weather != null) {
    if (badHere) return SpotReason.clearThere;
    final forecast = forecasts[WeatherZone.of(candidate.point)];
    for (var hour = 1; hour <= 3; hour++) {
      final later = forecast?.at(fit.departure.add(Duration(hours: hour)));
      if (later?.condition.isBad ?? false) return SpotReason.beforeRain;
    }
  }
  if (!spot.isOutdoor &&
      !spot.kind.isMeal &&
      (fit.weather?.condition.isBad ?? false)) {
    return SpotReason.dryInside;
  }
  if (candidate.detour case final detour?
      when detour <= _onTheWayMinutes && travel.minutes > 5) {
    return SpotReason.onTheWay;
  }
  if (spot.kind == PlaceKind.restaurant) {
    final hour = fit.arrival.hour + fit.arrival.minute / 60;
    if (_isLunch(hour)) return SpotReason.lunch;
    if (_isDinner(hour)) return SpotReason.dinner;
  }
  if (spot.isOutdoor && spot.kind.needsDaylight && enjoyable) {
    final left = Daylight.on(fit.arrival).sunset.difference(fit.departure);
    if (left.inMinutes < 75) return SpotReason.beforeDark;
  }
  if (likes) return SpotReason.liked;
  if (travel.minutes <= 15) return SpotReason.nearby;
  return null;
}
