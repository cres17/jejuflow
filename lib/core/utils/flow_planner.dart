import 'dart:math' as math;

import '../models/forecast.dart';
import '../models/spot.dart';
import 'jeju_travel.dart';
import 'route_utils.dart';
import 'transit_network.dart';
import 'trip_finder.dart';

/// 비를 맞는 야외 한 곳은 이동 90분을 더하는 것과 같게 본다.
const _wetPenalty = 90;

/// 문을 닫았거나 곧 닫는 곳에 도착하면 이동 120분을 더하는 것과 같게 본다.
const _closedPenalty = 120;

/// 저녁 이 시각부터는 들를 곳을 더 권하지 않는다.
const _lastDetourHour = 20;

/// 문 닫기 이만큼 전에는 도착해야 들를 수 있다고 본다.
const _lastEntryMinutes = 30;

/// 순서를 바꾸라고 권할 만한 최소 이득
const _worthMinutes = 10;

/// 순서를 모두 비교해 보는 최대 개수. 7곳이면 5,040가지다.
const _exactLimit = 7;

/// 하루 일정을 어떤 순서로 돌 때 드는 이동과 만나는 날씨.
class FlowCost {
  const FlowCost({
    required this.travelMinutes,
    required this.km,
    required this.wetStops,
    required this.closedStops,
  });

  final int travelMinutes;
  final double km;

  /// 비나 강풍을 만나는 야외 장소 수
  final int wetStops;

  /// 문 닫은 때에 도착하는 장소 수
  final int closedStops;

  int get _score =>
      travelMinutes + wetStops * _wetPenalty + closedStops * _closedPenalty;
}

/// 지금 순서보다 나은 순서.
class FlowSuggestion {
  const FlowSuggestion({
    required this.ids,
    required this.current,
    required this.better,
  });

  /// 일정 id를 방문할 순서대로 놓은 것
  final List<String> ids;
  final FlowCost current;
  final FlowCost better;

  int get savedMinutes => current.travelMinutes - better.travelMinutes;
  int get avoidedWetStops => current.wetStops - better.wetStops;
  int get avoidedClosedStops => current.closedStops - better.closedStops;
}

/// [item]에 도착해 있는 동안의 날씨. 머무는 가운데까지 보고 더 나쁜 쪽을 고른다.
/// 위치를 모르거나 예보가 없는 날이면 null이다.
HourForecast? weatherDuring(
  DayPlanItem item,
  Map<WeatherZone, ZoneForecast> forecasts,
) {
  final point = item.point;
  if (point == null) return null;
  return _worstWeather(
      forecasts[WeatherZone.of(point)], item.arrival, item.stayMinutes);
}

HourForecast? _worstWeather(
    ZoneForecast? forecast, DateTime arrival, int stayMinutes) {
  final first = forecast?.at(arrival);
  final later = forecast?.at(arrival.add(Duration(minutes: stayMinutes ~/ 2)));
  if (first == null || later == null) return first ?? later;
  return later.condition.isBad && !first.condition.isBad ? later : first;
}

/// 하루 일정에서 장소의 순서만 바꿔 이동이 짧고 비를 덜 맞는 순서를 찾는다.
///
/// 방문 시각은 그대로 둔다. 이미 도착할 시각이 지난 곳과, 시각을 정해 둔 음식점·카페는
/// 옮기지 않는다. 권할 만큼 나아지지 않거나 위치를 모르는 장소가 있으면 null이다.
FlowSuggestion? suggestFlow(
  List<DayPlanItem> plan, {
  Map<WeatherZone, ZoneForecast> forecasts = const {},
  TripChoices choices = const {},
  DateTime? now,
}) {
  if (plan.any((item) => item.point == null)) return null;
  final free = [
    for (final (index, item) in plan.indexed)
      if (!(now != null && item.arrival.isBefore(now)) &&
          !(item.route.isMeal && hasVisitTime(item.route)))
        index,
  ];
  if (free.length < 2) return null;

  final evaluate = _Evaluator(plan, forecasts, choices).cost;
  final current = List.generate(plan.length, (index) => index);
  final currentCost = evaluate(current);
  var best = current;
  var bestCost = currentCost;
  bool keep(List<int> order) {
    final cost = evaluate(order);
    if (cost._score >= bestCost._score) return false;
    best = [...order];
    bestCost = cost;
    return true;
  }

  if (free.length <= _exactLimit) {
    _permute(free, (moved) {
      final order = [...current];
      for (final (i, index) in free.indexed) {
        order[index] = moved[i];
      }
      keep(order);
    });
  } else {
    // 한 곳씩 다른 자리로 옮겨 보며 더 나아지지 않을 때까지 되풀이한다
    var improved = true;
    while (improved) {
      improved = false;
      final from = best;
      for (final a in free) {
        for (final b in free) {
          if (a == b) continue;
          final places = [for (final index in free) from[index]];
          places.insert(free.indexOf(b), places.removeAt(free.indexOf(a)));
          final order = [...from];
          for (final (i, index) in free.indexed) {
            order[index] = places[i];
          }
          if (keep(order)) improved = true;
        }
      }
    }
  }
  if (currentCost._score - bestCost._score < _worthMinutes) return null;
  return FlowSuggestion(
    ids: [for (final index in best) plan[index].route.id],
    current: currentCost,
    better: bestCost,
  );
}

