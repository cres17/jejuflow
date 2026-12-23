import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/flow_planner.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/route_utils.dart';

import '../../support/forecast_fixture.dart';
import '../../support/saved_route_fixture.dart';

final day = DateTime(2026, 12, 24);
DateTime at(int hour, [int minute = 0]) =>
    day.add(Duration(hours: hour, minutes: minute));

const hallim = (lat: 33.3977, lng: 126.2497);
const aewol = (lat: 33.4622, lng: 126.3095);
const hamdeok = (lat: 33.5431, lng: 126.6694);
const seongsan = (lat: 33.4580, lng: 126.9425);
const seopji = (lat: 33.4242, lng: 126.9310);
const seogwipo = (lat: 33.2530, lng: 126.5600);

SavedRoute visit(String id, GeoPoint point, DateTime time,
        {SpotCategory category = SpotCategory.outdoor, bool isMeal = false}) =>
    savedRoute(id, time,
        lat: point.lat, lng: point.lng, category: category, isMeal: isMeal);

Spot spot(String id, GeoPoint point,
        {SpotCategory category = SpotCategory.outdoor,
        String hours = '',
        List<String> tags = const []}) =>
    Spot(
      id: id,
      nameEn: id,
      emoji: '',
      sub: '',
      category: category,
      region: SpotRegion.jejuCity,
      nearestStop: '',
      stopId: '',
      busRoutes: const [],
      bgColor: Colors.white,
      accentColor: Colors.black,
      fee: 0,
      hours: hours,
      tags: tags,
      altSpotId: null,
      contentId: '',
      lat: point.lat,
      lng: point.lng,
    );

