import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/models/forecast.dart';
import '../../core/models/trip.dart';
import '../../core/models/weather.dart';
import '../../core/utils/jeju_travel.dart';
import '../../core/utils/journey.dart';
import '../../core/utils/transit_network.dart';
import '../../providers/app_providers.dart';
import '../../shared/flow_labels.dart';
import '../../shared/trip_labels.dart';
import '../../shared/widgets/jejuflow_logo.dart';
import 'map_view.dart';

const _sea = Color(0xFFBFE0E3);
const _land = Color(0xFFF8F4E6);
const _ink = Color(0xFF1C1C18);

/// 지도에 놓는 장소.
class MapPin {
  const MapPin({
    required this.index,
    required this.point,
    required this.name,
    required this.color,
    this.isCurrent = false,
    this.warns = false,
  });

  /// 하루 일정에서의 순번
  final int index;
  final GeoPoint point;
  final String name;
  final Color color;
  final bool isCurrent;

  /// 비나 문 닫는 시각 때문에 살펴봐야 하는 곳인지
  final bool warns;
}

/// 한 장소에서 다음 장소까지의 길.
class MapLeg {
  MapLeg({required this.index, required this.color, required Trip trip})
      : parts = [
          if (trip.isRough)
            (path: _toKm(trip.path), onFoot: true)
          else
            for (final step in trip.steps)
              (path: _rounded(_toKm(step.path)), onFoot: step is WalkStep),
        ];

  /// 도착하는 장소의 바로 앞 순번
  final int index;
  final Color color;

  /// 걷는 길과 버스로 가는 길. 한라산을 원점으로 하는 km 좌표다.
  final List<({List<Offset> path, bool onFoot})> parts;

  static List<Offset> _toKm(List<GeoPoint> path) =>
      [for (final point in path) MapView.toKm(point)];
}

/// 하루에 들를 만한 곳.
class MapDetour {
  const MapDetour({
    required this.index,
    required this.point,
    required this.name,
    required this.color,
    this.isPicked = false,
  });

  final int index;
  final GeoPoint point;
  final String name;
  final Color color;
  final bool isPicked;
}

/// 지도에 그릴 하루.
class MapScene {
  const MapScene({
    this.pins = const [],
    this.legs = const [],
    this.before = const [],
    this.detours = const [],
    this.guide,
    this.journey,
    this.forecasts = const {},
  });

  final List<MapPin> pins;
  final List<MapLeg> legs;

  /// 순서를 바꾸기 전의 길. 견줄 때만 회색으로 그린다.
  final List<MapLeg> before;
  final List<MapDetour> detours;

  /// 자세히 보는 이동. 이 길만 또렷하게 그리고 정류장을 표시한다.
  final ({int leg, Trip trip, Color color})? guide;

  /// 하루를 이어 보는 동안의 동선. 보고 있지 않으면 null이다.
  final Journey? journey;
  final Map<WeatherZone, ZoneForecast> forecasts;
}

/// 화면을 채우는 하루 지도. 끌고 벌려 살펴보고, 장소와 길을 눌러 고른다.
class DayMap extends StatefulWidget {
  const DayMap({
    super.key,
    required this.view,
    required this.scene,
    required this.lang,
    required this.time,
    required this.onTapPin,
    required this.onTapLeg,
    required this.onTapDetour,
    required this.onTapEmpty,
  });

  final MapView view;
  final MapScene scene;
  final AppLanguage lang;

  /// 하루를 이어 볼 때의 시각
  final ValueListenable<DateTime> time;
  final ValueChanged<int> onTapPin;
  final ValueChanged<int> onTapLeg;
  final ValueChanged<int> onTapDetour;
  final VoidCallback onTapEmpty;

  @override
  State<DayMap> createState() => _DayMapState();
}