void _permute(List<int> items, void Function(List<int>) visit) {
  final order = [...items];
  void step(int depth) {
    if (depth == order.length) return visit(order);
    for (var i = depth; i < order.length; i++) {
      final picked = order.removeAt(i);
      order.insert(depth, picked);
      step(depth + 1);
      order.insert(i, order.removeAt(depth));
    }
  }

  step(0);
}

/// 순서마다 도착 시각을 다시 계산한다. 이동과 날씨는 한 번 구한 값을 다시 쓴다.
class _Evaluator {
  _Evaluator(this.plan, this.forecasts, TripChoices choices)
      : _slots = [for (final item in plan) visitTimeOf(item.route)],
        _travel = [
          for (final from in plan)
            [
              for (final to in plan)
                chosenTrip(from.point!, to.point!, choices),
            ],
        ],
        _zones = [for (final item in plan) WeatherZone.of(item.point!)];

  final List<DayPlanItem> plan;
  final Map<WeatherZone, ZoneForecast> forecasts;
  final List<DateTime> _slots;
  final List<List<Travel>> _travel;
  final List<WeatherZone> _zones;
  final _wet = <(int, int), bool>{};

  FlowCost cost(List<int> order) {
    var minutes = 0;
    var km = 0.0;
    var wet = 0;
    var closed = 0;
    DateTime? departure;
    for (final (position, stop) in order.indexed) {
      var arrival = _slots[position];
      if (position > 0) {
        final travel = _travel[order[position - 1]][stop];
        minutes += travel.minutes;
        km += travel.km;
        final earliest = departure!.add(Duration(minutes: travel.minutes));
        if (earliest.isAfter(arrival)) arrival = earliest;
      }
      if (_isWet(stop, arrival)) wet++;
      if (!isOpenAt(plan[stop].spot?.hours, arrival)) closed++;
      departure = arrival.add(Duration(minutes: plan[stop].stayMinutes));
    }
    return FlowCost(
      travelMinutes: minutes,
      km: km,
      wetStops: wet,
      closedStops: closed,
    );
  }

  bool _isWet(int stop, DateTime arrival) {
    if (plan[stop].isOutdoor != true) return false;
    final slot = arrival.millisecondsSinceEpoch ~/ (30 * 60 * 1000);
    return _wet[(stop, slot)] ??= _worstWeather(
          forecasts[_zones[stop]],
          arrival,
          plan[stop].stayMinutes,
        )?.condition.isBad ??
        false;
  }
}

/// [hours]가 '09:00-18:00' 꼴이고 그 밖의 시각에 도착할 때만 false다.
bool isOpenAt(String? hours, DateTime arrival) {
  final match =
      RegExp(r'^(\d{2}):(\d{2})-(\d{2}):(\d{2})$').firstMatch(hours ?? '');
  if (match == null) return true;
  int at(int group) => int.parse(match.group(group)!);
  final minute = arrival.hour * 60 + arrival.minute;
  return minute >= at(1) * 60 + at(2) &&
      minute <= at(3) * 60 + at(4) - _lastEntryMinutes;
}

