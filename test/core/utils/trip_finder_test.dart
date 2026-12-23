import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/trip.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/transit_network.dart';
import 'package:jejuflow/core/utils/trip_finder.dart';

const terminal = (lat: 33.4996, lng: 126.5147);
const bijarim = (lat: 33.4912, lng: 126.8105);
const sehwa = (lat: 33.5232, lng: 126.8560);
const sangumburi = (lat: 33.4330, lng: 126.6907);
const aewol = (lat: 33.4622, lng: 126.3095);
const nearAewol = (lat: 33.4600, lng: 126.3120);
const seongsan = (lat: 33.4580, lng: 126.9425);
const seogwipo = (lat: 33.2530, lng: 126.5600);
const osulloc = (lat: 33.3059, lng: 126.2895);
const jusangjeolli = (lat: 33.2378, lng: 126.4250);
const udo = (lat: 33.5060, lng: 126.9530);

/// 예: '걷기 / 260 비자림>세화환승정류장 / 걷기'
String describe(Trip trip) => [
      for (final step in trip.steps)
        switch (step) {
          WalkStep() => '걷기',
          BusStep(:final lines, :final board, :final alight) =>
            '${lines.join(',')} ${board.name}>${alight.name}',
        },
    ].join(' / ');

void main() {
  final network = TransitNetwork.instance;

  group('노선 자료', () {
    test('모든 노선이 제주의 정류장을 순서대로 지난다', () {
      expect(network.stops.length, greaterThan(1500));
      expect(network.patterns.map((line) => line.number).toSet(),
          containsAll(['101', '202', '251', '255', '281', '810-1', '820-1']));
      for (final line in network.patterns) {
        expect(line.shapes, hasLength(line.stops.length - 1));
        for (final (index, shape) in line.shapes.indexed) {
          expect(shape.first, network.stops[line.stops[index]].point);
          expect(shape.last, network.stops[line.stops[index + 1]].point);
        }
        // 섬을 벗어나거나 끊긴 노선이 없는지 길이로 살핀다
        expect(line.kmTo.last, inExclusiveRange(3, 110), reason: line.number);
      }
      expect(network.stops.every((stop) => isOnJeju(stop.point)), isTrue);
      expect(network.stops.map((stop) => stop.id).toSet(),
          hasLength(network.stops.length));
    });

    test('가까운 정류장을 빠뜨리지 않는다', () {
      for (final point in [terminal, bijarim, osulloc]) {
        final near = network.stopsNear(point).map((stop) => stop.stop).toSet();
        for (final (index, stop) in network.stops.indexed) {
          if (straightKm(point, stop.point) < 1.4) {
            expect(near, contains(index), reason: stop.name);
          }
        }
      }
    });
  });

  group('길 찾기', () {
    test('가까운 길을 두고 돌아가지 않는다', () {
      final trip = findTrips(bijarim, sehwa).first;
      expect(describe(trip), '걷기 / 260 비자림>세화환승정류장 / 걷기');
      expect(trip.km, lessThan(8));
      expect(trip.minutes, lessThan(40));
    });

    test('갈아타는 곳까지 알려 준다', () {
      expect(
        describe(findTrips(aewol, seongsan).first),
        '걷기 / 202 한담동>제주버스터미널 / 걷기 / 101 제주버스터미널>성산일출봉입구 / 걷기',
      );
      expect(
        describe(findTrips(bijarim, sangumburi).first),
        '걷기 / 810-2 비자림>거슨새미오름, 안돌오름 / 212 거슨새미오름, 안돌오름>산굼부리 / 걷기',
      );
    });

    test('서쪽 관광지와 중문에도 버스로 간다', () {
      final tea = findTrips(terminal, osulloc).first;
      expect(tea.rides.single.lines, ['255']);
      expect(tea.rides.single.headsign, '운진항');
      final cliff = findTrips(jusangjeolli, seogwipo).first;
      expect(cliff.rides.single.lines, contains('202'));
      expect(cliff.rides.single.headsign, '서귀포환승정류장');
    });

    test('시간은 걷기와 기다림과 타는 시간을 더한 것이다', () {
      final trip = findTrips(terminal, seogwipo).first;
      final ride = trip.rides.single;
      expect(ride.lines, contains('281'));
      expect(trip.minutes, trip.walkMinutes + ride.waitMinutes + ride.minutes);
      expect(trip.minutes, inInclusiveRange(60, 100));
      expect(ride.between, hasLength(ride.stopCount - 1));
      expect(trip.path.first, terminal);
      expect(trip.path.last, seogwipo);
    });

    test('아주 가까우면 걷고, 버스가 닿지 않는 섬은 어림한다', () {
      final walk = findTrips(aewol, nearAewol).single;
      expect((walk.onFoot, walk.isRough), (true, false));
      final island = findTrips(terminal, udo).first;
      expect((island.onFoot, island.isRough), (false, true));
      expect(island.minutes, lessThan(240));
    });

    test('고른 방법을 기억하고 남은 방법이 없으면 마지막 것을 쓴다', () {
      final trips = findTrips(seongsan, seogwipo);
      expect(trips.length, greaterThan(1));
      expect(chosenTrip(seongsan, seogwipo), same(trips.first));
      expect(chosenTrip(seongsan, seogwipo, {(seongsan, seogwipo): 1}),
          same(trips[1]));
      expect(chosenTrip(seongsan, seogwipo, {(seongsan, seogwipo): 9}),
          same(trips.last));
    });

    test('빠르게 견준 시간도 자세히 찾은 시간과 거의 같다', () {
      const places = [
        terminal,
        bijarim,
        sangumburi,
        aewol,
        seongsan,
        seogwipo,
        osulloc,
        jusangjeolli,
      ];
      for (final from in places) {
        for (final to in places) {
          final exact = findTrips(from, to).first.minutes;
          final quick = tripsFrom(from).quickTo(to).minutes;
          expect(quick, inInclusiveRange(exact - 5, exact + 1),
              reason: '$from > $to');
        }
      }
    });
  });
}
