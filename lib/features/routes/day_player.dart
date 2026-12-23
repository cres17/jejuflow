import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/constants/colors.dart';
import '../../core/models/forecast.dart';
import '../../core/models/weather.dart' show WeatherCondition;
import '../../core/utils/journey.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import 'day_labels.dart';

/// 하루를 이어 보는 작은 창. 시각 띠를 끌면 그때 어디에서 무엇을 하는지와 날씨를 알려 준다.
class DayPlayer extends StatefulWidget {
  const DayPlayer({
    super.key,
    required this.plan,
    required this.journey,
    required this.forecasts,
    required this.colorOf,
    required this.nameOf,
    required this.lang,
    required this.time,
    required this.onStopChanged,
    required this.onClose,
  });

  final List<DayPlanItem> plan;
  final Journey journey;
  final Map<WeatherZone, ZoneForecast> forecasts;
  final Color Function(DayPlanItem item) colorOf;
  final String Function(DayPlanItem item) nameOf;
  final AppLanguage lang;

  /// 지도와 함께 쓰는 시각
  final ValueNotifier<DateTime> time;

  /// 머물거나 가고 있는 장소의 순번이 바뀔 때
  final ValueChanged<int> onStopChanged;
  final VoidCallback onClose;

  @override
  State<DayPlayer> createState() => _DayPlayerState();
}