/// 도착할 때의 날씨와 가는 길을 함께 본 추천 장소.
class RankedSpot {
  const RankedSpot({
    required this.spot,
    required this.travel,
    required this.weather,
  });

  final Spot spot;

  /// 출발하는 곳에서 가는 길. 일정에 끼워 넣을 때는 앞 장소에서 가는 길이다.
  final Travel travel;

  /// 도착할 때의 날씨. 예보가 없으면 null이다.
  final HourForecast? weather;
}

/// [origin]에서 지금 나서면 갈 만한 곳을 고른다.
///
/// 이동 시간이 짧은 곳이 앞서지만, 도착할 때 비가 오는 야외는 뒤로 밀린다. 그래서 지금 있는
/// 곳에 비가 와도 산 너머가 맑으면 그쪽 야외가 올라온다. [seed]로 비슷한 곳의 순서를 섞어
/// 새로 고칠 때마다 다른 곳이 나온다. 관광지 둘에 음식점이나 카페 하나를 섞는다.
List<RankedSpot> rankSpots(
  Iterable<Spot> spots, {
  required GeoPoint origin,
  required DateTime now,
  required int seed,
  Map<WeatherZone, ZoneForecast> forecasts = const {},
  int limit = 20,
}) {
  final random = math.Random(seed);
  final trips = tripsFrom(origin);
  final scored = <(double, Spot)>[];
  for (final spot in spots) {
    final point = (lat: spot.lat, lng: spot.lng);
    final minutes = trips.quickTo(point).minutes;
    final arrival = now.add(Duration(minutes: minutes));
    if (!isOpenAt(spot.hours, arrival)) continue;
    final weather = forecasts[WeatherZone.of(point)]?.at(arrival);
    final wet = spot.isOutdoor && (weather?.condition.isBad ?? false);
    scored.add((
      minutes + (wet ? _wetPenalty : 0) + random.nextDouble() * 25,
      spot,
    ));
  }
  scored.sort((a, b) => a.$1.compareTo(b.$1));
  final sights = [
    for (final (_, spot) in scored)
      if (!spot.isMeal) spot,
  ].iterator;
  final meals = [
    for (final (_, spot) in scored)
      if (spot.isMeal) spot,
  ].iterator;
  final picked = <Spot>[];
  while (picked.length < limit) {
    final mealTurn = picked.length % 3 == 2;
    if (mealTurn && meals.moveNext()) {
      picked.add(meals.current);
    } else if (sights.moveNext()) {
      picked.add(sights.current);
    } else if (meals.moveNext()) {
      picked.add(meals.current);
    } else {
      break;
    }
  }
  return [
    for (final spot in picked) _rankedFrom(trips, spot, now, forecasts),
  ];
}

/// 고른 곳만 타고 갈 버스까지 찾는다.
RankedSpot _rankedFrom(TripSearch trips, Spot spot, DateTime leaving,
    Map<WeatherZone, ZoneForecast> forecasts) {
  final point = (lat: spot.lat, lng: spot.lng);
  final travel = trips.to(point).first;
  return RankedSpot(
    spot: spot,
    travel: travel,
    weather: forecasts[WeatherZone.of(point)]
        ?.at(leaving.add(Duration(minutes: travel.minutes))),
  );
}

/// 일정 사이에 들를 만한 곳.
class DetourSpot {
  const DetourSpot({
    required this.ranked,
    required this.afterIndex,
    required this.extraMinutes,
    required this.arrival,
    required this.isClosed,
  });

  final RankedSpot ranked;

  /// 이 순번의 장소 다음에 들른다.
  final int afterIndex;

  /// 바로 갈 때보다 이동이 늘어나는 시간
  final int extraMinutes;
  final DateTime arrival;

  /// 도착할 때 문을 닫았거나 곧 닫는지
  final bool isClosed;

  /// 야외인데 도착할 때 날씨가 나쁜지
  bool get isWet =>
      ranked.spot.isOutdoor && (ranked.weather?.condition.isBad ?? false);
}