class _DayMapState extends State<DayMap> {
  final _targets = _Targets();
  final _texts = _TextCache();
  ImageStream? _stream;
  ImageInfo? _mascot;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _mascot?.dispose();
      _mascot = info;
    });
  });
  double _scaleSoFar = 1;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_useNewFonts);
  }

  // 글꼴을 내려받기 전에 짜 둔 글자를 버리고 다시 그린다
  void _useNewFonts() => setState(_texts.clear);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = const AssetImage(JejuFlowLogo.assetPath)
        .resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_useNewFonts);
    _stream?.removeListener(_listener);
    _mascot?.dispose();
    _texts.clear();
    super.dispose();
  }

  void _tap(Offset at) {
    final target = _targets.at(at);
    switch (target) {
      case (_Target.pin, final index):
        widget.onTapPin(index);
      case (_Target.detour, final index):
        widget.onTapDetour(index);
      case (_Target.leg, final index):
        widget.onTapLeg(index);
      case null:
        widget.onTapEmpty();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          widget.view.zoom(math.exp(-event.scrollDelta.dy * 0.003),
              at: event.localPosition, glide: false);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTapUp: (details) => _tap(details.localPosition),
        onScaleStart: (_) => _scaleSoFar = 1,
        onScaleUpdate: (details) {
          widget.view.drag(details.focalPointDelta);
          if (details.pointerCount > 1 && details.scale != _scaleSoFar) {
            widget.view.zoom(details.scale / _scaleSoFar,
                at: details.localFocalPoint, glide: false);
            _scaleSoFar = details.scale;
          }
        },
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(painter: _IslandPainter(widget.view)),
              ),
              RepaintBoundary(
                child: CustomPaint(
                  painter: _DayPainter(
                    view: widget.view,
                    scene: widget.scene,
                    lang: widget.lang,
                    time: widget.time,
                    targets: _targets,
                    texts: _texts,
                    mascot: _mascot,
                    onTapPin: widget.onTapPin,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 바다와 섬, 길, 한라산. 일정과 상관없이 늘 같다.
class _IslandPainter extends CustomPainter {
  _IslandPainter(this.view) : super(repaint: view);

  final MapView view;

  static final _coast = [
    for (final outline in TransitNetwork.instance.coast)
      Path()
        ..addPolygon(
            _rounded(_rounded([for (final p in outline) MapView.toKm(p)],
                closed: true), closed: true),
            true),
  ];

  /// 굵기마다 하나로 이은 길
  static final _roads = {
    for (final rank in const [1, 2])
      rank: TransitNetwork.instance.roads
          .where((road) => road.rank == rank)
          .fold(
            Path(),
            (path, road) => path
              ..addPolygon(
                  _rounded([for (final p in road.path) MapView.toKm(p)]),
                  false),
          ),
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = _sea)
      ..save();
    view.applyTo(canvas);
    final scale = view.scale;
    Paint stroke(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width / scale;

    // 해안에서 멀어질수록 짙어지는 바다
    final shallow = math.sqrt(scale / 5);
    for (final (width, color) in const [
      (34.0, Color(0xFFCBE7E8)),
      (18.0, Color(0xFFD9EFEC)),
    ]) {
      final paint = stroke(color, math.min(90, width * shallow));
      for (final shape in _coast) {
        canvas.drawPath(shape, paint);
      }
    }
    for (final shape in _coast) {
      canvas.drawPath(shape, Paint()..color = _land);
    }
    _paintMountain(canvas);
    for (final shape in _coast) {
      canvas.drawPath(shape, stroke(const Color(0xFFA9CFC6), 1.5));
    }
    final road = math.min(2.4, math.sqrt(scale / 6));
    for (final MapEntry(key: rank, value: path) in _roads.entries) {
      canvas.drawPath(
          path, stroke(const Color(0xFFDAD2BC), (rank * 1.5 + 1.8) * road));
    }
    for (final MapEntry(key: rank, value: path) in _roads.entries) {
      canvas.drawPath(
          path,
          stroke(rank == 2 ? const Color(0xFFFFE3A6) : Colors.white,
              (rank * 1.5 + 0.2) * road));
    }
    canvas.restore();
    _paintPeak(canvas);
  }

  void _paintMountain(Canvas canvas) {
    canvas
      ..save()
      ..clipPath(_coast.first)
      ..scale(1.7, 1);
    for (final (radius, color) in const [
      (11.5, Color(0xFFDCE9C8)),
      (6.5, Color(0xFFBFD9AC)),
      (2.6, Color(0xFF97BF8C)),
    ]) {
      canvas.drawCircle(
        Offset.zero,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color, color.withValues(alpha: 0)],
            stops: const [0, 0.55, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
      );
    }
    canvas.restore();
  }

  void _paintPeak(Canvas canvas) {
    final peak = view.project(Offset.zero);
    final w = 9 + view.scale * 0.55;
    canvas.drawPath(
      Path()
        ..moveTo(peak.dx - w, peak.dy + w * 0.5)
        ..quadraticBezierTo(peak.dx - w * 0.3, peak.dy - w * 0.6,
            peak.dx - w * 0.16, peak.dy - w * 0.6)
        ..quadraticBezierTo(peak.dx, peak.dy - w * 0.44, peak.dx + w * 0.16,
            peak.dy - w * 0.6)
        ..quadraticBezierTo(peak.dx + w * 0.3, peak.dy - w * 0.6,
            peak.dx + w, peak.dy + w * 0.5)
        ..close(),
      Paint()..color = const Color(0xFF6FA070),
    );
  }

  @override
  bool shouldRepaint(_IslandPainter old) => old.view != view;
}

/// 하루의 길과 장소, 이름표, 하루를 따라가는 귤.
class _DayPainter extends CustomPainter {
  _DayPainter({
    required this.view,
    required this.scene,
    required this.lang,
    required this.time,
    required this.targets,
    required this.texts,
    required this.mascot,
    required this.onTapPin,
  }) : super(repaint: Listenable.merge([view, time]));

  final MapView view;
  final MapScene scene;
  final AppLanguage lang;
  final ValueListenable<DateTime> time;
  final _Targets targets;
  final _TextCache texts;
  final ImageInfo? mascot;
  final ValueChanged<int> onTapPin;

  @override
  // 화면을 새로 만들 때마다 장면도 새로 만든다
  bool shouldRepaint(_DayPainter old) => true;

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) => [
        for (final pin in scene.pins)
          CustomPainterSemantics(
            rect: Rect.fromCircle(center: view.locate(pin.point), radius: 22),
            properties: SemanticsProperties(
              label: '${pin.index + 1}. ${pin.name}',
              button: true,
              textDirection: TextDirection.ltr,
              onTap: () => onTapPin(pin.index),
            ),
          ),
      ];

  @override
  bool shouldRebuildSemantics(_DayPainter old) => old.scene != scene;

  @override
  void paint(Canvas canvas, Size size) {
    targets.clear();
    final space = _Space();
    final guide = scene.guide;
    final moment = scene.journey?.at(time.value);
    if (scene.journey != null) _paintRain(canvas);

    for (final leg in scene.before) {
      _paintLeg(canvas, leg, color: const Color(0xFF8A8D88), faint: true);
    }
    final walkedLeg = moment?.move == null ? null : moment!.stop - 1;
    // 자세히 보거나 지나는 중인 길이 맨 위에 온다
    final focus = guide?.leg ?? walkedLeg;
    for (final leg in [
      ...scene.legs.where((leg) => leg.index != focus),
      ...scene.legs.where((leg) => leg.index == focus),
    ]) {
      _paintLeg(canvas, leg,
          color: guide != null && leg.index != guide.leg
              ? leg.color.withValues(alpha: 0.28)
              : leg.color,
          isFocus: leg.index == focus);
    }

    final marks = <_Mark>[
      for (final pin in scene.pins)
        if (guide == null || pin.index == guide.leg || pin.index == guide.leg + 1)
          _Mark(
            at: view.locate(pin.point),
            radius: guide != null ? 13 : (pin.isCurrent ? 19 : 15),
            color: pin.color,
            name: pin.name,
            pin: pin,
          ),
      if (guide != null) ..._stopMarks(guide.trip, guide.color),
    ];
    _spread(marks);
    for (final mark in marks) {
      space.take(mark.bounds);
    }

    final person = moment == null ? null : _placeMascot(moment, marks, space);
    final labels = <VoidCallback>[];
    for (final mark in [
      ...marks.where((mark) => mark.pin?.isCurrent ?? false),
      ...marks.where((mark) => !(mark.pin?.isCurrent ?? false)),
    ]) {
      _labelMark(canvas, mark, space, labels, size);
    }
    if (scene.journey != null) _paintZones(canvas, space);
    if (guide != null) _paintBetweenStops(canvas, guide.trip, guide.color);
    for (final detour in scene.detours) {
      _paintDetour(canvas, detour, space, labels);
    }
    _labelTowns(canvas, space);

    for (final mark in marks) {
      _paintTether(canvas, mark);
    }
    for (final mark in [
      ...marks.where((mark) => !(mark.pin?.isCurrent ?? false)),
      ...marks.where((mark) => mark.pin?.isCurrent ?? false),
    ]) {
      mark.pin == null
          ? _paintStop(canvas, mark)
          : _paintPin(canvas, mark, mark.pin!);
    }
    for (final paintLabel in labels) {
      paintLabel();
    }
    if (person != null) _paintMascot(canvas, person, moment!);
  }

  // ── 길 ──

  void _paintLeg(Canvas canvas, MapLeg leg,
      {required Color color, bool faint = false, bool isFocus = false}) {
    for (final (:path, :onFoot) in leg.parts) {
      final line = _lane(path, onFoot || faint ? 0 : 2.6);
      if (!faint) targets.addLine(leg.index, line);
      if (onFoot || faint) {
        if (!faint) _stroke(canvas, line, Colors.white.withValues(alpha: color.a), 7);
        _dots(canvas, line, color, faint ? 1.5 : 2.1);
      } else {
        _stroke(canvas, line, Colors.white.withValues(alpha: color.a),
            isFocus ? 10 : 8);
        _stroke(canvas, line, color, isFocus ? 6.5 : 4.8);
      }
    }
  }

  /// 갈 때와 올 때가 겹치지 않게 가는 방향의 오른쪽으로 [shift]만큼 비켜 놓는다.
  List<Offset> _lane(List<Offset> path, double shift) {
    final points = <Offset>[];
    for (final km in path) {
      final at = view.project(km);
      if (points.isEmpty || (at - points.last).distance > 3.5) points.add(at);
    }
    final end = view.project(path.last);
    points.length > 1 ? points.last = end : points.add(end);
    if (shift == 0) return points;
    return [
      for (final (i, point) in points.indexed)
        point + _right(points, i) * shift,
    ];
  }

  static Offset _right(List<Offset> points, int i) {
    final along = points[math.min(points.length - 1, i + 2)] -
        points[math.max(0, i - 2)];
    final length = along.distance;
    return length == 0
        ? Offset.zero
        : Offset(-along.dy / length, along.dx / length);
  }

  static void _stroke(
          Canvas canvas, List<Offset> line, Color color, double width) =>
      canvas.drawPath(
        Path()..addPolygon(line, false),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width,
      );

  static void _dots(
      Canvas canvas, List<Offset> line, Color color, double radius) {
    final paint = Paint()..color = color;
    var skip = 0.0;
    for (var i = 0; i + 1 < line.length; i++) {
      final along = line[i + 1] - line[i];
      final length = along.distance;
      var at = skip;
      for (; at < length; at += 7.5) {
        canvas.drawCircle(line[i] + along * (at / length), radius, paint);
      }
      skip = at - length;
    }
  }

  // ── 장소와 정류장 ──

  List<_Mark> _stopMarks(Trip trip, Color color) {
    final named = <String>{};
    return [
      for (final ride in trip.rides)
        for (final stop in [ride.board, ride.alight])
          if (stopLabel(lang, stop.name) case final name)
            _Mark(
              at: view.locate(stop.point),
              // 같은 이름의 맞은편 정류장은 작게만 표시한다
              radius: named.contains(name) ? 6 : 11,
              color: color,
              name: named.add(name) ? name : '',
            ),
    ];
  }

  /// 겹친 표시를 서로 밀어내 모두 누를 수 있게 한다.
  void _spread(List<_Mark> marks) {
    final frame = view.frame;
    for (var round = 0; round < 14; round++) {
      for (var a = 0; a < marks.length; a++) {
        for (var b = a + 1; b < marks.length; b++) {
          final (first, second) = (marks[a], marks[b]);
          var away = second.spot - first.spot;
          if (away.distance < 0.1) away = const Offset(0.1, 0.1);
          final room = first.radius + second.radius + 3;
          final distance = away.distance;
          if (distance >= room) continue;
          final push = away * ((room - distance) / 2 / distance);
          first.spot -= push;
          second.spot += push;
        }
      }
    }
    for (final mark in marks) {
      if (mark.at.dx <= 0 || mark.at.dx >= frame.right) continue;
      final edge = mark.radius + 8;
      mark.spot = Offset(
          mark.spot.dx
              .clamp(edge, math.max(edge, frame.right - edge)),
          mark.spot.dy);
    }
  }

  void _paintTether(Canvas canvas, _Mark mark) {
    if ((mark.spot - mark.at).distance <= 6) return;
    canvas
      ..drawLine(
          mark.spot,
          mark.at,
          Paint()
            ..color = mark.color
            ..strokeWidth = 2)
      ..drawCircle(mark.at, 3, Paint()..color = mark.color);
  }

  void _paintPin(Canvas canvas, _Mark mark, MapPin pin) {
    final at = mark.spot;
    targets.add(_Target.pin, pin.index, at);
    canvas
      ..drawCircle(at + const Offset(0, 2.5), mark.radius + 1,
          Paint()..color = const Color(0x261C1C18))
      ..drawCircle(at, mark.radius, Paint()..color = Colors.white)
      ..drawCircle(at, mark.radius - 2.8, Paint()..color = pin.color);
    texts.paint(canvas, '${pin.index + 1}', at, pin.isCurrent ? 16 : 13.5,
        Colors.white,
        isNumber: true);
    if (!pin.warns) return;
    final badge = at + Offset(mark.radius, -mark.radius) * 0.72;
    canvas
      ..drawCircle(badge, 7.5, Paint()..color = Colors.white)
      ..drawCircle(badge, 6, Paint()..color = const Color(0xFFC62828));
    texts.paint(canvas, '!', badge, 10, Colors.white, isNumber: true);
  }

  void _paintStop(Canvas canvas, _Mark mark) {
    final at = mark.spot;
    final fill = Paint()..color = Colors.white;
    final edge = Paint()
      ..color = mark.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    if (mark.radius < 8) {
      canvas
        ..drawCircle(at, 5, fill)
        ..drawCircle(at, 5, edge);
      return;
    }
    RRect box(double left, double top, double width, double height, double r) =>
        RRect.fromRectAndRadius(
            Rect.fromLTWH(at.dx + left, at.dy + top, width, height),
            Radius.circular(r));
    final body = Paint()..color = mark.color;
    canvas
      ..drawRRect(box(-10, -10, 20, 20, 7), fill)
      ..drawRRect(box(-10, -10, 20, 20, 7), edge)
      ..drawRRect(box(-5.5, -5.5, 11, 9.5, 2.5), body)
      ..drawRRect(box(-4, 3, 2.5, 3, 0.5), body)
      ..drawRRect(box(1.5, 3, 2.5, 3, 0.5), body)
      ..drawRRect(box(-4, -3.5, 8, 3.5, 0.5), fill);
  }

  void _paintBetweenStops(Canvas canvas, Trip trip, Color color) {
    if (view.scale <= 16) return;
    final radius = math.min(4.5, 1.6 + view.scale / 22);
    final fill = Paint()..color = Colors.white;
    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final ride in trip.rides) {
      for (final stop in ride.between) {
        final at = view.locate(stop.point);
        canvas
          ..drawCircle(at, radius, fill)
          ..drawCircle(at, radius, edge);
      }
    }
  }

  void _paintDetour(Canvas canvas, MapDetour detour, _Space space,
      List<VoidCallback> labels) {
    final at = view.locate(detour.point);
    final radius = detour.isPicked ? 12.0 : 8.5;
    if (at.dy > view.frame.bottom + 40 ||
        !space.isFree(Rect.fromCircle(center: at, radius: 7), gap: 0)) {
      return;
    }
    space.take(Rect.fromCircle(center: at, radius: radius));
    targets.add(_Target.detour, detour.index, at);
    final cross = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawCircle(at, radius + 2, Paint()..color = Colors.white)
      ..drawCircle(at, radius, Paint()..color = detour.color)
      ..drawLine(at - const Offset(3.6, 0), at + const Offset(3.6, 0), cross)
      ..drawLine(at - const Offset(0, 3.6), at + const Offset(0, 3.6), cross);
    if (view.scale <= 9 && !detour.isPicked) return;
    final center = at + Offset(0, radius + 10);
    final box = texts.boundsOf(detour.name, center, 12, FontWeight.w500);
    if (!space.isFree(box)) return;
    space.take(box);
    labels.add(() => texts.paint(
        canvas, detour.name, center, 12, const Color(0xFF5D605B),
        weight: FontWeight.w500, outlined: true));
  }

  // ── 이름표. 자리가 없으면 적지 않는다 ──

  void _labelMark(Canvas canvas, _Mark mark, _Space space,
      List<VoidCallback> labels, Size size) {
    if (mark.name.isEmpty) return;
    final fontSize = mark.pin?.isCurrent ?? false ? 14.0 : 13.0;
    final box = texts.boundsOf(mark.name, Offset.zero, fontSize, FontWeight.w700);
    final side = mark.radius + box.width / 2 + 6;
    for (final offset in [
      Offset(0, mark.radius + 11),
      Offset(side, 0),
      Offset(-side, 0),
      Offset(0, -mark.radius - 11),
    ]) {
      final center = mark.spot + offset;
      final at = box.shift(center);
      if (at.left < 4 || at.right > size.width - 4 || !space.isFree(at)) {
        continue;
      }
      space.take(at);
      labels.add(() => texts.paint(canvas, mark.name, center, fontSize, _ink,
          outlined: true));
      return;
    }
  }

  void _labelTowns(Canvas canvas, _Space space) {
    void label(String name, Offset center, Color color, FontWeight weight) {
      final box = texts.boundsOf(name, center, 12, weight);
      if (center.dy < view.frame.top || !space.isFree(box, gap: 3)) return;
      space.take(box);
      texts.paint(canvas, name, center, 12, color,
          weight: weight, outlined: true);
    }

    final peak = view.project(Offset.zero);
    label(_hallasanName(lang),
        peak + Offset(0, (9 + view.scale * 0.55) * 0.5 + 10),
        const Color(0xFF4F7F56), FontWeight.w700);
    for (final town in _towns) {
      label(town.names[lang.index], view.locate(town.point),
          const Color(0xFF74776F), FontWeight.w500);
    }
  }

  // ── 하루를 이어 보는 동안 ──

  HourForecast? _weatherIn(WeatherZone zone) =>
      scene.forecasts[zone]?.at(time.value);

  /// 비바람이 부는 지역을 푸르게 물들인다.
  void _paintRain(Canvas canvas) {
    const tint = Color(0xFF78AACD);
    for (final zone in WeatherZone.values) {
      if (_weatherIn(zone)?.condition.isBad != true) continue;
      final center = view.locate(zone.point);
      final radius = 17 * view.scale;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              tint.withValues(alpha: 0.36),
              tint.withValues(alpha: 0.30),
              tint.withValues(alpha: 0),
            ],
            stops: const [0, 0.55, 1],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
  }

  void _paintZones(Canvas canvas, _Space space) {
    final frame = view.frame;
    for (final zone in WeatherZone.values) {
      final weather = _weatherIn(zone)?.condition;
      if (weather == null) continue;
      final text = '${zoneLabel(lang, zone)} ${weatherLabelFor(lang, weather)}';
      final words =
          texts.boundsOf(text, Offset.zero, 12, FontWeight.w700).width;
      final size = Size(words + 38, 28);
      final sea = view.project(_seaBeside[zone]!);
      final near = Offset(
        sea.dx.clamp(size.width / 2 + 8,
            math.max(size.width / 2 + 8, frame.right - size.width / 2 - 8)),
        sea.dy,
      );
      final spots = [
        for (final dy in const [0.0, 30.0, -30.0, 60.0])
          Rect.fromCenter(
              center: near + Offset(0, dy),
              width: size.width,
              height: size.height),
      ].where((box) =>
          box.top > frame.top - 24 &&
          box.bottom < frame.bottom + 20 &&
          space.isFree(box));
      if (spots.isEmpty) continue;
      final box = spots.first;
      space.take(box);
      canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(14)),
          Paint()..color = const Color(0xE8FFFFFF));
      texts
        ..paintIcon(
            canvas,
            weatherIcon(weather),
            box.centerLeft + const Offset(18, 0),
            17,
            weather.isBad
                ? const Color(0xFF2F6E95)
                : weather == WeatherCondition.clear
                    ? const Color(0xFFD65200)
                    : const Color(0xFF5D605B))
        ..paint(canvas, text, box.center + const Offset(10, 0), 12,
            const Color(0xFF31312C));
    }
  }

  /// 머무는 동안에는 번호를 가리지 않는 옆자리에 선다.
  ({Offset foot, double size})? _placeMascot(
      JourneyMoment moment, List<_Mark> marks, _Space space) {
    if (scene.guide != null) return null;
    ({Offset foot, double size}) person;
    if (moment.move != null) {
      person = (foot: view.locate(moment.point), size: 48);
    } else {
      final mark = marks.firstWhere((mark) => mark.pin?.index == moment.stop);
      final beside = [
        Offset(0, 3 - mark.radius),
        Offset(-mark.radius - 15, 16),
        Offset(mark.radius + 15, 16),
        Offset(0, mark.radius + 40),
      ].map((offset) => mark.spot + offset).where((foot) =>
          foot.dx > 20 &&
          foot.dx < view.frame.right - 20 &&
          space.isFree(
              Rect.fromLTRB(
                  foot.dx - 15, foot.dy - 34, foot.dx + 15, foot.dy - 6),
              gap: 0));
      person = (
        foot: beside.firstOrNull ?? mark.spot + Offset(0, 3 - mark.radius),
        size: 38,
      );
    }
    final (:foot, :size) = person;
    space.take(Rect.fromLTRB(
        foot.dx - 15, foot.dy - size + 4, foot.dx + 15, foot.dy));
    return person;
  }

  void _paintMascot(Canvas canvas, ({Offset foot, double size}) person,
      JourneyMoment moment) {
    final image = mascot?.image;
    final (:foot, :size) = person;
    final moving = moment.move != null && moment.move != JourneyMove.waiting;
    if (moment.move != null) {
      canvas.drawOval(
          Rect.fromCenter(
              center: foot + const Offset(0, 2), width: 26, height: 7),
          Paint()..color = const Color(0x3337503D));
    }
    if (image == null) return;
    // 하루의 시각에서 걸음을 정하면 따로 도는 시계가 없어도 된다
    final step = time.value.millisecondsSinceEpoch / 60000;
    canvas
      ..save()
      ..translate(
          foot.dx, foot.dy - (moving ? math.sin(step * 1.1).abs() * 5 : 0))
      ..rotate(moving ? math.sin(step * 1.1) * 0.13 : 0)
      ..scale(moment.eastward ? 1 : -1, 1)
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        // 그림에서 발은 아래에서 5% 위에 있다
        Rect.fromLTWH(-size / 2, -size * 0.95, size, size),
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }
}

