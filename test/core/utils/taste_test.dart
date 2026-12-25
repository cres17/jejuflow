import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/utils/taste.dart';

void main() {
  test('아무것도 고르지 않았으면 순서를 바꾸지 않는다', () {
    for (final kind in PlaceKind.values) {
      expect(Taste.none.minutesFor(kind), 0);
    }
  });

  test('자주 담은 종류는 당기고 자주 넘긴 종류는 미룬다', () {
    var taste = Taste.none;
    for (var i = 0; i < 6; i++) {
      taste = taste.added(PlaceKind.forest).skipped(PlaceKind.museum);
    }
    expect(taste.minutesFor(PlaceKind.forest), greaterThan(10));
    expect(taste.minutesFor(PlaceKind.museum), lessThan(-10));
    expect(taste.minutesFor(PlaceKind.beach).abs(), lessThan(1));
    expect(taste.minutesFor(PlaceKind.forest), lessThanOrEqualTo(20));
  });

  test('한 번 넘긴 것으로는 거의 바뀌지 않는다', () {
    final taste = Taste.none.skipped(PlaceKind.beach);
    expect(taste.minutesFor(PlaceKind.beach), lessThanOrEqualTo(0));
    expect(taste.minutesFor(PlaceKind.beach), greaterThan(-6));
  });

  test('요즘 고른 것이 예전 것보다 무겁다', () {
    var taste = Taste.none;
    for (var i = 0; i < 40; i++) {
      taste = taste.added(PlaceKind.cafe).skipped(PlaceKind.peak);
    }
    for (var i = 0; i < 40; i++) {
      taste = taste.skipped(PlaceKind.cafe).added(PlaceKind.peak);
    }
    expect(taste.minutesFor(PlaceKind.peak),
        greaterThan(taste.minutesFor(PlaceKind.cafe)));
  });

  test('저장했다 읽어도 같고, 읽지 못하면 처음부터 다시 배운다', () {
    final taste = Taste.none.added(PlaceKind.market).skipped(PlaceKind.cave);
    final read = Taste.decode(taste.encode());
    for (final kind in PlaceKind.values) {
      expect(read.minutesFor(kind), closeTo(taste.minutesFor(kind), 1e-9));
    }
    for (final broken in [null, '', '[]', '{"cafe":"x"}', 'not json']) {
      expect(Taste.decode(broken).isEmpty, isTrue);
    }
  });
}
