import 'package:flutter/material.dart' show Colors;
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/recommender.dart';
import 'package:jejuflow/core/utils/taste.dart';

import '../../support/forecast_fixture.dart';

final day = DateTime(2026, 12, 24);
DateTime at(int hour, [int minute = 0]) =>
    day.add(Duration(hours: hour, minutes: minute));

const terminal = (lat: 33.4996, lng: 126.5147);
const aewol = (lat: 33.4622, lng: 126.3095);
const hyeopjae = (lat: 33.3939, lng: 126.2393);
const seongsan = (lat: 33.4580, lng: 126.9425);
const seogwipo = (lat: 33.2530, lng: 126.5600);
const hamdeok = (lat: 33.5431, lng: 126.6694);

Spot spot(String id, GeoPoint point, PlaceKind kind,
        {SpotCategory? category, String hours = ''}) =>
    Spot(
      id: id,
      nameEn: id,
      emoji: '',
      sub: '',
      category: category ??
          (kind.isMeal || kind == PlaceKind.museum
              ? SpotCategory.indoor
              : SpotCategory.outdoor),
      region: SpotRegion.jejuCity,
      nearestStop: '',
      stopId: '',
      busRoutes: const [],
      bgColor: Colors.white,
      accentColor: Colors.black,
      fee: 0,
      hours: hours,
      tags: [if (kind.isMeal) kind.name],
      altSpotId: null,
      contentId: '',
      lat: point.lat,
      lng: point.lng,
      kind: kind,
    );

void main() {
  Map<WeatherZone, ZoneForecast> rain(
          Iterable<WeatherZone> zones, int from, int until) =>
      {
        for (final zone in WeatherZone.values)
          zone: zones.contains(zone)
              ? rainyHours(day, from: from, until: until)
              : rainyHours(day, from: 0, until: 0),
      };

  List<RankedSpot> rank(List<Spot> spots,
          {DateTime? now,
          GeoPoint origin = terminal,
          Map<WeatherZone, ZoneForecast> forecasts = const {},
          Taste taste = Taste.none,
          NextStop? next,
          List<DateTime> mealTimes = const [],
          int seed = 1,
          int limit = 20}) =>
      rankSpots(spots,
          origin: origin,
          now: now ?? at(10),
          seed: seed,
          forecasts: forecasts,
          taste: taste,
          next: next,
          mealTimes: mealTimes,
          limit: limit);
  List<String> ids(List<RankedSpot> ranked) =>
      [for (final item in ranked) item.spot.id];

  test('비가 오면 산 너머 맑은 야외를 올리고 까닭을 알린다', () {
    final spots = [
      spot('north', aewol, PlaceKind.coast),
      spot('south', seogwipo, PlaceKind.water),
    ];
    expect(ids(rank(spots)).first, 'north');
    final wet = rank(spots, forecasts: rain([WeatherZone.north], 0, 24));
    expect(wet.first.spot.id, 'south');
    expect(wet.first.reason, SpotReason.clearThere);
  });

  test('머무는 도중에 비가 올 곳보다 비가 오기 전에 다녀올 곳을 앞세운다', () {
    final spots = [
      spot('later-rain', hamdeok, PlaceKind.beach),
      spot('museum', hamdeok, PlaceKind.museum),
    ];
    // 도착할 때는 맑지만 한 시간 안에 비가 온다
    final soon = rank(spots, forecasts: rain(WeatherZone.values, 11, 24));
    expect(soon.first.spot.id, 'museum');
    // 다녀온 뒤에야 비가 온다
    final later = rank([spots.first],
        now: at(9), forecasts: rain(WeatherZone.values, 13, 24));
    expect(later.single.reason, SpotReason.beforeRain);
  });

  test('해가 지면 야외를 미루고, 노을 때는 서쪽 바다를 앞세운다', () {
    final spots = [
      spot('coast', hamdeok, PlaceKind.coast),
      spot('dinner', hamdeok, PlaceKind.restaurant),
      spot('west-beach', hyeopjae, PlaceKind.beach),
    ];
    expect(ids(rank(spots, now: at(18))).first, 'dinner');
    final evening = rank(spots, now: at(15, 15), origin: aewol);
    expect(evening.first.spot.id, 'west-beach');
    expect(evening.first.reason, SpotReason.sunset);
  });

  test('도착할 때 문을 닫는 곳은 뺀다', () {
    final ranked = rank([
      spot('closed', aewol, PlaceKind.museum, hours: '09:00-10:30'),
      spot('open', aewol, PlaceKind.museum, hours: '09:00-18:00'),
    ]);
    expect(ids(ranked), ['open']);
  });

  test('음식점은 끼니때에 앞서고, 이미 정한 끼니가 있으면 물러난다', () {
    final spots = [
      for (var i = 0; i < 4; i++) spot('meal-$i', aewol, PlaceKind.restaurant),
      for (final kind in [
        PlaceKind.coast,
        PlaceKind.museum,
        PlaceKind.forest,
        PlaceKind.garden,
      ])
        spot(kind.name, aewol, kind),
    ];
    final noon = rank(spots, now: at(11, 15));
    expect(noon.first.spot.kind, PlaceKind.restaurant);
    expect(noon.first.reason, SpotReason.lunch);
    // 끼니는 관광지 둘에 하나꼴로만 섞는다
    expect([for (final item in noon.take(6)) item.spot.isMeal],
        [true, false, false, true, false, false]);

    expect(rank(spots, now: at(14, 30)).take(3).any((r) => r.spot.isMeal),
        isFalse);
    expect(
        rank(spots, now: at(11, 15), mealTimes: [at(12, 30)])
            .first
            .spot
            .isMeal,
        isFalse);
  });

  test('같은 종류나 같은 동네만 줄줄이 나오지 않는다', () {
    final spots = [
      for (var i = 0; i < 6; i++) spot('museum-$i', aewol, PlaceKind.museum),
      spot('forest', hamdeok, PlaceKind.forest),
      spot('garden', hallimPark, PlaceKind.garden),
    ];
    for (var seed = 0; seed < 8; seed++) {
      final top = rank(spots, seed: seed).take(4).toList();
      expect({for (final item in top) item.spot.kind}.length,
          greaterThanOrEqualTo(3));
    }
  });

  test('다음 일정이 있으면 가는 길에 있고 늦지 않는 곳을 앞세운다', () {
    final spots = [
      spot('west', aewol, PlaceKind.coast),
      spot('east', hamdeok, PlaceKind.beach),
    ];
    final next = NextStop(point: seongsan, arrival: at(14));
    final ranked = rank(spots, next: next);
    expect(ranked.first.spot.id, 'east');
    expect(ranked.first.reason, SpotReason.onTheWay);
  });

  test('자주 담은 종류를 비슷한 거리에서 앞세운다', () {
    var taste = Taste.none;
    for (var i = 0; i < 8; i++) {
      taste = taste.added(PlaceKind.forest).skipped(PlaceKind.garden);
    }
    final spots = [
      spot('garden', aewol, PlaceKind.garden),
      spot('forest', aewol, PlaceKind.forest),
    ];
    for (var seed = 0; seed < 8; seed++) {
      expect(ids(rank(spots, seed: seed, taste: taste)).first, 'forest');
    }
    expect({for (var seed = 0; seed < 12; seed++) ids(rank(spots, seed: seed)).first},
        hasLength(2));
  });
}

const hallimPark = (lat: 33.3897, lng: 126.2397);
