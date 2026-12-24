import 'dart:math' as math;

import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/recommender.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/core/utils/transit_network.dart';
import 'package:jejuflow/core/utils/visit_fit.dart';

import '../../support/forecast_fixture.dart';

/// 여러 곳, 여러 시각, 여러 날씨에서 추천한 앞쪽 여섯 장을 함께 본다.
///
/// 장소는 실제 정류장 둘레에 종류를 섞어 지어낸 것이다. 가중치를 고칠 때 한쪽을 고치다 다른
/// 쪽이 나빠지는 것을 알아채려고 둔다.
void main() {
  const mix = {
    PlaceKind.coast: 9,
    PlaceKind.beach: 4,
    PlaceKind.peak: 9,
    PlaceKind.forest: 7,
    PlaceKind.garden: 5,
    PlaceKind.museum: 8,
    PlaceKind.themePark: 6,
    PlaceKind.history: 4,
    PlaceKind.water: 2,
    PlaceKind.cave: 1,
    PlaceKind.restaurant: 28,
    PlaceKind.cafe: 17,
  };
  const origins = [
    (lat: 33.4996, lng: 126.5147),
    (lat: 33.4110, lng: 126.2690),
    (lat: 33.4580, lng: 126.9320),
    (lat: 33.2530, lng: 126.5600),
    (lat: 33.2520, lng: 126.4120),
  ];

  List<Spot> places() {
    final random = math.Random(7);
    final stops = TransitNetwork.instance.stops;
    final kinds = [
      for (final MapEntry(:key, :value) in mix.entries)
        for (var i = 0; i < value; i++) key,
    ];
    return List.generate(1200, (i) {
      final kind = kinds[random.nextInt(kinds.length)];
      final near = stops[random.nextInt(stops.length)].point;
      return Spot(
        id: 'spot-$i',
        nameEn: 'spot-$i',
        emoji: '',
        sub: '',
        category: kind.isMeal ||
                kind == PlaceKind.museum ||
                kind == PlaceKind.cave
            ? SpotCategory.indoor
            : SpotCategory.outdoor,
        region: SpotRegion.jejuCity,
        nearestStop: '',
        stopId: '',
        busRoutes: const [],
        bgColor: Colors.white,
        accentColor: Colors.black,
        fee: 0,
        hours: 'Check before visit',
        tags: [if (kind.isMeal) kind.name],
        altSpotId: null,
        contentId: '',
        lat: near.lat + (random.nextDouble() - 0.5) * 0.012,
        lng: near.lng + (random.nextDouble() - 0.5) * 0.012,
        kind: kind,
      );
    });
  }

  test('겨울과 여름, 맑은 날과 비 오는 날에 갈 만한 곳을 고루 권한다', () {
    final spots = places();
    var cards = 0, spoiled = 0, offMeals = 0, minutes = 0;
    var runs = 0, kinds = 0, mealTimes = 0, mealsOffered = 0;
    for (final day in [DateTime(2026, 12, 24), DateTime(2026, 6, 21)]) {
      ZoneForecast rain(int from, int until) =>
          rainyHours(day, from: from, until: until);
      final weathers = [
        for (final (north, others) in [
          (rain(0, 0), rain(0, 0)),
          (rain(0, 24), rain(0, 0)),
          (rain(13, 19), rain(13, 19)),
        ])
          {
            for (final zone in WeatherZone.values)
              zone: zone == WeatherZone.north || zone == WeatherZone.east
                  ? north
                  : others,
          },
      ];
      for (final origin in origins) {
        // 여덟 시가 넘으면 밤에 여는 곳이 거의 없어 따로 재지 않는다
        for (var hour = 8; hour <= 18; hour += 2) {
          for (final forecasts in weathers) {
            final now = day.add(Duration(hours: hour));
            final top = rankSpots(
              spots,
              origin: origin,
              now: now,
              seed: runs++,
              forecasts: forecasts,
              limit: 6,
            );
            for (final item in top) {
              final spot = item.spot;
              final fit = VisitFit(
                point: (lat: spot.lat, lng: spot.lng),
                kind: spot.kind,
                isOutdoor: spot.isOutdoor,
                arrival: now.add(Duration(minutes: item.travel.minutes)),
                stayMinutes: estimateVisitMinutes(spot),
                hours: spot.hours,
                forecasts: forecasts,
              );
              cards++;
              minutes += item.travel.minutes;
              if (fit.wetShare > 0 ||
                  fit.darkShare >= 0.5 ||
                  fit.cutShare >= 0.5) {
                spoiled++;
              }
              final clock = fit.arrival.hour + fit.arrival.minute / 60;
              final isMealTime = (clock >= 11 && clock < 13.5) ||
                  (clock >= 17 && clock < 19.5);
              if (spot.kind == PlaceKind.restaurant && !isMealTime) offMeals++;
            }
            kinds += {for (final item in top) item.spot.kind}.length;
            if (hour == 12 || hour == 18) {
              mealTimes++;
              if (top
                  .take(3)
                  .any((item) => item.spot.kind == PlaceKind.restaurant)) {
                mealsOffered++;
              }
            }
          }
        }
      }
    }
    expect(spoiled / cards, lessThan(0.05), reason: '비, 어둠, 문 닫음');
    expect(offMeals / cards, lessThan(0.05), reason: '끼니때가 아닌 음식점');
    expect(mealsOffered / mealTimes, greaterThan(0.9), reason: '끼니때 음식점');
    expect(kinds / runs, greaterThan(4), reason: '여섯 장에 든 종류');
    expect(minutes / cards, lessThan(30), reason: '평균 이동 시간');
  });
}