/// 지도에 놓을 표시 하나. [spot]은 겹치지 않게 밀려난 자리다.
class _Mark {
  _Mark({
    required this.at,
    required this.radius,
    required this.color,
    required this.name,
    this.pin,
  }) : spot = at;

  final Offset at;
  final double radius;
  final Color color;
  final String name;

  /// 정류장이면 null이다.
  final MapPin? pin;
  Offset spot;

  Rect get bounds => Rect.fromCircle(center: spot, radius: radius);
}

/// 이미 무언가 놓인 자리.
class _Space {
  final _taken = <Rect>[];

  bool isFree(Rect box, {double gap = 2}) =>
      !_taken.any((taken) => taken.inflate(gap).overlaps(box));

  void take(Rect box) => _taken.add(box);
}

enum _Target { pin, detour, leg }

/// 마지막으로 그린 자리. 누른 곳이 무엇인지 찾는 데 쓴다.
class _Targets {
  final _spots = <(_Target, int, Offset)>[];
  final _lines = <(int, List<Offset>)>[];

  void clear() {
    _spots.clear();
    _lines.clear();
  }

  void add(_Target target, int index, Offset at) =>
      _spots.add((target, index, at));
  void addLine(int index, List<Offset> line) => _lines.add((index, line));

  (_Target, int)? at(Offset position) {
    (_Target, int)? found;
    var nearest = 26.0;
    for (final (target, index, spot) in _spots) {
      final distance = (spot - position).distance;
      if (distance < nearest) {
        nearest = distance;
        found = (target, index);
      }
    }
    if (found != null) return found;
    nearest = 16;
    for (final (index, line) in _lines) {
      for (var i = 0; i + 1 < line.length; i++) {
        final distance = _distanceTo(position, line[i], line[i + 1]);
        if (distance < nearest) {
          nearest = distance;
          found = (_Target.leg, index);
        }
      }
    }
    return found;
  }

