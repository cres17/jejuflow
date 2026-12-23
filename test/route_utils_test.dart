import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/route_utils.dart';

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

      final travel = estimateTravel(plan[0].point!, plan[1].point!);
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
