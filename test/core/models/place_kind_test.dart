import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/constants/spot_data.dart';
import 'package:jejuflow/core/models/place_kind.dart';

void main() {
  test('이름과 태그로 종류를 짐작한다', () {
    const names = {
      '협재해수욕장': PlaceKind.beach,
      '해녀박물관': PlaceKind.museum,
      '새별오름': PlaceKind.peak,
      '사려니숲길': PlaceKind.forest,
      '천지연폭포': PlaceKind.water,
      '동문재래시장': PlaceKind.market,
      '여미지식물원': PlaceKind.garden,
      '산방산': PlaceKind.peak,
      '한림공원': PlaceKind.garden,
      'Hamdeok Beach': PlaceKind.beach,
      'Jeju Folk Village': PlaceKind.history,
      // 낱말 안에 든 'land'와 'port'에 걸리지 않는다
      'Udo Island': PlaceKind.other,
      'Jeju Airport Viewpoint': PlaceKind.other,
      '万丈窟洞穴': PlaceKind.cave,
    };
    for (final MapEntry(:key, :value) in names.entries) {
      expect(PlaceKind.guess(key), value, reason: key);
    }
    expect(PlaceKind.guess('바다', tags: const ['cafe']), PlaceKind.cafe);
  });

  test('TourAPI 분류가 있으면 이름보다 먼저 쓴다', () {
    expect(PlaceKind.fromTourCategory('A01011200'), PlaceKind.beach);
    expect(PlaceKind.fromTourCategory('A02060500'), PlaceKind.museum);
    expect(PlaceKind.fromTourCategory('A05020900'), PlaceKind.cafe);
    expect(PlaceKind.fromTourCategory(''), isNull);
  });

  test('내장 장소는 모두 종류를 안다', () {
    for (final spot in kSpots) {
      expect(spot.kind, isNot(PlaceKind.other), reason: spot.id);
    }
  });
}