class _DayPlayerState extends State<DayPlayer>
    with SingleTickerProviderStateMixin {
  /// 처음부터 끝까지 이어 볼 때 걸리는 시간(초)
  static const _playSeconds = 11.0;
  static const _weatherSteps = 48;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  late DateTime _from;
  late DateTime _until;

  /// 시각 띠를 나눈 칸마다, 그 시각에 있을 곳의 날씨가 나쁜지
  late List<bool> _rough;
  int? _stop;

  bool get _playing => _ticker.isActive;

  @override
  void initState() {
    super.initState();
    _prepare();
    widget.time.addListener(_followStop);
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _followStop();
      if (!MediaQuery.disableAnimationsOf(context)) _play();
    });
  }

  @override
  void didUpdateWidget(DayPlayer old) {
    super.didUpdateWidget(old);
    if (old.plan != widget.plan || old.forecasts != widget.forecasts) {
      _prepare();
    }
  }

  @override
  void dispose() {
    widget.time.removeListener(_followStop);
    _ticker.dispose();
    super.dispose();
  }

  void _prepare() {
    final first = widget.plan.first.arrival;
    final last = widget.plan.last.departure;
    final day = DateTime(first.year, first.month, first.day);
    final morning = day.add(const Duration(hours: 8));
    final evening = day.add(const Duration(hours: 20));
    _from = first.isBefore(morning)
        ? DateTime(first.year, first.month, first.day, first.hour)
        : morning;
    _until = last.isAfter(evening) ? last : evening;
    final half = _until.difference(_from) ~/ (_weatherSteps * 2);
    _rough = [
      for (var i = 0; i < _weatherSteps; i++)
        _conditionAt(_from.add(half * (2 * i + 1)))?.isBad ?? false,
    ];
  }

  void _followStop() {
    final stop = widget.journey.at(widget.time.value)?.stop;
    if (stop == null || stop == _stop) return;
    _stop = stop;
    widget.onStopChanged(stop);
  }

  void _tick(Duration elapsed) {
    final passed = math.min(0.05, (elapsed - _last).inMicroseconds / 1e6);
    _last = elapsed;
    final span = _until.difference(_from).inMicroseconds;
    final next = widget.time.value
        .add(Duration(microseconds: (span * passed / _playSeconds).round()));
    if (next.isBefore(_until)) {
      widget.time.value = next;
    } else {
      widget.time.value = _until;
      setState(_ticker.stop);
    }
  }

  void _play() {
    // 움직임을 줄이도록 설정했으면 이어 보는 대신 다음 장소로 건너뛴다
    if (MediaQuery.disableAnimationsOf(context)) {
      final stops = widget.journey.stops;
      final next = stops
          .where((stop) => stop.arrival.isAfter(widget.time.value))
          .firstOrNull;
      widget.time.value = (next ?? stops.first).arrival;
      return;
    }
    if (!widget.time.value.isBefore(_until)) widget.time.value = _from;
    _last = Duration.zero;
    setState(() {
      _ticker.start();
    });
  }

  void _moveTo(DateTime time) {
    if (_playing) setState(_ticker.stop);
    widget.time.value = time.isBefore(_from)
        ? _from
        : time.isAfter(_until)
            ? _until
            : time;
  }

  void _dragTo(double x, double width) {
    final ratio = (x / width).clamp(0.0, 1.0);
    _moveTo(_from.add(Duration(
        minutes: (_until.difference(_from).inMinutes * ratio).round())));
  }

  WeatherCondition? _conditionAt(DateTime time) {
    final point = widget.journey.at(time)?.point;
    return point == null
        ? null
        : widget.forecasts[WeatherZone.of(point)]?.at(time)?.condition;
  }

  /// 예: '13:30 260번 버스로 이동 중, 비'
  String _describe(DateTime time) {
    final lang = widget.lang;
    final clock = DateFormat('HH:mm').format(time);
    final moment = widget.journey.at(time);
    if (moment == null) return clock;
    final condition = _conditionAt(time);
    final doing = switch (moment.move) {
      final move? => movingLabel(lang, move, moment.line),
      null when moment.arrived => widget.nameOf(widget.plan[moment.stop]),
      null => beforeFirstLabel(lang),
    };
    return [
      '$clock $doing',
      if (condition != null) weatherLabelFor(lang, condition),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    return Material(
      color: Colors.white,
      elevation: 6,
      shadowColor: const Color(0x401C1C18),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 4, 10),
        child: ValueListenableBuilder(
          valueListenable: widget.time,
          builder: (context, time, _) {
            final description = _describe(time);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton.filled(
                      onPressed: () =>
                          _playing ? setState(_ticker.stop) : _play(),
                      tooltip: _playing ? pauseLabel(lang) : playLabel(lang),
                      style: IconButton.styleFrom(
                          backgroundColor: AppColors.accent),
                      icon: Icon(_playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _track(time, description)),
                    IconButton(
                      onPressed: widget.onClose,
                      tooltip: closeLabel(lang),
                      color: AppColors.text2,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
                  child: ExcludeSemantics(
                    child: Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text1,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _track(DateTime time, String description) {
    const step = Duration(minutes: 30);
    final later = time.add(step);
    final earlier = time.subtract(step);
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        container: true,
        slider: true,
        label: dayTimeLabel(widget.lang),
        value: description,
        increasedValue: _describe(later),
        decreasedValue: _describe(earlier),
        onIncrease: () => _moveTo(later),
        onDecrease: () => _moveTo(earlier),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (details) =>
              _dragTo(details.localPosition.dx, box.maxWidth),
          onHorizontalDragUpdate: (details) =>
              _dragTo(details.localPosition.dx, box.maxWidth),
          child: CustomPaint(
            size: Size(box.maxWidth, 48),
            painter: _TrackPainter(
              plan: widget.plan,
              colorOf: widget.colorOf,
              rough: _rough,
              from: _from,
              until: _until,
              time: time,
            ),
          ),
        ),
      ),
    );
  }
}

/// 머무는 때는 번호가 적힌 칸으로, 가는 때는 가는 선으로 그린다. 비바람은 위에 푸른 띠로 표시한다.
class _TrackPainter extends CustomPainter {
  const _TrackPainter({
    required this.plan,
    required this.colorOf,
    required this.rough,
    required this.from,
    required this.until,
    required this.time,
  });

  static const _middle = 19.0;

  final List<DayPlanItem> plan;
  final Color Function(DayPlanItem item) colorOf;
  final List<bool> rough;
  final DateTime from;
  final DateTime until;
  final DateTime time;

  @override
  void paint(Canvas canvas, Size size) {
    double x(DateTime at) =>
        at.difference(from).inSeconds /
        until.difference(from).inSeconds *
        size.width;
    RRect bar(double left, double right, double height) => RRect.fromLTRBR(
        left,
        _middle - height / 2,
        math.max(left + 3, right),
        _middle + height / 2,
        Radius.circular(height / 3));

    canvas.drawRRect(
        bar(0, size.width, 6), Paint()..color = const Color(0xFFE5E2DC));
    final cell = size.width / rough.length;
    for (final (i, isRough) in rough.indexed) {
      if (!isRough) continue;
      canvas.drawRect(Rect.fromLTWH(cell * i, 1, cell + 0.5, 4),
          Paint()..color = const Color(0xFF8DB9D8));
    }
    for (final (index, item) in plan.indexed) {
      final color = Paint()..color = colorOf(item);
      if (item.setOff case final setOff?) {
        canvas.drawRRect(bar(x(setOff), x(item.arrival), 6), color);
      }
      final box = bar(x(item.arrival), math.min(size.width, x(item.departure)), 24);
      canvas.drawRRect(box, color);
      if (box.width > 11) {
        _write(canvas, '${index + 1}', box.center, 12, Colors.white);
      }
    }
    for (var hour = (from.hour / 3).ceil() * 3;; hour += 3) {
      final at = DateTime(from.year, from.month, from.day, hour);
      if (at.isAfter(until)) break;
      _write(
          canvas,
          '${at.hour}',
          Offset(x(at).clamp(6.0, size.width - 6), 41),
          11,
          AppColors.text3);
    }
    final now = x(time).clamp(0.0, size.width);
    canvas
      ..drawLine(
          Offset(now, 3),
          Offset(now, 35),
          Paint()
            ..color = Colors.white
            ..strokeWidth = 6
            ..strokeCap = StrokeCap.round)
      ..drawLine(
          Offset(now, 3),
          Offset(now, 35),
          Paint()
            ..color = AppColors.text1
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round);
  }

  static void _write(
      Canvas canvas, String text, Offset center, double size, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: GoogleFonts.montserrat(
            fontSize: size, fontWeight: FontWeight.w700, color: color),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(canvas, center - Offset(painter.width / 2, painter.height / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.time != time || old.plan != plan || old.rough != rough;
}
