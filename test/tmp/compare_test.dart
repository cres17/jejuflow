import 'dart:math' as math;
import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/constants/jeju_bus_data.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/recommender.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/core/utils/transit_network.dart';
import 'package:jejuflow/core/utils/trip_finder.dart';
import 'package:jejuflow/core/utils/visit_fit.dart';
import '../support/forecast_fixture.dart';

List<RankedSpot> legacyRank(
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
      minutes + (wet ? 90 : 0) + random.nextDouble() * 25,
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
    for (final spot in picked) _from(trips, spot, now, forecasts),
  ];
}


RankedSpot _from(TripSearch trips, Spot spot, DateTime leaving, Map<WeatherZone, ZoneForecast> forecasts) {
  final point = (lat: spot.lat, lng: spot.lng);
  final travel = trips.to(point).first;
  return RankedSpot(spot: spot, travel: travel, weather: forecasts[WeatherZone.of(point)]?.at(leaving.add(Duration(minutes: travel.minutes))));
}

const share = [(PlaceKind.coast, 9), (PlaceKind.beach, 4), (PlaceKind.peak, 9), (PlaceKind.forest, 7), (PlaceKind.garden, 5), (PlaceKind.museum, 8), (PlaceKind.themePark, 6), (PlaceKind.history, 4), (PlaceKind.water, 2), (PlaceKind.cave, 1), (PlaceKind.restaurant, 28), (PlaceKind.cafe, 17)];

void main() {
  test('compare', () {
    final r = math.Random(7);
    final stops = TransitNetwork.instance.stops;
    final bag = [for (final (kind, n) in share) for (var i = 0; i < n; i++) kind];
    final spots = [
      for (var i = 0; i < 1200; i++)
        () {
          final kind = bag[r.nextInt(bag.length)];
          final stop = stops[r.nextInt(stops.length)];
          return Spot(id: 's$i', nameEn: 's$i', emoji: '', sub: '', category: kind.isMeal || kind == PlaceKind.museum || kind == PlaceKind.cave ? SpotCategory.indoor : SpotCategory.outdoor, region: SpotRegion.jejuCity, nearestStop: '', stopId: '', busRoutes: const [], bgColor: Colors.white, accentColor: Colors.black, fee: 0, hours: 'Check before visit', tags: ['api', if (kind.isMeal) kind.name else 'tourism'], altSpotId: null, contentId: '', lat: stop.point.lat + (r.nextDouble() - .5) * .012, lng: stop.point.lng + (r.nextDouble() - .5) * .012, kind: kind);
        }(),
    ];
    const origins = {'terminal': (lat: 33.4996, lng: 126.5147), 'hallim': (lat: 33.4110, lng: 126.2690), 'seongsan': (lat: 33.4580, lng: 126.9320), 'seogwipo': (lat: 33.2530, lng: 126.5600), 'jungmun': (lat: 33.2520, lng: 126.4120)};
    final watch = [Stopwatch(), Stopwatch()];
    final sums = [List<double>.filled(12, 0), List<double>.filled(12, 0)]; final byHour = <(int, int), List<int>>{};
    var runs = 0;
    final reasons = <SpotReason?, int>{};
    for (final day in [DateTime(2026, 12, 24), DateTime(2026, 6, 21)]) {
      final weathers = <Map<WeatherZone, ZoneForecast>>[
        {for (final z in WeatherZone.values) z: rainyHours(day, from: 0, until: 0)},
        {for (final z in WeatherZone.values) z: rainyHours(day, from: 0, until: z == WeatherZone.north || z == WeatherZone.east ? 24 : 0)},
        {for (final z in WeatherZone.values) z: rainyHours(day, from: 13, until: 19)},
      ];
      for (final origin in origins.values) {
        for (var hour = 8; hour <= 20; hour += 2) {
          for (final weather in weathers) {
            runs++;
            final now = day.add(Duration(hours: hour));
            for (final (which, rank) in [legacyRank, rankSpots].indexed) {
              watch[which].start();
              final top = which == 0
                  ? legacyRank(spots, origin: origin, now: now, seed: runs, forecasts: weather, limit: 60)
                  : rankSpots(spots, origin: origin, now: now, seed: runs, forecasts: weather, limit: 60);
              watch[which].stop();
              final six = top.take(6).toList();
              final s = sums[which];
              for (final item in six) {
                final spot = item.spot;
                final fit = VisitFit(point: (lat: spot.lat, lng: spot.lng), kind: spot.kind, isOutdoor: spot.isOutdoor, arrival: now.add(Duration(minutes: item.travel.minutes)), stayMinutes: estimateVisitMinutes(spot), hours: spot.hours, forecasts: weather);
                if (fit.darkShare >= .5) s[0]++;
                if (fit.wetShare > 0) s[1]++;
                if (fit.cutShare >= .5) s[2]++;
                final h = fit.arrival.hour + fit.arrival.minute / 60;
                final meal = (h >= 11 && h < 13.5) || (h >= 17 && h < 19.5);
                if (spot.kind == PlaceKind.restaurant && !meal) s[3]++;
                s[4] += item.travel.minutes;
                if (which == 1) reasons[item.reason] = (reasons[item.reason] ?? 0) + 1;
                final bad = fit.darkShare >= .5 || fit.wetShare > 0 || fit.cutShare >= .5; if (bad) s[9]++; final h2 = byHour.putIfAbsent((which, hour), () => [0, 0]); h2[1]++; if (bad) h2[0]++;
              }
              s[5] += {for (final item in six) item.spot.kind}.length;
              final areas = <GeoPoint>[];
              for (final item in six) {
                final p = (lat: item.spot.lat, lng: item.spot.lng);
                if (areas.every((a) => roadKm(a, p) >= 2.5)) areas.add(p);
              }
              s[6] += areas.length;
              final h0 = now.hour;
              if (h0 == 12 || h0 == 18) { s[7]++; if (six.take(3).any((i) => i.spot.kind == PlaceKind.restaurant)) s[8]++; }
            }
          }
        }
      }
    }
    for (final (i, name) in ['OLD', 'NEW'].indexed) {
      final s = sums[i]; final n = runs * 6;
      String p(double v) => (100 * v / n).toStringAsFixed(1);
      print('$name runs=$runs dark=${p(s[0])}% wet=${p(s[1])}% shut=${p(s[2])}% any=${p(s[9])}% offmeal=${p(s[3])}% travel=${(s[4] / n).toStringAsFixed(1)} kinds=${(s[5] / runs).toStringAsFixed(2)} areas=${(s[6] / runs).toStringAsFixed(2)} mealtimeHas=${(100 * s[8] / s[7]).toStringAsFixed(0)}% ms=${(watch[i].elapsedMilliseconds / runs).toStringAsFixed(1)}');
    }
    print('REASONS $reasons'); print('HOURS ${byHour.map((k, v) => MapEntry(k, (100 * v[0] / v[1]).round()))}');
  }, timeout: const Timeout(Duration(minutes: 15)));
}
