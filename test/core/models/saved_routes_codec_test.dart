import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/saved_routes_codec.dart';

import '../../support/saved_route_fixture.dart';

void main() {
  final at = DateTime(2026, 12, 24, 10);
  final routes = [
    savedRoute('a', at, name: '카페 || 바다'),
    savedRoute('b', at, name: '성산일출봉'),
  ];

  test('저장한 일정을 그대로 읽는다', () {
    final stored = decodeSavedRoutes(encodeSavedRoutes(routes));
    expect(stored.routes.map((r) => r.spotName), ['카페 || 바다', '성산일출봉']);
    expect(stored.routes.first.savedAt, at);
    expect(stored.unreadable, isEmpty);
  });

  test('이전 버전이 ||로 이어 붙인 일정도 읽는다', () {
    final legacy = routes.map((r) => r.toJson()).join('||');
    final stored = decodeSavedRoutes(legacy);
    expect(stored.routes.map((r) => r.id), ['a', 'b']);
    expect(stored.unreadable, isEmpty);
  });

  test('한 항목이 깨져도 나머지 일정은 살리고 원문을 돌려준다', () {
    const broken = '{"id":"broken"}';
    for (final raw in [
      '${routes[0].toJson()}||$broken||${routes[1].toJson()}',
      '[${routes[0].toJson()},$broken,${routes[1].toJson()}]',
    ]) {
      final stored = decodeSavedRoutes(raw);
      expect(stored.routes.map((r) => r.id), ['a', 'b']);
      expect(stored.unreadable, [broken]);
    }
  });

  test('비어 있거나 전체를 읽을 수 없는 값도 예외 없이 처리한다', () {
    for (final empty in [null, '', '  ', '[]']) {
      expect(decodeSavedRoutes(empty).routes, isEmpty);
      expect(decodeSavedRoutes(empty).unreadable, isEmpty);
    }
    expect(decodeSavedRoutes('[{"id":').unreadable, ['[{"id":']);
  });
}
