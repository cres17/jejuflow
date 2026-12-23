import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/jeju_outline.dart';
import '../../core/models/forecast.dart';
import '../../core/models/weather.dart' show WeatherCondition;
import '../../core/utils/flow_planner.dart';
import '../../core/utils/jeju_map_projection.dart';
import '../../core/utils/jeju_travel.dart';
import '../../core/utils/journey.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/widgets/jejuflow_logo.dart';

const _ink = Color(0xFF1C1C18);
const _ink2 = Color(0xFF444844);
const _green = Color(0xFF37503D);
const _orange = Color(0xFFFF660D);
const _clearLine = Color(0xFFFFC08F);
const _wetLine = Color(0xFF9CC3DE);
const _unknownLine = Color(0xFFE0DDD5);

/// 귤이 하루 동선을 따라 걷는 지도. 해를 끌면 그 시각의 위치와 네 지역의 날씨를 보여 준다.
class ClearPathMap extends StatefulWidget {
  const ClearPathMap({
    super.key,
    required this.plan,
    required this.forecasts,
    required this.lang,
    required this.nameOf,
    this.onStopChanged,
  });

  final List<DayPlanItem> plan;
  final Map<WeatherZone, ZoneForecast> forecasts;
  final AppLanguage lang;
  final String Function(DayPlanItem item) nameOf;

  /// 머물거나 가고 있는 장소의 순번이 바뀔 때
  final ValueChanged<int>? onStopChanged;

  @override
  State<ClearPathMap> createState() => _ClearPathMapState();
}