void main() {
  group('suggestFlow', () {
    test('섬을 오가는 순서를 한쪽씩 도는 순서로 바꾼다', () {
      final plan = buildDayPlan([
        visit('hallim', hallim, at(9)),
        visit('seongsan', seongsan, at(11)),
        visit('aewol', aewol, at(13)),
        visit('seopji', seopji, at(15)),
      ], const {});
      final suggestion = suggestFlow(plan)!;
      final west = {'hallim', 'aewol'};
      expect(
        west.containsAll(suggestion.ids.take(2)) ||
            west.containsAll(suggestion.ids.skip(2)),
        isTrue,
        reason: '${suggestion.ids}',
      );
      expect(suggestion.savedMinutes, greaterThan(200));
      expect(suggestion.better.km, lessThan(suggestion.current.km / 1.8));

      // 권한 순서를 적용하면 더 권하지 않는다
      final routes = reorderVisits(
          [for (final item in plan) item.route], suggestion.ids);
      final next = buildDayPlan(routes, const {});
      expect(next.map((item) => item.route.id), suggestion.ids);
      expect(suggestFlow(next), isNull);
    });

    test('이동이 같아도 비를 피하는 순서를 권한다', () {
      final plan = buildDayPlan([
        visit('seogwipo', seogwipo, at(10)),
        visit('hamdeok', hamdeok, at(14)),
      ], const {});
      // 서귀포는 오전에, 함덕은 오후에 비가 온다
      final forecasts = {
        WeatherZone.south: rainyHours(day, from: 6, until: 13),
        WeatherZone.north: rainyHours(day, from: 13, until: 20),
      };
      expect(suggestFlow(plan), isNull);
      expect(weatherDuring(plan[0], forecasts)!.condition.isBad, isTrue);

      final suggestion = suggestFlow(plan, forecasts: forecasts)!;
      expect(suggestion.ids, ['hamdeok', 'seogwipo']);
      expect(suggestion.avoidedWetStops, 2);
      // 같은 길을 거꾸로 가므로 이동은 거의 같다
      expect(suggestion.savedMinutes.abs(), lessThan(5));
    });

    test('실내이거나 실내인지 모르는 곳은 비를 맞는 것으로 세지 않는다', () {
      final forecasts = {
        WeatherZone.south: rainyHours(day, from: 6, until: 13),
        WeatherZone.north: rainyHours(day, from: 13, until: 20),
      };
      final indoor = buildDayPlan([
        visit('a', seogwipo, at(10), category: SpotCategory.indoor),
        visit('b', hamdeok, at(14), category: SpotCategory.both),
      ], const {});
      final unknown = buildDayPlan([
        savedRoute('a', at(10), lat: seogwipo.lat, lng: seogwipo.lng),
        savedRoute('b', at(14), lat: hamdeok.lat, lng: hamdeok.lng),
      ], const {});
      expect(suggestFlow(indoor, forecasts: forecasts), isNull);
      expect(suggestFlow(unknown, forecasts: forecasts), isNull);
    });

    test('지난 일정과 시각을 정한 끼니는 그 자리에 둔다', () {
      final plan = buildDayPlan([
        visit('seongsan', seongsan, at(9)),
        visit('lunch', hallim, at(12), isMeal: true),
        visit('seopji', seopji, at(14)),
        visit('aewol', aewol, at(17)),
      ], const {});
      final suggestion = suggestFlow(plan, now: at(9, 30))!;
      expect(suggestion.ids, ['seongsan', 'lunch', 'aewol', 'seopji']);
      expect(suggestFlow(plan, now: at(23)), isNull);
    });

    test('문을 닫은 뒤 도착하는 순서를 피한다', () {
      final museum = spot('museum', hamdeok,
          category: SpotCategory.indoor, hours: '09:00-17:00');
      final plan = buildDayPlan([
        visit('beach', seogwipo, at(10)),
        visit('museum', hamdeok, at(18)),
      ].map((route) => route.copyWith(spotId: route.id)).toList(), {
        'museum': museum,
      });
      final suggestion = suggestFlow(plan)!;
      expect(suggestion.ids, ['museum', 'beach']);
      expect(suggestion.avoidedClosedStops, 1);
    });

    test('일곱 곳이 넘어도 더 짧은 순서를 찾는다', () {
      final points = [hallim, seongsan, aewol, seopji, hamdeok, seogwipo];
      final plan = buildDayPlan([
        for (var i = 0; i < 10; i++)
          visit('stop-$i', points[i % 6], at(9, i),
              category: SpotCategory.indoor),
      ], const {});
      final suggestion = suggestFlow(plan)!;
      expect(suggestion.ids.toSet(), hasLength(10));
      expect(suggestion.savedMinutes, greaterThan(200));
    });

    test('위치를 모르는 장소가 있으면 권하지 않는다', () {
      final plan = buildDayPlan([
        visit('hallim', hallim, at(9)),
        visit('seongsan', seongsan, at(11)),
        savedRoute('unknown', at(12)),
        visit('aewol', aewol, at(13)),
      ], const {});
      expect(suggestFlow(plan), isNull);
    });
  });

  test('영업시간은 문 닫기 30분 전까지 도착하는 것으로 본다', () {
    expect(isOpenAt('09:00-18:00', at(9)), isTrue);
    expect(isOpenAt('09:00-18:00', at(17, 30)), isTrue);
    expect(isOpenAt('09:00-18:00', at(17, 31)), isFalse);
    expect(isOpenAt('09:00-18:00', at(8, 59)), isFalse);
    for (final unknown in [null, '', 'All day', 'Check before visit']) {
      expect(isOpenAt(unknown, at(23)), isTrue);
    }
  });

  group('rankSpots', () {
    final spots = [
      spot('north', aewol),
      spot('south', seogwipo),
      spot('museum', seongsan, category: SpotCategory.indoor),
    ];
    List<String> ranked(Map<WeatherZone, ZoneForecast> forecasts) => [
          for (final item in rankSpots(spots,
              origin: (lat: 33.4996, lng: 126.5147),
              now: at(10),
              seed: 1,
              forecasts: forecasts))
            item.spot.id,
        ];

    test('가까운 곳이 앞서고, 비가 오면 산 너머 맑은 야외가 올라온다', () {
      expect(ranked(const {}), ['north', 'south', 'museum']);
      expect(ranked({WeatherZone.north: rainyHours(day, from: 0, until: 24)}).first,
          'south');
    });

    test('도착할 때 문을 닫는 곳은 빼고, 관광지 둘에 끼니 하나를 섞는다', () {
      final picked = rankSpots([
        spot('closed', aewol, hours: '09:00-10:30'),
        for (var i = 0; i < 4; i++) spot('sight-$i', seongsan),
        for (var i = 0; i < 4; i++)
          spot('meal-$i', aewol,
              category: SpotCategory.indoor, tags: const ['restaurant']),
      ], origin: (lat: 33.4996, lng: 126.5147), now: at(10), seed: 1, limit: 6);
      expect([for (final item in picked) item.spot.isMeal],
          [false, false, true, false, false, true]);
      expect(picked.map((item) => item.spot.id), isNot(contains('closed')));
    });
  });

  group('findDetours', () {
    final plan = buildDayPlan([
      visit('hallim', hallim, at(9)),
      visit('hamdeok', hamdeok, at(13)),
    ], const {});

    test('두 장소 사이에 있는 곳을 그 자리에 권하고 먼 곳은 뺀다', () {
      final detours = findDetours(plan, [
        spot('between', aewol),
        spot('far', seogwipo),
        spot('api-hallim', hallim),
      ]);
      final detour = detours.single;
      expect(detour.ranked.spot.id, 'between');
      expect(detour.afterIndex, 0);
      expect(detour.extraMinutes, lessThanOrEqualTo(40));
      expect(detour.arrival.isAfter(plan[0].departure), isTrue);
    });

    test('도착할 때 비가 오는 야외는 권하지 않는다', () {
      final wet = {
        for (final zone in WeatherZone.values)
          zone: rainyHours(day, from: 0, until: 24),
      };
      expect(findDetours(plan, [spot('between', aewol)], forecasts: wet), isEmpty);
      expect(
        findDetours(plan,
            [spot('cafe', aewol, category: SpotCategory.indoor)],
            forecasts: wet),
        hasLength(1),
      );
    });

    test('직접 찾을 때는 멀거나 비가 와도 보여 주고 그렇다고 알린다', () {
      final wet = {
        for (final zone in WeatherZone.values)
          zone: rainyHours(day, from: 0, until: 24),
      };
      final found = findDetours(
        plan,
        [
          spot('far', seogwipo),
          spot('closed', aewol,
              category: SpotCategory.indoor, hours: '18:00-23:00'),
        ],
        forecasts: wet,
        anySpot: true,
      );
      final byId = {for (final detour in found) detour.ranked.spot.id: detour};
      expect(byId['far']!.isWet, isTrue);
      expect(byId['closed']!.isWet, isFalse);
      expect(byId['closed']!.isClosed, isTrue);
    });

    test('이미 떠난 장소 뒤에는 권하지 않는다', () {
      final detours =
          findDetours(plan, [spot('between', aewol)], now: at(12));
      expect(detours.where((detour) => detour.afterIndex == 0), isEmpty);
    });
  });
}
