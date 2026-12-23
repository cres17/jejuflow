import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/utils/jeju_travel.dart';

/// 섬 전체가 들어오게 할 때 쓰는 두 끝
const _wholeIsland = [
  (lat: 33.55, lng: 126.17),
  (lat: 33.20, lng: 126.95),
];

/// 지도의 카메라. 한라산을 원점으로 하는 km 좌표를 화면에 옮긴다.
class MapView extends ChangeNotifier {
  MapView(TickerProvider vsync)
      : _glide = AnimationController(
          vsync: vsync,
          duration: const Duration(milliseconds: 420),
        ) {
    _glide.addListener(_step);
  }

  static const _farthest = 3.2;
  static const _closest = 260.0;

  final AnimationController _glide;

  /// 움직임을 줄이도록 설정했으면 카메라가 바로 옮겨 간다.
  bool still = false;

  Offset _center = Offset.zero;
  double _scale = 5;
  Rect _frame = Rect.zero;
  (Offset, double) _from = (Offset.zero, 5);
  (Offset, double) _to = (Offset.zero, 5);
  ({List<GeoPoint> points, double closest, double smallestKm})? _waiting;

  /// 1km가 화면에서 차지하는 길이
  double get scale => _scale;

  /// 시트와 단추에 가리지 않고 지도가 보이는 자리. 카메라의 가운데가 이 가운데에 온다.
  Rect get frame => _frame;
  set frame(Rect value) {
    if (value == _frame) return;
    _frame = value;
    if (_waiting case final waiting? when !value.isEmpty) {
      _waiting = null;
      final (center, scale) =
          _fit(waiting.points, waiting.closest, waiting.smallestKm);
      _center = center;
      _scale = scale;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _glide.dispose();
    super.dispose();
  }

  static Offset toKm(GeoPoint point) {
    final (:x, :y) = kmFromSummit(point);
    return Offset(x, y);
  }

  Offset project(Offset km) =>
      _frame.center +
      Offset((km.dx - _center.dx) * _scale, (_center.dy - km.dy) * _scale);

  Offset locate(GeoPoint point) => project(toKm(point));

  /// km 좌표로 그린 것을 화면에 옮기는 변환
  void applyTo(Canvas canvas) {
    final origin = project(Offset.zero);
    canvas
      ..translate(origin.dx, origin.dy)
      ..scale(_scale, -_scale);
  }

  /// [points]가 모두 보이게 옮긴다. 비어 있으면 섬 전체를 보여 준다.
  void show(
    Iterable<GeoPoint> points, {
    double closest = 24,
    double smallestKm = 4,
  }) {
    final shown = points.isEmpty ? _wholeIsland : points.toList();
    if (_frame.isEmpty) {
      _waiting = (points: shown, closest: closest, smallestKm: smallestKm);
      return;
    }
    _glideTo(_fit(shown, closest, smallestKm));
  }

  (Offset, double) _fit(
      List<GeoPoint> points, double closest, double smallestKm) {
    final km = [for (final point in points) toKm(point)];
    final bounds = km.skip(1).fold(
          Rect.fromPoints(km.first, km.first),
          (rect, point) =>
              rect.expandToInclude(Rect.fromPoints(point, point)),
        );
    final width = math.max(80.0, _frame.width - 72);
    final height = math.max(60.0, _frame.height - 64);
    final scale = math.min(
      closest,
      math.min(width / math.max(smallestKm, bounds.width),
          height / math.max(smallestKm * 0.62, bounds.height)),
    );
    return (bounds.center, scale.clamp(_farthest, _closest));
  }

  void drag(Offset delta) => _place(
        _center + Offset(-delta.dx / _scale, delta.dy / _scale),
        _scale,
      );

  /// [at]에 있던 자리를 그대로 두고 [factor]배로 키운다.
  void zoom(double factor, {Offset? at, bool glide = true}) {
    final focus = at ?? _frame.center;
    final next = (_scale * factor).clamp(_farthest, _closest);
    final away = focus - _frame.center;
    final km = _center + Offset(away.dx / _scale, -away.dy / _scale);
    final center = km - Offset(away.dx / next, -away.dy / next);
    glide ? _glideTo((center, next)) : _place(center, next);
  }

  void _place(Offset center, double scale) {
    _glide.stop();
    _center = Offset(center.dx.clamp(-46.0, 46.0), center.dy.clamp(-28.0, 32.0));
    _scale = scale;
    notifyListeners();
  }

  void _glideTo((Offset, double) target) {
    if (still) return _place(target.$1, target.$2);
    _from = (_center, _scale);
    _to = target;
    _glide.forward(from: 0);
  }

  void _step() {
    final t = Curves.easeOutCubic.transform(_glide.value);
    _center = Offset.lerp(_from.$1, _to.$1, t)!;
    // 배율은 비율로 바뀌어야 고르게 다가간다
    _scale = _from.$2 * math.pow(_to.$2 / _from.$2, t);
    notifyListeners();
  }
}