class _ClearPathMapState extends State<ClearPathMap>
    with SingleTickerProviderStateMixin {
  /// 처음부터 끝까지 이어 볼 때 걸리는 시간(초)
  static const _playSeconds = 9.0;
  static const _outlookSteps = 48;

  late final Ticker _ticker = createTicker(_tick);

  /// 구름과 걸음이 움직이는 시간(초)
  final _clock = ValueNotifier<double>(0);
  Duration _last = Duration.zero;
  late Journey _journey;
  late DateTime _from;
  late DateTime _until;
  late DateTime _time;

  /// 해가 지나는 길을 나눈 칸마다, 그 시각에 있을 곳의 날씨
  late List<WeatherCondition?> _outlook;
  int? _stop;
  bool _playing = false;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _prepare();
    _time = _startingTime();
    // 처음 보이는 장소도 목록에 표시한다
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted) _notifyStop();
    });
  }

  @override
  void didUpdateWidget(ClearPathMap old) {
    super.didUpdateWidget(old);
    if (old.plan == widget.plan && old.forecasts == widget.forecasts) return;
    _prepare();
    _time = _clamp(_time);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still && _ticker.isActive) {
      _ticker.stop();
    } else if (!still && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  void _prepare() {
    _journey = Journey(widget.plan);
    final first = widget.plan.first.arrival;
    final last = widget.plan.last.departure;
    final day = DateTime(first.year, first.month, first.day);
    final morning = day.add(const Duration(hours: 8));
    final evening = day.add(const Duration(hours: 20));
    _from = first.isBefore(morning)
        ? DateTime(first.year, first.month, first.day, first.hour)
        : morning;
    _until = last.isAfter(evening) ? last : evening;
    final span = _until.difference(_from) ~/ (_outlookSteps * 2);
    _outlook = [
      for (var i = 0; i < _outlookSteps; i++)
        _conditionAt(_from.add(span * (2 * i + 1))),
    ];
  }

  DateTime _clamp(DateTime time) => time.isBefore(_from)
      ? _from
      : time.isAfter(_until)
          ? _until
          : time;

  /// 오늘 일정이면 지금, 아니면 첫 장소에서 시작한다.
  DateTime _startingTime() {
    final now = DateTime.now();
    return DateUtils.isSameDay(now, _from)
        ? _clamp(now)
        : widget.plan.first.arrival;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = elapsed;
    if (_playing) {
      final span = _until.difference(_from).inMicroseconds;
      final next =
          _time.add(Duration(microseconds: (span * dt / _playSeconds).round()));
      setState(() {
        _time = _clamp(next);
        if (!_time.isBefore(_until)) _playing = false;
      });
      _notifyStop();
    }
    _clock.value += dt;
  }

  void _play() {
    // 움직임을 줄이도록 설정했으면 이어 보는 대신 다음 장소로 건너뛴다
    if (MediaQuery.disableAnimationsOf(context)) {
      final next =
          _journey.stops.where((stop) => stop.arrival.isAfter(_time)).firstOrNull;
      return _moveTo(next?.arrival ?? _journey.stops.first.arrival);
    }
    setState(() {
      _playing = !_playing;
      if (_playing && !_time.isBefore(_until)) _time = _from;
    });
  }

  void _moveTo(DateTime time) {
    setState(() {
      _playing = false;
      _time = _clamp(time);
    });
    _notifyStop();
  }

  void _notifyStop() {
    final stop = _journey.at(_time)?.stop;
    if (stop == null || stop == _stop) return;
    _stop = stop;
    widget.onStopChanged?.call(stop);
  }

  void _dragTo(double dx, _Layout layout) {
    final ratio = ((dx - layout.arcLeft) / layout.arcWidth).clamp(0.0, 1.0);
    final minutes = _until.difference(_from).inMinutes * ratio;
    _moveTo(_from.add(Duration(minutes: minutes.round())));
  }

  /// 지도의 번호를 누르면 그 장소에 도착한 시각으로 간다.
  void _tapAt(Offset position, _Layout layout) {
    for (final stop in _journey.stops) {
      if ((layout.project(stop.point) - position).distance < 24) {
        return _moveTo(stop.arrival);
      }
    }
    if (position.dy > layout.mapHeight) _dragTo(position.dx, layout);
  }

  /// [time]에 있을 곳의 날씨
  WeatherCondition? _conditionAt(DateTime time) {
    final moment = _journey.at(time);
    if (moment == null) return null;
    return widget.forecasts[WeatherZone.of(moment.point)]?.at(time)?.condition;
  }

  /// 예: '13:00 애월해안, 맑음'
  String _describe(DateTime time) {
    final clock = DateFormat('HH:mm').format(time);
    final moment = _journey.at(time);
    if (moment == null) return clock;
    final name = widget.nameOf(widget.plan[moment.stop]);
    final condition = _conditionAt(time);
    return [
      '$clock ${moment.arrived ? name : _nextLabel(widget.lang, name)}',
      if (condition != null) weatherLabelFor(widget.lang, condition),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final moment = _journey.at(_time);
    final description = _describe(_time);
    final later = _clamp(_time.add(const Duration(hours: 1)));
    final earlier = _clamp(_time.subtract(const Duration(hours: 1)));
    final here = _conditionAt(_time);
    final conditions = {
      for (final zone in WeatherZone.values)
        if (widget.forecasts[zone]?.at(_time) case final hour?)
          zone: hour.condition,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: LayoutBuilder(builder: (context, box) {
            final layout = _Layout(box.maxWidth);
            return Semantics(
              container: true,
              slider: true,
              label: _mapLabel(widget.lang),
              value: description,
              increasedValue: _describe(later),
              decreasedValue: _describe(earlier),
              onIncrease: () => _moveTo(later),
              onDecrease: () => _moveTo(earlier),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTapUp: (details) => _tapAt(details.localPosition, layout),
                onHorizontalDragStart: (details) {
                  _dragging = true;
                  _dragTo(details.localPosition.dx, layout);
                },
                onHorizontalDragUpdate: (details) =>
                    _dragTo(details.localPosition.dx, layout),
                onHorizontalDragEnd: (_) => setState(() => _dragging = false),
                onHorizontalDragCancel: () => setState(() => _dragging = false),
                child: SizedBox(
                  height: layout.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _SeaPainter(
                                clock: _clock,
                                layout: layout,
                                gloomy: here?.isBad ?? false),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _LandPainter(
                              layout: layout,
                              stops: _journey.stops,
                              conditions: conditions,
                              outlook: _outlook,
                              time: _time,
                              from: _from,
                              until: _until,
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _CloudPainter(
                                clock: _clock,
                                layout: layout,
                                conditions: conditions),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _StopsPainter(
                              layout: layout,
                              stops: _journey.stops,
                              current: moment?.stop),
                        ),
                      ),
                      if (moment != null)
                        _Walker(
                          clock: _clock,
                          foot: layout.project(moment.point),
                          walking: moment.walking && (_playing || _dragging),
                          eastward: moment.eastward,
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            IconButton(
              onPressed: _journey.stops.isEmpty ? null : _play,
              tooltip: _playing
                  ? _pauseLabel(widget.lang)
                  : _playLabel(widget.lang),
              color: _orange,
              iconSize: 30,
              icon: Icon(_playing
                  ? Icons.pause_circle_filled_rounded
                  : Icons.play_circle_fill_rounded),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _summary(),
                    style: GoogleFonts.inter(fontSize: 12, color: _ink2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 하루 동안 비를 맞는 곳의 수. 예보가 없으면 그 이유를 적는다.
  String _summary() {
    if (widget.forecasts.isEmpty) return _noForecastLabel(widget.lang);
    var known = false;
    var wet = 0;
    for (final item in widget.plan) {
      final weather = weatherDuring(item, widget.forecasts);
      if (weather == null) continue;
      known = true;
      if (item.isOutdoor == true && weather.condition.isBad) wet++;
    }
    return known ? _wetLabel(widget.lang, wet) : _tooEarlyLabel(widget.lang);
  }
}

/// 너비에 맞춘 지도와 해의 길. 섬의 비율을 지킨다.
class _Layout {
  const _Layout(this.width);

  final double width;

  // 지도 그림에서 섬이 놓인 범위
  static const _left = 150.0;
  static const _visible = 1165.0;
  static const _top = 310.0;
  static const _bottom = 760.0;

  double get _scale => width / _visible;
  double get _skyHeight => 50;
  double get mapHeight => _skyHeight + (_bottom - _top) * _scale + 26;
  double get height => mapHeight + 82;
  double get arcLeft => 40;
  double get arcWidth => width - arcLeft * 2;
  double get arcBase => mapHeight + 52;

  Offset fromArt(Offset art) => Offset(
      (art.dx - _left) * _scale, _skyHeight + (art.dy - _top) * _scale);

  Offset project(GeoPoint point) =>
      fromArt(projectJejuLatLng(point.lat, point.lng, jejuMapSize));

  /// 아침에서 저녁까지 [ratio]만큼 지난 해의 자리
  Offset sun(double ratio) => Offset(
      arcLeft + arcWidth * ratio, arcBase - 34 * math.sin(math.pi * ratio));
}

class _Walker extends StatelessWidget {
  const _Walker({
    required this.clock,
    required this.foot,
    required this.walking,
    required this.eastward,
  });

  static const _size = 58.0;

  final ValueNotifier<double> clock;
  final Offset foot;
  final bool walking;
  final bool eastward;

  @override
  Widget build(BuildContext context) => Positioned(
        left: foot.dx - _size / 2,
        // 그림에서 발은 아래에서 7% 위에 있다
        top: foot.dy - _size * 0.93,
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: clock,
            child: const JejuFlowLogo(size: _size, decorative: true),
            builder: (_, child) {
              final step = clock.value * 9;
              final hop = walking
                  ? math.sin(step).abs() * 6
                  : math.sin(clock.value * 1.6).abs() * 1.5;
              final lean =
                  walking ? math.sin(step) * 0.13 : math.sin(clock.value) * 0.03;
              return Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.translationValues(0, -hop, 0)
                  ..rotateZ(lean)
                  ..multiply(
                      Matrix4.diagonal3Values(eastward ? 1 : -1, 1, 1)),
                child: child,
              );
            },
          ),
        ),
      );
}

/// 하늘과 잔잔한 바다. 귤이 있는 곳의 날씨가 나쁘면 흐려진다.
class _SeaPainter extends CustomPainter {
  _SeaPainter({
    required this.clock,
    required this.layout,
    required this.gloomy,
  }) : super(repaint: clock);

  final ValueNotifier<double> clock;
  final _Layout layout;
  final bool gloomy;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xFFF6F3ED));
    final sea = Path()..lineTo(size.width, 0);
    for (var x = size.width; x > -6; x -= 6) {
      final wave = math.sin(x / size.width * math.pi * 2.3 + clock.value * 0.7);
      sea.lineTo(x, layout.mapHeight - 6 + 4 * wave);
    }
    canvas.drawPath(
      sea..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: gloomy
              ? const [Color(0xFFDEE5E5), Color(0xFFD3E0E0), Color(0xFFBCD8D6)]
              : const [Color(0xFFFFE7C4), Color(0xFFE0F0E4), Color(0xFFBFE0D8)],
          stops: const [0, 0.36, 1],
        ).createShader(Rect.fromLTWH(0, 0, size.width, layout.mapHeight)),
    );
  }

  @override
  bool shouldRepaint(_SeaPainter old) =>
      old.gloomy != gloomy || old.layout.width != layout.width;
}

/// 섬과 동선, 시각을 고르는 해의 길. 시각이 바뀔 때만 다시 그린다.
class _LandPainter extends CustomPainter {
  const _LandPainter({
    required this.layout,
    required this.stops,
    required this.conditions,
    required this.outlook,
    required this.time,
    required this.from,
    required this.until,
  });

  final _Layout layout;
  final List<JourneyStop> stops;

  /// [time]의 지역별 날씨. 예보가 없는 지역은 빠져 있다.
  final Map<WeatherZone, WeatherCondition> conditions;
  final List<WeatherCondition?> outlook;
  final DateTime time;
  final DateTime from;
  final DateTime until;

  @override
  void paint(Canvas canvas, Size size) {
    _paintIsland(canvas);
    _paintRoad(canvas);
    _paintSunPath(canvas);
  }

  @override
  bool shouldRepaint(_LandPainter old) =>
      old.time != time ||
      old.stops != stops ||
      old.outlook != outlook ||
      old.layout.width != layout.width;

  Path _shape(List<Offset> outline) =>
      Path()..addPolygon([for (final p in outline) layout.fromArt(p)], true);

  void _paintIsland(Canvas canvas) {
    const land = Color(0xFFF8F4E8);
    final coast = Paint()
      ..color = land
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    for (final outline in [jejuOutline, udoOutline]) {
      final shape = _shape(outline);
      canvas
        ..drawPath(shape.shift(const Offset(0, 5)),
            Paint()..color = const Color(0xFF8FBFB2))
        ..drawPath(shape, Paint()..color = land)
        ..drawPath(shape, coast);
    }
    canvas
      ..save()
      ..clipPath(_shape(jejuOutline));
    for (final MapEntry(key: zone, value: condition) in conditions.entries) {
      final tint = switch (condition) {
        WeatherCondition.clear => const Color(0xE0FFCE80),
        WeatherCondition.cloudy => const Color(0x66C9D3D6),
        _ => const Color(0xD0A9C6D6),
      };
      final center = layout.project(zone.point);
      final radius = layout.width * 0.27;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [tint, tint.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }
    // 한라산
    final peak = layout.project((lat: 33.3617, lng: 126.5292));
    final w = layout.width * 0.105;
    canvas
      ..drawOval(
          Rect.fromCenter(center: peak, width: w * 3.1, height: w * 1.35),
          Paint()..color = const Color(0xFFBFD8B4))
      ..drawPath(
        Path()
          ..moveTo(peak.dx - w, peak.dy + w * 0.3)
          ..quadraticBezierTo(peak.dx - w * 0.35, peak.dy - w * 0.62,
              peak.dx - w * 0.17, peak.dy - w * 0.6)
          ..quadraticBezierTo(peak.dx, peak.dy - w * 0.48, peak.dx + w * 0.17,
              peak.dy - w * 0.6)
          ..quadraticBezierTo(peak.dx + w * 0.35, peak.dy - w * 0.62,
              peak.dx + w, peak.dy + w * 0.3)
          ..quadraticBezierTo(
              peak.dx, peak.dy + w * 0.46, peak.dx - w, peak.dy + w * 0.3),
        Paint()..color = const Color(0xFF93B98D),
      )
      ..restore();
  }

  void _paintRoad(Canvas canvas) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final stop in stops) {
      final path = Path()
        ..addPolygon([for (final p in stop.path) layout.project(p)], false);
      canvas.drawPath(
          path,
          line
            ..color = const Color(0xFFFFB685)
            ..strokeWidth = 7);
      // 로고의 길처럼 가운데에 점선을 놓는다
      for (final metric in path.computeMetrics()) {
        for (var at = 3.0; at < metric.length; at += 8) {
          final dot = metric.getTangentForOffset(at);
          if (dot == null) continue;
          canvas.drawCircle(dot.position, 1.3, Paint()..color = _orange);
        }
      }
    }
  }

  /// 해를 끄는 길. 그 시각에 있을 곳의 날씨로 칠한다.
  void _paintSunPath(Canvas canvas) {
    final line = Paint()
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;
    for (final (i, condition) in outlook.indexed) {
      canvas.drawLine(
        layout.sun(i / outlook.length),
        layout.sun((i + 1) / outlook.length),
        line
          ..color = condition == null
              ? _unknownLine
              : condition.isBad
                  ? _wetLine
                  : _clearLine,
      );
    }
    final sun = layout.sun(time.difference(from).inSeconds /
        until.difference(from).inSeconds);
    canvas
      ..drawCircle(sun, 21, Paint()..color = _orange.withValues(alpha: 0.2))
      ..drawCircle(sun, 15, Paint()..color = _orange);
    _drawText(canvas, '${time.hour}', sun, 12, Colors.white);
    for (final (at, x) in [(from, layout.sun(0).dx), (until, layout.sun(1).dx)]) {
      _drawText(canvas, DateFormat('HH:mm').format(at),
          Offset(x, layout.arcBase + 20), 11, const Color(0xFF63665F));
    }
  }
}

/// 장소의 번호. 구름에 가리지 않게 따로 그린다.
class _StopsPainter extends CustomPainter {
  const _StopsPainter({
    required this.layout,
    required this.stops,
    required this.current,
  });

  final _Layout layout;
  final List<JourneyStop> stops;
  final int? current;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stop in stops) {
      final center = layout.project(stop.point);
      canvas
        ..drawCircle(center, 11, Paint()..color = Colors.white)
        ..drawCircle(center, 8.5,
            Paint()..color = stop.index == current ? _orange : _green);
      _drawText(canvas, '${stop.index + 1}', center, 10, Colors.white);
    }
  }

  @override
  bool shouldRepaint(_StopsPainter old) =>
      old.stops != stops ||
      old.current != current ||
      old.layout.width != layout.width;
}

