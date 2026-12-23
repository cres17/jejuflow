import 'dart:math' as math;
import 'dart:typed_data';

import '../models/trip.dart';
import 'jeju_travel.dart';
import 'transit_network.dart';

/// 버스를 타는 최대 횟수
const _maxRides = 3;

/// 한 번 갈아타는 번거로움을 걸리는 시간에 더해 비교한다.
const _transferCost = 6.0;

/// 직선거리 1km를 걷는 시간(분). 길이 굽은 만큼 1.25배를 시속 4km로 걷는다.
const _walkMinutesPerKm = 18.7;
const _walkWinding = 1.25;

const _unreached = double.infinity;

/// 두 곳 사이에서 고른 방법의 순번. 고르지 않았으면 첫 번째를 쓴다.
typedef TripChoices = Map<(GeoPoint, GeoPoint), int>;

final _searches = <GeoPoint, TripSearch>{};

/// [origin]에서 출발하는 길 찾기. 최근에 찾은 출발지는 다시 계산하지 않는다.
TripSearch tripsFrom(GeoPoint origin) {
  final search = _searches.remove(origin) ??
      TripSearch(TransitNetwork.instance, origin);
  _searches[origin] = search;
  if (_searches.length > 40) _searches.remove(_searches.keys.first);
  return search;
}

/// [from]에서 [to]까지 가는 방법. 가장 편한 것이 먼저 오고, 비교할 만한 다른 방법이 뒤따른다.
List<Trip> findTrips(GeoPoint from, GeoPoint to) => tripsFrom(from).to(to);

/// [choices]에서 고른 방법. 고르지 않았으면 가장 편한 방법이다.
Trip chosenTrip(GeoPoint from, GeoPoint to, [TripChoices choices = const {}]) {
  final trips = findTrips(from, to);
  return trips[math.min(choices[(from, to)] ?? 0, trips.length - 1)];
}

/// 한 곳에서 모든 정류장까지 가는 길을 한 번에 구한다.
///
/// 버스를 한 번 탈 때마다 한 바퀴씩 모든 노선을 훑고, 정류장마다 가장 편한 길만 남긴다
/// (RAPTOR). 도착지마다 다시 찾지 않으므로 장소가 수천 곳이어도 빠르게 견줄 수 있다.
/// 편한 정도는 걸리는 시간에 갈아타기와 먼 걷기의 번거로움을 더해 잰다.
class TripSearch {
  TripSearch(this.network, this.origin) {
    final best = Float64List(network.stops.length)
      ..fillRange(0, network.stops.length, _unreached);
    final start = _Round(network.stops.length);
    for (final (:stop, :km) in network.stopsNear(origin)) {
      start.cost[stop] = best[stop] = _walkCost(km);
      start.minutes[stop] = km * _walkMinutesPerKm;
      start.km[stop] = km * _walkWinding;
    }
    _rounds.add(start);
    for (var ride = 1; ride <= _maxRides; ride++) {
      _rounds.add(_ride(_rounds.last, best, isTransfer: ride > 1));
    }
  }

  final TransitNetwork network;
  final GeoPoint origin;

  /// 버스를 탄 횟수마다 정류장에 닿는 길. 첫 바퀴는 걸어서 닿는 정류장이다.
  final _rounds = <_Round>[];
  final _found = <GeoPoint, List<Trip>>{};

  _Round _ride(_Round last, Float64List best, {required bool isTransfer}) {
    final round = _Round(network.stops.length);
    final reached = <int>[];
    for (final (index, line) in network.patterns.indexed) {
      final wait = line.waitMinutes;
      var board = -1;
      var boardCost = _unreached;
      for (final (at, stop) in line.stops.indexed) {
        final riding =
            board < 0 ? _unreached : line.minutesTo[at] - line.minutesTo[board];
        if (boardCost + riding < best[stop] - 0.01) {
          if (round.cost[stop] == _unreached) reached.add(stop);
          final from = line.stops[board];
          best[stop] = round.cost[stop] = boardCost + riding;
          round.minutes[stop] = last.minutes[from] + wait + riding;
          round.km[stop] = last.km[from] + line.kmTo[at] - line.kmTo[board];
          round
            ..pattern[stop] = index
            ..board[stop] = board
            ..alight[stop] = at;
        }
        if (last.cost[stop] == _unreached) continue;
        final cost = last.cost[stop] + wait + (isTransfer ? _transferCost : 0);
        if (cost < boardCost + riding || board < 0) {
          board = at;
          boardCost = cost;
        }
      }
    }
    // 내린 곳에서 가까운 다른 정류장까지 걸어 본다
    for (final stop in reached) {
      if (round.walkedFrom[stop] >= 0) continue;
      for (final (stop: next, :km) in network.transfers[stop]) {
        final cost = round.cost[stop] + _walkCost(km) + 0.5;
        if (cost >= best[next] - 0.01) continue;
        best[next] = round.cost[next] = cost;
        round.minutes[next] = round.minutes[stop] + km * _walkMinutesPerKm;
        round.km[next] = round.km[stop] + km * _walkWinding;
        round.walkedFrom[next] = stop;
      }
    }
    return round;
  }

