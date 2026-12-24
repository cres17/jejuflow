import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/core/utils/trip_finder.dart';

import 'support/saved_route_fixture.dart';

void main() {
  group('Route Utilities Tests', () {
    Spot createMockSpot({
      required String id,
      required String name,
      required List<String> tags,
      required double lat,
      required double lng,
      SpotCategory category = SpotCategory.outdoor,
    }) {
      return Spot(
        id: id,
        nameEn: name,
        emoji: '📍',
        sub: 'Test sub',
        category: category,
        region: SpotRegion.jejuCity,
        nearestStop: 'Test Stop',
        stopId: '123',
        busRoutes: ['101'],
        walkMinutes: 5,
        busWaitMinutes: 10,
        bgColor: Colors.white,
        accentColor: Colors.black,
        fee: 0,
        hours: '09:00 - 18:00',
        tags: tags,
        altSpotId: null,
        contentId: 'test_content',
        lat: lat,
        lng: lng,
      );
    }

    test('Visit duration estimation (estimateVisitMinutes)', () {
      final beachSpot = createMockSpot(
        id: 'beach_spot',
        name: 'Hyeopjae Beach',
        tags: ['beach'],
        lat: 33.36,
        lng: 126.5,
      );

      final indoorSpot = createMockSpot(
        id: 'indoor_spot',
        name: 'O\'sulloc Tea Museum',
        tags: ['museum'],
        category: SpotCategory.indoor,
        lat: 33.36,
        lng: 126.5,
      );

      final waterfallSpot = createMockSpot(
        id: 'waterfall_spot',
        name: 'Cheonjiyeon Waterfall',
        tags: ['scenic'],
        lat: 33.36,
        lng: 126.5,
      );

      expect(estimateVisitMinutes(beachSpot), equals(90));
      expect(estimateVisitMinutes(indoorSpot), equals(70));
      expect(
        estimateVisitMinutes(waterfallSpot),
        equals(55),
      ); // Cheonjiyeon has 'waterfall' in nameEn
    });

    test('Day plan timeline creation (buildDayPlan)', () {
      final spotA = createMockSpot(
        id: 'spot_a',
        name: 'Spot A',
        tags: ['scenic'],
        lat: 33.5,
        lng: 126.5,
      );

      final spotB = createMockSpot(
        id: 'spot_b',
        name: 'Spot B',
        tags: ['scenic'],
        lat: 33.4,
        lng: 126.6, // Far enough to calculate non-zero transfer time
      );

      final baseTime = DateTime(2026, 6, 29, 10, 0);

      final routeA = SavedRoute(
        id: 'route_a',
        spotId: 'spot_a',
        spotName: 'Spot A',
        spotEmoji: '📍',
        accent: Colors.black,
        savedAt: baseTime,
        totalMinutes: 20,
        fee: 0,
        steps: [],
        lat: 33.5,
        lng: 126.5,
        koreanName: 'Spot A',
        contentId: 'content_a',
      );

      final routeB = SavedRoute(
        id: 'route_b',
        spotId: 'spot_b',
        spotName: 'Spot B',
        spotEmoji: '📍',
        accent: Colors.black,
        savedAt: baseTime.add(
          const Duration(minutes: 30),
        ), // Saved 30 mins after route A
        totalMinutes: 20,
        fee: 0,
        steps: [],
        lat: 33.4,
        lng: 126.6,
        koreanName: 'Spot B',
        contentId: 'content_b',
      );

      final spotsMap = {'spot_a': spotA, 'spot_b': spotB};

      final plan = buildDayPlan([routeA, routeB], spotsMap);

      expect(plan.length, equals(2));
      expect(plan[0].spot?.id, equals('spot_a'));
      expect(plan[1].spot?.id, equals('spot_b'));

      // First spot arrival should match routeA savedAt
      expect(plan[0].arrival, equals(baseTime));
      // First spot stay is estimateVisitMinutes(spotA) which is 75 mins
      expect(plan[0].stayMinutes, equals(75));
      expect(
        plan[0].departure,
        equals(baseTime.add(const Duration(minutes: 75))),
      );

      // Second spot earliest arrival is plan[0].departure + transfer time
      // Check that it's after the departure of the first spot
      expect(plan[1].arrival.isAfter(plan[0].departure), isTrue);
    });

    test('TourAPI 장소 사이도 저장된 좌표로 이동 시간을 계산한다', () {
      final at = DateTime(2026, 12, 24, 10);
      final plan = buildDayPlan([
        savedRoute('west', at, lat: 33.39, lng: 126.24),
        savedRoute('east', at, lat: 33.46, lng: 126.94),
      ], const {});

      final travel = findTrips(plan[0].point!, plan[1].point!).first;
      expect(plan[0].travel, isNull);
      expect(plan[1].travel!.minutes, travel.minutes);
      expect(
        plan[1].arrival,
        plan[0].departure.add(Duration(minutes: travel.minutes)),
      );
    });

    test('날짜만 고른 일정은 자정이 아니라 아침 9시부터 차례로 돈다', () {
      final day = DateTime(2026, 12, 24);
      final plan = buildDayPlan([
        savedRoute('a', day, lat: 33.51, lng: 126.53),
        savedRoute('b', day, lat: 33.54, lng: 126.67),
        savedRoute('early', day.add(const Duration(hours: 8))),
      ], const {});
      expect(plan.map((item) => item.route.id), ['early', 'a', 'b']);
      expect(plan[1].arrival.hour, 9);
      expect(plan[2].arrival.isAfter(plan[1].departure), isTrue);
    });

    test('정류장을 확인하지 못한 장소에는 걷고 기다리는 시간을 지어내지 않는다', () {
      final spot = Spot(
        id: 'api-1',
        nameEn: '곶자왈',
        emoji: '',
        sub: '',
        category: SpotCategory.outdoor,
        region: SpotRegion.jejuCity,
        nearestStop: '',
        stopId: '',
        busRoutes: const ['KakaoMap'],
        bgColor: Colors.white,
        accentColor: Colors.black,
        fee: 0,
        hours: '',
        tags: const ['api', 'cafe'],
        altSpotId: null,
        contentId: '1',
        lat: 33.4,
        lng: 126.3,
      );
      final route = buildSavedRoute(spot, null,
          scheduledAt: DateTime(2026, 12, 24, 10));
      expect(route.steps, isEmpty);
      expect(route.totalMinutes, 0);
      final restored = SavedRoute.fromJson(route.toJson());
      expect(restored.category, SpotCategory.outdoor);
      expect(restored.isMeal, isTrue);
    });

    test('머무는 시간을 정하면 그만큼 머물고, 다음 도착이 밀린다', () {
      final at = DateTime(2026, 12, 24, 10);
      final routes = [
        savedRoute('a', at, lat: 33.51, lng: 126.53),
        savedRoute('b', at, lat: 33.54, lng: 126.67),
      ];
      final before = buildDayPlan(routes, const {});
      final after = buildDayPlan(
          [routes[0].copyWith(stayMinutes: 120), routes[1]], const {});
      expect(before[0].stayMinutes, 70);
      expect(after[0].stayMinutes, 120);
      expect(after[1].arrival.difference(before[1].arrival).inMinutes, 50);
      expect(after[1].setOff, after[0].departure);
    });

    test('사이에 끼워 넣으면 닿지 못하는 뒤 일정만 뒤로 민다', () {
      final day = DateTime(2026, 12, 24);
      DateTime at(int hour) => day.add(Duration(hours: hour));
      final plan = buildDayPlan([
        savedRoute('a', at(9), lat: 33.51, lng: 126.53),
        savedRoute('b', at(11), lat: 33.54, lng: 126.67),
        savedRoute('c', at(20), lat: 33.51, lng: 126.53),
      ], const {});
      final stop = savedRoute('new', at(10), lat: 33.525, lng: 126.60);
      final next =
          buildDayPlan(insertVisit(plan, stop, 0), const {});
      expect(next.map((item) => item.route.id), ['a', 'new', 'b', 'c']);
      expect(next[2].arrival.isAfter(at(11)), isTrue);
      expect(next[3].arrival, at(20));
      expect(next.map((item) => item.lateMinutes), everyElement(0));
    });

    test('늦은 시각에 끼워 넣어도 뒤 일정이 다음 날로 넘어가지 않는다', () {
      final day = DateTime(2026, 12, 24);
      DateTime at(int hour) => day.add(Duration(hours: hour));
      final plan = buildDayPlan([
        savedRoute('a', at(20), lat: 33.51, lng: 126.53),
        savedRoute('b', at(23), lat: 33.3977, lng: 126.2497),
      ], const {});
      final stop = savedRoute('new', at(22), lat: 33.4580, lng: 126.9425);
      final next = insertVisit(plan, stop, 0);
      expect(next.map((route) => route.id), ['a', 'new', 'b']);
      expect(next.map((route) => route.savedAt.day), everyElement(24));
      expect(next.last.savedAt, DateTime(2026, 12, 24, 23, 59));
    });

    test('되돌리기는 고친 것만 되돌리고 그 뒤에 넣은 일정은 남긴다', () {
      final at = DateTime(2026, 12, 24, 10);
      final [a, b, c] = [for (final id in 'abc'.split('')) savedRoute(id, at)];
      List<String> ids(List<SavedRoute> routes) =>
          [for (final route in routes) route.id];

      // b를 뺀 다음 다른 탭에서 late를 넣었다
      final late = savedRoute('late', at);
      expect(ids(undoEdit([a, b, c], [a, c], [late, a, c])),
          ['late', 'a', 'b', 'c']);

      // new를 넣은 다음 a의 시각을 바꾸고 c를 뺐다
      final added = savedRoute('new', at);
      final moved = a.copyWith(savedAt: at.add(const Duration(hours: 2)));
      final undone = undoEdit([a, b, c], [added, a, b, c], [added, moved, b]);
      expect(ids(undone), ['a', 'b']);
      expect(undone.first.savedAt, moved.savedAt);

      // b의 시각을 바꾼 것을 되돌린다
      final later = b.copyWith(savedAt: at.add(const Duration(hours: 3)));
      expect(undoEdit([a, b], [a, later], [a, later]).last.savedAt, at);
    });

    test('방문 시각이 같으면 저장된 순서를 지킨다', () {
      final at = DateTime(2026, 12, 24);
      final ids = [for (var i = 0; i < 40; i++) 'spot-$i'];
      final plan = buildDayPlan(
          [for (final id in ids) savedRoute(id, at)], const {});
      expect(plan.map((item) => item.route.id), ids);
    });

    test('방문 순서를 바꾸면 시각은 그대로 두고 장소만 자리를 바꾼다', () {
      final day = DateTime(2026, 12, 24);
      final routes = [
        savedRoute('c', day.add(const Duration(hours: 15))),
        savedRoute('next-day', day.add(const Duration(days: 1))),
        savedRoute('a', day.add(const Duration(hours: 9))),
        savedRoute('b', day.add(const Duration(hours: 12))),
      ];

      final reordered = reorderVisits(routes, ['c', 'a', 'b']);
      final sameDay =
          reordered.where((route) => route.id != 'next-day').toList();

      expect(buildDayPlan(sameDay, const {}).map((item) => item.route.id),
          ['c', 'a', 'b']);
      expect(sameDay.map((route) => route.savedAt.hour), [9, 12, 15]);
      expect(reordered[1].id, 'next-day');
      expect(reordered[1].savedAt, day.add(const Duration(days: 1)));
    });
  });
}