/// 네 지역 위의 구름과 비. 맑은 곳에는 그리지 않는다.
class _CloudPainter extends CustomPainter {
  _CloudPainter({
    required this.clock,
    required this.layout,
    required this.conditions,
  }) : super(repaint: clock);

  final ValueNotifier<double> clock;
  final _Layout layout;
  final Map<WeatherZone, WeatherCondition> conditions;

  @override
  void paint(Canvas canvas, Size size) {
    for (final MapEntry(key: zone, value: condition) in conditions.entries) {
      if (condition == WeatherCondition.clear) continue;
      _paintCloud(canvas, layout.project(zone.point), condition,
          clock.value + zone.index * 1.7);
    }
  }

  @override
  bool shouldRepaint(_CloudPainter old) =>
      !mapEquals(old.conditions, conditions) ||
      old.layout.width != layout.width;

  void _paintCloud(
      Canvas canvas, Offset at, WeatherCondition condition, double t) {
    final rainy = condition == WeatherCondition.rain ||
        condition == WeatherCondition.storm;
    final color = switch (condition) {
      WeatherCondition.storm => const Color(0xFF8496A3),
      WeatherCondition.rain => const Color(0xFFA3B6C2),
      _ => const Color(0xFFDDE5E8),
    };
    canvas
      ..save()
      // 가장자리에 있는 지역의 구름도 잘리지 않게 한다
      ..translate(
          at.dx.clamp(38, layout.width - 38) + 5 * math.sin(t * 0.5),
          at.dy - 30)
      ..scale(0.82);
    if (rainy) {
      for (var i = 0; i < 6; i++) {
        final fall = (t * 1.1 + i * 0.37) % 1;
        final x = -27.0 + i * 11 - fall * 5;
        final y = 10 + fall * 32;
        canvas.drawLine(
          Offset(x, y),
          Offset(x - 2.4, y + 8),
          Paint()
            ..color = const Color(0xFF5C9CC9)
                .withValues(alpha: (1 - fall) * math.min(1, fall * 5))
            ..strokeWidth = 2.6
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    final fill = Paint()..color = color;
    canvas
      ..drawOval(
          Rect.fromCenter(center: const Offset(-17, 0), width: 42, height: 30),
          fill)
      ..drawOval(
          Rect.fromCenter(center: const Offset(17, 1), width: 40, height: 28),
          fill)
      ..drawOval(
          Rect.fromCenter(center: const Offset(0, -9), width: 44, height: 38),
          fill)
      ..drawRRect(
          RRect.fromLTRBR(-37, 0, 37, 16, const Radius.circular(8)), fill);
    if (condition == WeatherCondition.windy) {
      final gust = Paint()
        ..color = const Color(0xFF6F98A8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 2; i++) {
        final x = 4 * math.sin(t * 2 + i);
        canvas.drawPath(
          Path()
            ..moveTo(-30 + x, 24.0 + i * 9)
            ..quadraticBezierTo(-6 + x, 18.0 + i * 9, 12 + x, 24.0 + i * 9)
            ..quadraticBezierTo(24 + x, 28.0 + i * 9, 32 + x, 22.0 + i * 9),
          gust,
        );
      }
    }
    canvas.restore();
  }
}

void _drawText(
    Canvas canvas, String text, Offset center, double size, Color color) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: GoogleFonts.montserrat(
          fontSize: size, fontWeight: FontWeight.w800, color: color),
    ),
    textDirection: ui.TextDirection.ltr,
  )..layout();
  painter
    ..paint(canvas, center - Offset(painter.width / 2, painter.height / 2))
    ..dispose();
}