/// 하루 동선에서 거의 벗어나지 않고 들를 수 있는 곳을 돌아가는 시간이 짧은 순서로 고른다.
///
/// 도착할 때 비가 오는 야외와 문 닫은 곳은 뺀다. [anySpot]이면 멀거나 날씨가 나쁜 곳도 모두
/// 넣는다. 직접 찾는 장소가 목록에서 사라지지 않게 하는 데 쓴다. [only]를 주면 그 순번의
/// 장소 다음만 본다.
List<DetourSpot> findDetours(
  List<DayPlanItem> plan,
  Iterable<Spot> spots, {
  Map<WeatherZone, ZoneForecast> forecasts = const {},
  DateTime? now,
  int maxExtraMinutes = 40,
  int limit = 8,
  bool anySpot = false,
  int? only,
}) {
  final slots = <_DetourSlot>[
    for (final (index, item) in plan.indexed)
      if (item.point case final from?
          when (only == null || only == index) &&
              !(now != null && item.departure.isBefore(now)))
        _DetourSlot(
          index,
          item,
          tripsFrom(from),
          index + 1 < plan.length ? plan[index + 1] : null,
        ),
  ];
  final planned = {for (final item in plan) item.route.spotId};
  final found = <(int, _DetourSlot, Spot)>[];
  for (final spot in spots) {
    if (planned.contains(spot.id)) continue;
    final point = (lat: spot.lat, lng: spot.lng);
    final near = TransitNetwork.instance.stopsNear(point);
    (int, _DetourSlot, Spot)? best;
    for (final slot in slots) {
      final there = slot.from.quickTo(point, near: near).minutes;
      final extra = there + slot.quickOnward(point, near);
      if ((!anySpot && extra > maxExtraMinutes) ||
          (best != null && extra >= best.$1)) {
        continue;
      }
      final arrival = slot.item.departure.add(Duration(minutes: there));
      if (arrival.day != slot.item.arrival.day) continue;
      if (!anySpot) {
        if (arrival.hour >= _lastDetourHour || !isOpenAt(spot.hours, arrival)) {
          continue;
        }
        final weather = forecasts[WeatherZone.of(point)]?.at(arrival);
        if (spot.isOutdoor && (weather?.condition.isBad ?? false)) continue;
      }
      best = (extra, slot, spot);
    }
    if (best != null) found.add(best);
  }
  found.sort((a, b) => a.$1.compareTo(b.$1));
  // 가까운 음식점만 줄줄이 나오지 않게 절반까지만 넣는다
  final picked = <DetourSpot>[];
  var meals = 0;
  for (final (_, slot, spot) in found) {
    if (picked.length == limit) break;
    if (!anySpot && spot.isMeal && ++meals > limit ~/ 2) continue;
    picked.add(slot.detour(spot, forecasts));
  }
  return picked..sort((a, b) => a.extraMinutes.compareTo(b.extraMinutes));
}

/// 들를 곳을 끼워 넣을 자리. 한 장소와 그다음 장소 사이다.
class _DetourSlot {
  _DetourSlot(this.index, this.item, this.from, this.next)
      : _back = switch (next?.point) {
          null => null,
          final point => tripsFrom(point),
        };

  final int index;
  final DayPlanItem item;
  final TripSearch from;
  final DayPlanItem? next;

  /// 다음 장소에서 찾은 길. 돌아오는 버스도 같은 길을 다닌다고 보고 거꾸로 쓴다.
  final TripSearch? _back;
  late final _direct =
      _back == null ? 0 : from.quickTo(next!.point!).minutes;

  /// [point]에 들렀다 다음 장소로 갈 때 바로 갈 때보다 더 걸리는 시간
  int quickOnward(GeoPoint point, List<NearbyStop> near) =>
      _back == null ? 0 : _back.quickTo(point, near: near).minutes - _direct;

  DetourSpot detour(Spot spot, Map<WeatherZone, ZoneForecast> forecasts) {
    final ranked = _rankedFrom(from, spot, item.departure, forecasts);
    final arrival =
        item.departure.add(Duration(minutes: ranked.travel.minutes));
    final onward = switch (next?.point) {
      null => 0,
      final point =>
        findTrips((lat: spot.lat, lng: spot.lng), point).first.minutes -
            next!.travel!.minutes,
    };
    return DetourSpot(
      ranked: ranked,
      afterIndex: index,
      extraMinutes: math.max(0, ranked.travel.minutes + onward),
      arrival: arrival,
      isClosed: !isOpenAt(spot.hours, arrival),
    );
  }
}