  static double _distanceTo(Offset point, Offset from, Offset to) {
    final along = to - from;
    final length = along.distanceSquared;
    final t = length == 0
        ? 0.0
        : (((point - from).dx * along.dx + (point - from).dy * along.dy) /
                length)
            .clamp(0.0, 1.0);
    return (from + along * t - point).distance;
  }
}

/// 지도를 끄는 동안 글자를 매번 다시 짜지 않게 모아 둔다.
class _TextCache {
  final _painters = <Object, TextPainter>{};

  void clear() {
    for (final painter in _painters.values) {
      painter.dispose();
    }
    _painters.clear();
  }

  TextPainter _of(String text, double size, Color color, FontWeight weight,
      {bool isNumber = false, bool isOutline = false}) {
    if (_painters.length > 400) clear();
    return _painters[(text, size, color, weight, isNumber, isOutline)] ??=
        TextPainter(
      text: TextSpan(
        text: text,
        style: (isNumber ? GoogleFonts.montserrat : GoogleFonts.notoSansKr)(
          fontSize: size,
          fontWeight: weight,
          color: isOutline ? null : color,
          foreground: isOutline
              ? (Paint()
                ..color = const Color(0xEEFFFFFF)
                ..style = PaintingStyle.stroke
                ..strokeJoin = StrokeJoin.round
                ..strokeWidth = 4)
              : null,
          height: 1.2,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 180);
  }

  Rect boundsOf(String text, Offset center, double size, FontWeight weight) {
    final painter = _of(text, size, _ink, weight);
    return Rect.fromCenter(
        center: center, width: painter.width, height: painter.height);
  }

  void paint(Canvas canvas, String text, Offset center, double size,
      Color color,
      {FontWeight weight = FontWeight.w700,
      bool outlined = false,
      bool isNumber = false}) {
    void draw(TextPainter painter) => painter.paint(
        canvas, center - Offset(painter.width / 2, painter.height / 2));
    if (outlined) draw(_of(text, size, color, weight, isOutline: true));
    draw(_of(text, size, color, isNumber ? FontWeight.w800 : weight,
        isNumber: isNumber));
  }

  void paintIcon(
      Canvas canvas, IconData icon, Offset center, double size, Color color) {
    final painter = _painters[(icon, size, color)] ??= TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: color,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  }
}

/// 꺾인 곳을 한 번 깎아 둥글린다.
List<Offset> _rounded(List<Offset> path, {bool closed = false}) {
  if (path.length < 3) return path;
  final last = closed ? path.length : path.length - 1;
  return [
    if (!closed) path.first,
    for (var i = 0; i < last; i++)
      if (path[(i + 1) % path.length] case final next) ...[
        Offset.lerp(path[i], next, 0.25)!,
        Offset.lerp(path[i], next, 0.75)!,
      ],
    if (!closed) path.last,
  ];
}

/// 지역 날씨를 적는 앞바다. 한라산을 원점으로 하는 km 좌표다.
const _seaBeside = {
  WeatherZone.north: Offset(1.5, 23.3),
  WeatherZone.east: Offset(39.1, -1.1),
  WeatherZone.south: Offset(6.6, -18.2),
  WeatherZone.west: Offset(-39.5, -11),
};

String _hallasanName(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '한라산',
      AppLanguage.en => 'Hallasan',
      AppLanguage.ja => '漢拏山',
      AppLanguage.zh => '汉拿山',
    };

/// [AppLanguage] 순서대로 적은 마을 이름
const _towns = <({GeoPoint point, List<String> names})>[
  (point: (lat: 33.4996, lng: 126.5312), names: ['제주시', 'Jeju City', '済州市', '济州市']),
  (point: (lat: 33.4627, lng: 126.3290), names: ['애월', 'Aewol', '涯月', '涯月']),
  (point: (lat: 33.4110, lng: 126.2660), names: ['한림', 'Hallim', '翰林', '翰林']),
  (point: (lat: 33.2190, lng: 126.2510), names: ['모슬포', 'Moseulpo', '摹瑟浦', '摹瑟浦']),
  (point: (lat: 33.2540, lng: 126.4120), names: ['중문', 'Jungmun', '中文', '中文']),
  (point: (lat: 33.2540, lng: 126.5600), names: ['서귀포', 'Seogwipo', '西帰浦', '西归浦']),
  (point: (lat: 33.2800, lng: 126.7190), names: ['남원', 'Namwon', '南元', '南元']),
  (point: (lat: 33.3270, lng: 126.8320), names: ['표선', 'Pyoseon', '表善', '表善']),
  (point: (lat: 33.4380, lng: 126.9130), names: ['성산', 'Seongsan', '城山', '城山']),
  (point: (lat: 33.5230, lng: 126.8540), names: ['세화', 'Sehwa', '細花', '细花']),
  (point: (lat: 33.5400, lng: 126.6700), names: ['함덕', 'Hamdeok', '咸徳', '咸德']),
  (point: (lat: 33.5055, lng: 126.9530), names: ['우도', 'Udo', '牛島', '牛岛']),
];
