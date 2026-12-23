import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/journey.dart';
import 'package:jejuflow/core/utils/route_utils.dart';

import '../../support/saved_route_fixture.dart';

const hallasan = (lat: 33.3617, lng: 126.5292);
const terminal = (lat: 33.4996, lng: 126.5147);
const aewol = (lat: 33.4622, lng: 126.3095);
const seongsan = (lat: 33.4580, lng: 126.9425);
const seogwipo = (lat: 33.2530, lng: 126.5600);

double straightKm(GeoPoint a, GeoPoint b) => math.sqrt(
    math.pow((a.lng - b.lng) * 111.32 * math.cos(33.36 * math.pi / 180), 2) +
        math.pow((a.lat - b.lat) * 110.9, 2));

void main() {
  final day = DateTime(2026, 12, 24);
  DateTime at(int hour, [int minute = 0]) =>
      day.add(Duration(hours: hour, minutes: minute));

  group('길', () {
    test('한라산을 가로지르지 않고 둘레로 돌아간다', () {
      final path = roadPath(terminal, seogwipo);
      expect(path.first, terminal);
      expect(path.last, seogwipo);
      expect(path.length, greaterThan(5));
      for (final point in path) {
        expect(straightKm(point, hallasan), greaterThan(10.9));
      }
      // 그린 길의 길이가 추천에 쓰는 거리와 같은 비율이다
      var length = 0.0;
      for (var i = 0; i + 1 < path.length; i++) {
        length += straightKm(path[i], path[i + 1]);
      }
      expect(roadKm(terminal, seogwipo) / length, closeTo(1.14, 0.02));
    });

    test('산에 닿지 않으면 곧게 간다', () {
      expect(roadPath(aewol, terminal), [aewol, terminal]);
    });
  });

  group('하루', () {
    final plan = buildDayPlan([
      savedRoute('애월해안', at(9), lat: aewol.lat, lng: aewol.lng),
      savedRoute('성산일출봉', at(13), lat: seongsan.lat, lng: seongsan.lng),
      savedRoute('올레시장', at(17), lat: seogwipo.lat, lng: seogwipo.lng),
    ], const {});
    final journey = Journey(plan);

    test('머무는 동안에는 그 장소에, 옮기는 동안에는 길 위에 있다', () {
      final before = journey.at(at(8))!;
      expect((before.stop, before.arrived, before.move), (0, false, null));

      final staying = journey.at(at(9, 30))!;
      expect((staying.stop, staying.arrived), (0, true));
      expect(staying.point, aewol);

      final onRoad = journey.at(at(12))!;
      expect((onRoad.stop, onRoad.arrived), (1, false));
      expect(onRoad.move, JourneyMove.riding);
      expect(onRoad.line, '101');
      expect(onRoad.eastward, isTrue);
      expect(onRoad.point.lng, inExclusiveRange(aewol.lng, seongsan.lng));

      expect(journey.at(at(13))!.point, seongsan);
      expect(journey.at(at(16, 30))!.eastward, isFalse);

      final last = journey.at(at(23))!;
      expect((last.stop, last.arrived), (2, true));
    });

    test('방문 시각까지 여유가 있으면 앞 장소에 더 머문다', () {
      // 애월에서 머무는 시간은 10시 10분에 끝나지만 13시에 맞춰 나선다
      expect(plan.first.departure, at(10, 10));
      expect(journey.at(at(10, 12))!.arrived, isTrue);
      expect(journey.stops.first.leaving!.isAfter(at(10, 12)), isTrue);
    });

    test('걷고 기다리고 타는 차례가 이동 안내와 같다', () {
      final legs = journey.stops.first.legs;
      expect(legs.first.start, plan[1].setOff);
      expect(legs.last.end, plan[1].arrival);
      expect([for (final leg in legs) leg.move], [
        JourneyMove.walking,
        JourneyMove.waiting,
        JourneyMove.riding,
        JourneyMove.walking,
        JourneyMove.waiting,
        JourneyMove.riding,
        JourneyMove.walking,
      ]);
      expect([for (final leg in legs) if (leg.move == JourneyMove.riding) leg.line],
          ['202', '101']);
    });

    test('갑자기 건너뛰지 않는다', () {
      var previous = journey.at(at(8))!.point;
      for (var minute = 1; minute <= 12 * 60; minute++) {
        final point = journey.at(at(8, minute))!.point;
        expect(straightKm(previous, point), lessThan(1),
            reason: '${at(8, minute)}');
        previous = point;
      }
    });

    test('위치를 모르는 장소는 건너뛰되 순번은 일정과 같다', () {
      final some = Journey(buildDayPlan([
        savedRoute('애월해안', at(9), lat: aewol.lat, lng: aewol.lng),
        savedRoute('이름뿐인 곳', at(11)),
        savedRoute('성산일출봉', at(15), lat: seongsan.lat, lng: seongsan.lng),
      ], const {}));
      expect([for (final stop in some.stops) stop.index], [0, 2]);
      expect(
        Journey(buildDayPlan([savedRoute('이름뿐인 곳', at(11))], const {}))
            .at(at(11)),
        isNull,
      );
    });
  });
}
