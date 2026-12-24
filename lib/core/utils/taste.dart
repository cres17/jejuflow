import 'dart:convert';

import '../models/place_kind.dart';

/// 담고 넘긴 것으로 어림한 취향. 기기에만 저장한다.
///
/// 종류마다 담은 비율을 전체 비율과 견준다. 몇 번 보지 않은 종류는 전체 비율에 가깝게 두어,
/// 한 번 넘겼다고 그 종류가 사라지지 않는다. 오래된 선택은 조금씩 잊는다.
class Taste {
  const Taste._(this._seen);

  static const none = Taste._({});

  /// 종류마다 (담은 만큼, 본 만큼)
  final Map<PlaceKind, (double, double)> _seen;

  /// 한 번 고를 때마다 앞선 선택의 무게를 이만큼으로 줄인다. 35번쯤 지나면 절반이 된다.
  static const _keep = 0.98;

  /// 종류마다 이만큼은 전체 비율대로 골랐다고 치고 시작한다.
  static const _prior = 4.0;

  /// 취향이 순서를 바꾸는 힘의 한계. 이동 20분과 같다.
  static const _maxMinutes = 20.0;

  bool get isEmpty => _seen.isEmpty;

  Taste added(PlaceKind kind) => _choose(kind, 1);
  Taste skipped(PlaceKind kind) => _choose(kind, 0);

  Taste _choose(PlaceKind kind, double liked) => Taste._({
        for (final MapEntry(:key, value: (added, seen)) in _seen.entries)
          key: (added * _keep, seen * _keep),
        kind: (
          (_seen[kind]?.$1 ?? 0) * _keep + liked,
          (_seen[kind]?.$2 ?? 0) * _keep + 1,
        ),
      });

  /// 이 종류를 이동 몇 분만큼 당기거나(+) 미룰지(-).
  double minutesFor(PlaceKind kind) {
    if (_seen.isEmpty) return 0;
    var added = 1.0, seen = 3.0;
    for (final (a, s) in _seen.values) {
      added += a;
      seen += s;
    }
    final usual = added / seen;
    final (a, s) = _seen[kind] ?? (0, 0);
    final rate = (a + _prior * usual) / (s + _prior);
    return ((rate - usual) * 60).clamp(-_maxMinutes, _maxMinutes);
  }

  String encode() => jsonEncode({
        for (final MapEntry(:key, value: (added, seen)) in _seen.entries)
          key.name: [added, seen],
      });

  /// 읽지 못하면 빈 취향에서 다시 시작한다.
  factory Taste.decode(String? stored) {
    try {
      final map = jsonDecode(stored ?? '{}') as Map<String, dynamic>;
      return Taste._({
        for (final kind in PlaceKind.values)
          if (map[kind.name] case [final num added, final num seen])
            kind: (added.toDouble(), seen.toDouble()),
      });
    } on Object {
      return none;
    }
  }
}