  /// [destination]까지 걸리는 시간만 빠르게 구한다. 많은 장소를 견줄 때 쓴다.
  ///
  /// 걸음과 버스의 시간을 단계마다 올리지 않아 [to]보다 몇 분 짧을 수 있다.
  Travel quickTo(GeoPoint destination, {List<NearbyStop>? near}) {
    final straight = straightKm(origin, destination);
    final walk = _walkOnly(straight);
    if (straight <= _alwaysWalkKm) return walk;
    var cost = _walkCost(straight);
    Travel? best;
    var fastest = walk.minutes;
    final exits = near ?? network.stopsNear(destination);
    for (final round in _rounds.skip(1)) {
      final exit = _bestExit(round, exits);
      if (exit == null) continue;
      final minutes =
          (round.minutes[exit.stop] + exit.km * _walkMinutesPerKm).ceil();
      fastest = math.min(fastest, minutes);
      if (exit.cost >= cost) continue;
      cost = exit.cost;
      best = Travel(
        km: round.km[exit.stop] + exit.km * _walkWinding,
        minutes: minutes,
        onFoot: false,
      );
    }
    if (_prefersWalk(walk.minutes, fastest)) return walk;
    if (best == null && walk.minutes > _longestWalk) {
      return estimateTravel(origin, destination);
    }
    return best ?? walk;
  }

  /// [destination]까지 가는 방법을 편한 순서로 고른다.
  List<Trip> to(GeoPoint destination) =>
      _found[destination] ??= _tripsTo(destination);

