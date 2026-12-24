import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/utils/daylight.dart';
import 'package:jejuflow/core/utils/kma_forecast.dart';
import 'package:jejuflow/core/utils/visit_fit.dart';

import '../../support/forecast_fixture.dart';

void main() {
  final day = DateTime(2026, 12, 24);
  DateTime at(int hour, [int minute = 0]) =>
      day.add(Duration(hours: hour, minutes: minute));

  VisitFit visit(DateTime arrival,
          {PlaceKind kind = PlaceKind.coast,
          bool isOutdoor = true,
          String hours = '',
          Map<WeatherZone, ZoneForecast> forecasts = const {}}) =>
      VisitFit(
        point: (lat: 33.4622, lng: 126.3095),
        kind: kind,
        isOutdoor: isOutdoor,
        arrival: arrival,
        stayMinutes: 90,
        hours: hours,
        forecasts: forecasts,
      );

  test('해 뜨고 지는 시각이 천문연구원 값과 5분 안에서 맞는다', () {
    // 한국천문연구원이 발표하는 제주의 시각
    for (final (date, rise, set) in [
      (DateTime.utc(2026, 12, 24, 3), (7, 35), (17, 31)),
      (DateTime.utc(2026, 6, 21, 3), (5, 25), (19, 47)),
    ]) {
      final sun = Daylight.on(date);
      for (final (actual, (hour, minute)) in [
        (sun.sunrise, rise),
        (sun.sunset, set),
      ]) {
        final kst = kstNow(actual);
        expect(kst.day, date.day);
        expect(kst.hour * 60 + kst.minute, closeTo(hour * 60 + minute, 5));
      }
    }
  });

  test('도착할 때 맑아도 머무는 도중에 비가 오면 그만큼 비로 센다', () {
    final forecasts = {
      WeatherZone.north: rainyHours(day, from: 11, until: 24),
      WeatherZone.west: rainyHours(day, from: 11, until: 24),
    };
    final fit = visit(at(10), forecasts: forecasts);
    expect(fit.weather!.condition.isBad, isFalse);
    expect(fit.wetShare, closeTo(1 / 3, 0.01));
    expect(fit.penalty, greaterThan(0));
    expect(visit(at(10), isOutdoor: false, forecasts: forecasts).wetShare, 0);
  });

  test('해가 진 뒤의 야외는 어둡다고 보고, 시장은 밤에도 괜찮다', () {
    expect(visit(at(12)).darkShare, 0);
    expect(visit(at(17)).darkShare, closeTo(1 / 3, 0.01));
    expect(visit(at(19)).darkShare, 1);
    expect(visit(at(19), kind: PlaceKind.market).darkShare, 0);
  });

  test('영업시간을 모르면 보통의 시간으로 다 볼 수 있는지 어림한다', () {
    VisitFit museum(DateTime arrival, [String hours = 'Check before visit']) =>
        visit(arrival, kind: PlaceKind.museum, isOutdoor: false, hours: hours);
    expect(museum(at(14)).cutShare, 0);
    expect(museum(at(17, 15)).cutShare, closeTo(0.5, 0.01));
    expect(museum(at(20)).cutShare, 1);
    // 어림한 시간만으로 닫았다고 단정하지 않는다
    expect(museum(at(20)).isClosed, isFalse);
    expect(museum(at(20), '09:00-18:00').isClosed, isTrue);
    expect(museum(at(20), 'All day').cutShare, 0);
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
}