String _mapLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '하루 동선 지도',
      AppLanguage.en => 'Map of the day',
      AppLanguage.ja => '一日のルート地図',
      AppLanguage.zh => '一日路线图',
    };

String _playLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '하루 따라가 보기',
      AppLanguage.en => 'Play the day',
      AppLanguage.ja => '一日をたどる',
      AppLanguage.zh => '播放一天的行程',
    };

String _pauseLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '멈추기',
      AppLanguage.en => 'Pause',
      AppLanguage.ja => '止める',
      AppLanguage.zh => '暂停',
    };

String _nextLabel(AppLanguage lang, String name) => switch (lang) {
      AppLanguage.ko => '다음은 $name',
      AppLanguage.en => 'Next: $name',
      AppLanguage.ja => '次は$name',
      AppLanguage.zh => '下一站：$name',
    };

String _wetLabel(AppLanguage lang, int count) => switch (lang) {
      AppLanguage.ko => count == 0 ? '비 맞는 곳 없음' : '비 맞는 곳 $count곳',
      AppLanguage.en => count == 0 ? 'No wet stops' : '$count wet stop${count > 1 ? 's' : ''}',
      AppLanguage.ja => count == 0 ? '雨の心配なし' : '雨に当たる場所 $countか所',
      AppLanguage.zh => count == 0 ? '不会淋雨' : '$count处会淋雨',
    };

String _tooEarlyLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '예보는 사흘 전부터',
      AppLanguage.en => 'Forecast from 3 days before',
      AppLanguage.ja => '予報は3日前から',
      AppLanguage.zh => '提前三天有预报',
    };

String _noForecastLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '날씨 정보 없음',
      AppLanguage.en => 'Weather unavailable',
      AppLanguage.ja => '天気情報なし',
      AppLanguage.zh => '暂无天气信息',
    };