  List<Trip> _tripsTo(GeoPoint destination) {
    final straight = straightKm(origin, destination);
    final onFoot = Trip([_walk(origin, destination)]);
    if (straight <= _alwaysWalkKm) return [onFoot];
    final exits = network.stopsNear(destination);
    final byBus = <(double, Trip)>[
      for (var rides = 1; rides < _rounds.length; rides++)
        if (_bestExit(_rounds[rides], exits) case final exit?)
          (exit.cost, _trace(destination, rides, exit.stop)),
    ];
    if (byBus.isEmpty && onFoot.minutes > _longestWalk) {
      return [
        Trip.rough(estimateTravel(origin, destination),
            roadPath(origin, destination)),
      ];
    }
    final fastest = byBus.fold(
        onFoot.minutes, (least, trip) => math.min(least, trip.$2.minutes));
    final ranked = [
      (_prefersWalk(onFoot.minutes, fastest) ? 0.0 : _walkCost(straight), onFoot),
      ...byBus,
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final best = ranked.first.$2;
    return [
      best,
      for (final (_, trip) in ranked.skip(1))
        if (_isWorthShowing(trip, best)) trip,
    ].take(3).toList();
  }

  /// 도착지에서 [stop]까지 거꾸로 짚어 가며 단계를 만든다.
  Trip _trace(GeoPoint destination, int rides, int stop) {
    final steps = <TripStep>[_walk(network.stops[stop].point, destination)];
    for (var ride = rides; ride > 0; ride--) {
      final round = _rounds[ride];
      while (round.walkedFrom[stop] >= 0) {
        final from = round.walkedFrom[stop];
        steps.add(_walk(network.stops[from].point, network.stops[stop].point));
        stop = from;
      }
      final line = network.patterns[round.pattern[stop]];
      final step = _busStep(line, round.board[stop], round.alight[stop]);
      steps.add(step);
      stop = line.stops[round.board[stop]];
    }
    steps.add(_walk(origin, network.stops[stop].point));
    return Trip(_joinWalks(steps.reversed));
  }

  BusStep _busStep(BusPattern line, int board, int alight) {
    final from = line.stops[board];
    final to = line.stops[alight];
    final riding = line.minutesTo[alight] - line.minutesTo[board];
    return BusStep(
      minutes: math.max(1, riding.round()),
      km: line.kmTo[alight] - line.kmTo[board],
      path: [for (var i = board; i < alight; i++) ...line.shapes[i]],
      lines: {
        line.number,
        for (final other in network.patterns)
          if (_ridingMinutes(other, from, to) case final minutes?
              when (minutes - riding).abs() < 9)
            other.number,
      }.toList(),
      kind: line.kind,
      headsign: line.headsign,
      board: network.stops[from],
      alight: network.stops[to],
      between: [
        for (var i = board + 1; i < alight; i++) network.stops[line.stops[i]],
      ],
      waitMinutes: line.waitMinutes.round(),
    );
  }

  static double? _ridingMinutes(BusPattern line, int from, int to) {
    final board = line.stops.indexOf(from);
    final alight = line.stops.lastIndexOf(to);
    return board < 0 || alight <= board
        ? null
        : line.minutesTo[alight] - line.minutesTo[board];
  }
}

/// 이보다 가까우면 버스를 찾지 않는다.
const _alwaysWalkKm = 0.5;

/// 버스가 없을 때 걸어가라고 할 만한 시간. 넘으면 도로 거리로 어림한다.
const _longestWalk = 60;

double _walkCost(double km) {
  final minutes = km * _walkMinutesPerKm;
  return minutes * 1.2 + math.max(0, minutes - 12) * 1.3;
}

/// 버스를 타도 거의 빨라지지 않으면 걷는다.
bool _prefersWalk(int walk, int fastest) => walk <= 40 && walk <= fastest + 3;

/// 더 빠르거나, 덜 갈아타거나, 덜 걷는 방법만 함께 보여 준다.
bool _isWorthShowing(Trip trip, Trip best) {
  final slower = trip.minutes - best.minutes;
  if (slower < -2) return true;
  if (trip.onFoot) return trip.minutes <= 30 && slower < 12;
  return (trip.rides.length < best.rides.length && slower < 35) ||
      (trip.walkMinutes <= best.walkMinutes - 6 && slower < 25);
}

({int stop, double km, double cost})? _bestExit(
    _Round round, List<NearbyStop> exits) {
  ({int stop, double km, double cost})? best;
  for (final (:stop, :km) in exits) {
    final cost = round.cost[stop] + _walkCost(km);
    if (cost < (best?.cost ?? _unreached)) best = (stop: stop, km: km, cost: cost);
  }
  return best;
}

Travel _walkOnly(double straight) => Travel(
      km: straight * _walkWinding,
      minutes: (straight * _walkMinutesPerKm).ceil(),
      onFoot: true,
    );

WalkStep _walk(GeoPoint from, GeoPoint to) {
  final Travel(:km, :minutes) = _walkOnly(straightKm(from, to));
  return WalkStep(minutes: minutes, km: km, path: [from, to]);
}

/// 갈아타러 걷는 길과 도착지까지 걷는 길이 이어지면 하나로 합친다.
List<TripStep> _joinWalks(Iterable<TripStep> steps) {
  final joined = <TripStep>[];
  for (final step in steps) {
    if (joined.lastOrNull case final WalkStep last when step is WalkStep) {
      joined.last = _walk(last.path.first, step.path.last);
    } else {
      joined.add(step);
    }
  }
  return [
    for (final step in joined)
      if (step is! WalkStep || step.minutes > 0) step,
  ];
}

/// 버스를 한 번 더 탔을 때 정류장마다 가장 편한 길.
class _Round {
  _Round(int stops)
      : cost = Float64List(stops)..fillRange(0, stops, _unreached),
        minutes = Float64List(stops),
        km = Float64List(stops),
        pattern = Int32List(stops),
        board = Int32List(stops),
        alight = Int32List(stops),
        walkedFrom = Int32List(stops)..fillRange(0, stops, -1);

  final Float64List cost;
  final Float64List minutes;
  final Float64List km;

  /// 타고 온 노선과, 그 노선에서 타고 내린 순번
  final Int32List pattern;
  final Int32List board;
  final Int32List alight;

  /// 버스에서 내려 걸어왔으면 내린 정류장, 아니면 -1
  final Int32List walkedFrom;
}
