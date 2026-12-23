import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/colors.dart';
import '../../core/models/weather.dart' show WeatherCondition;

const _dawn = 6.0;
const _dusk = 20.0;

/// 해가 지고 나서는 달을 그리는 시각
const _moonrise = 18.0;

/// 그림을 그리는 기준 크기. 화면에 맞춰 통째로 커지거나 작아진다.
const _board = Size(342, 182);
const _middle = 171.0;
const _horizon = 148.0;
const _reach = Offset(133, 104);

/// 아침부터 저녁까지 해가 지나는 길. 해를 끌면 그 시각을 미리 볼 수 있다.
class SunArc extends StatefulWidget {
  const SunArc({
    super.key,
    required this.hour,
    required this.temperature,
    required this.weatherLabel,
    required this.weather,
    required this.outlook,
    required this.hint,
    required this.semanticLabel,
    required this.onHourChanged,
    required this.onHourChosen,
  });

  /// 24시간으로 센 시각. 예: 13.5는 오후 1시 30분이다.
  final double hour;
  final String temperature;
  final String weatherLabel;

  /// [hour]의 날씨. 모르면 null이고 맑은 해를 그린다.
  final WeatherCondition? weather;

  /// 6시부터 20시까지 시각마다의 날씨. 해가 지나는 길을 이 색으로 칠한다.
  final List<WeatherCondition?> outlook;
  final String hint;
  final String semanticLabel;

  /// 끄는 동안의 시각
  final ValueChanged<double> onHourChanged;

  /// 손을 뗀 시각
  final VoidCallback onHourChosen;

  @override
  State<SunArc> createState() => _SunArcState();
}

class _SunArcState extends State<SunArc> with SingleTickerProviderStateMixin {
  /// 햇살이 한 바퀴 도는 시계
  late final AnimationController _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 48),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _spin.stop();
    } else if (!_spin.isAnimating) {
      _spin.repeat();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  void _dragTo(Offset at) {
    final x = (at.dx - _middle) / _reach.dx;
    final y = (_horizon - at.dy) / _reach.dy;
    // 지평선 아래를 끌면 가까운 쪽 끝에 머문다
    final angle = y < 0 ? (x < 0 ? math.pi : 0.0) : math.atan2(y, x);
    _choose(_dawn + (math.pi - angle) / math.pi * (_dusk - _dawn));
  }

  void _choose(double hour) => widget.onHourChanged(
      ((hour * 2).round() / 2).clamp(_dawn, _dusk));

  void _nudge(double by) {
    _choose(widget.hour + by);
    widget.onHourChosen();
  }

  static String _clock(double hour) {
    final minutes = (hour * 60).round();
    return '${(minutes ~/ 60).toString().padLeft(2, '0')}:'
        '${(minutes % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final hour = widget.hour;
    final clock = _clock(hour);
    final small = GoogleFonts.inter(fontSize: 13, color: AppColors.text2);
    return Semantics(
      container: true,
      slider: true,
      label: widget.semanticLabel,
      value: '$clock ${widget.temperature} ${widget.weatherLabel}',
      increasedValue: _clock(math.min(_dusk, hour + 0.5)),
      decreasedValue: _clock(math.max(_dawn, hour - 0.5)),
      onIncrease: () => _nudge(0.5),
      onDecrease: () => _nudge(-0.5),
      child: ExcludeSemantics(
        child: FittedBox(
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.15,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (details) => _dragTo(details.localPosition),
              onPanUpdate: (details) => _dragTo(details.localPosition),
              onPanEnd: (_) => widget.onHourChosen(),
              onPanCancel: widget.onHourChosen,
              child: SizedBox.fromSize(
                size: _board,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _SunPainter(
                            hour: hour,
                            weather: widget.weather,
                            outlook: widget.outlook,
                            spin: _spin,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 76,
                      child: Text(
                        widget.temperature,
                        style: GoogleFonts.montserrat(
                          fontSize: 46,
                          height: 1,
                          letterSpacing: -1.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text1,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 124,
                      child: Text.rich(
                        TextSpan(children: [
                          TextSpan(
                            text: '$clock  ',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: widget.weatherLabel),
                        ]),
                        style: small.copyWith(color: AppColors.text1),
                      ),
                    ),
                    Positioned(
                      top: 158,
                      left: _middle - _reach.dx - 8,
                      child: Text('${_dawn.round()}', style: small),
                    ),
                    Positioned(
                        top: 158, child: Text(widget.hint, style: small)),
                    Positioned(
                      top: 158,
                      right: _middle - _reach.dx - 8,
                      child: Text('${_dusk.round()}', style: small),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 낮에는 햇살이 천천히 돌고, 뜨고 질 때 붉어지고, 흐리면 구름에 가리고, 밤에는 달이 된다.
class _SunPainter extends CustomPainter {
  _SunPainter({
    required this.hour,
    required this.weather,
    required this.outlook,
    required this.spin,
  }) : super(repaint: spin);

  final double hour;
  final WeatherCondition? weather;
  final List<WeatherCondition?> outlook;
  final Animation<double> spin;

  static Offset _at(double hour) {
    final angle = math.pi * (1 - (hour - _dawn) / (_dusk - _dawn));
    return Offset(_middle + math.cos(angle) * _reach.dx,
        _horizon - math.sin(angle) * _reach.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _paintHill(canvas);
    _paintPath(canvas);
    final isBad = weather?.isBad ?? false;
    canvas.save();
    final sun = _at(hour.clamp(_dawn, _dusk));
    canvas.translate(sun.dx, sun.dy);
    hour >= _moonrise || hour < _dawn
        ? _paintMoon(canvas)
        : _paintSun(canvas, isBad ? 0.8 : 1);
    if (isBad) {
      _paintCloud(canvas, 1.35, const Color(0xFFAEBFCA));
    } else if (weather == WeatherCondition.cloudy) {
      _paintCloud(canvas, 1, const Color(0xF2FFFFFF));
    }
    canvas.restore();
  }

  /// 땅에 누운 한라산
  static void _paintHill(Canvas canvas) {
    canvas
      ..drawPath(
        Path()
          ..moveTo(52, _horizon)
          ..relativeCubicTo(36, -3, 56, -20, 84, -34)
          ..relativeCubicTo(12, -6, 20, -14, 30, -14)
          ..relativeCubicTo(8, 0, 11, 3, 19, 3)
          ..relativeCubicTo(12, 0, 20, 14, 34, 20)
          ..relativeCubicTo(26, 12, 44, 23, 73, 25)
          ..close(),
        Paint()..color = AppColors.accent.withValues(alpha: 0.09),
      )
      ..drawLine(
        Offset(_middle - _reach.dx - 14, _horizon),
        Offset(_middle + _reach.dx + 14, _horizon),
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.25)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
  }

  /// 비바람이 부는 시각은 푸르게 칠한다.
  void _paintPath(Canvas canvas) {
    final paint = Paint()
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var h = _dawn; h < _dusk; h += 0.25) {
      final index = (h - _dawn).floor();
      final rough = index < outlook.length && (outlook[index]?.isBad ?? false);
      canvas.drawLine(
        _at(h),
        _at(math.min(_dusk, h + 0.27)),
        paint
          ..color = rough ? const Color(0xFF8DB9D8) : const Color(0xFFFFB67E),
      );
    }
  }

  void _paintSun(Canvas canvas, double opacity) {
    // 한낮에는 노랗고, 낮게 뜬 해는 붉다
    final height = math.max(0.0, math.sin(math.pi * (hour - 7) / 11));
    final low = 1.0 - math.min(1.0, height * 1.7);
    Color mix(int noon, int dusk) =>
        Color.lerp(Color(noon), Color(dusk), low)!.withValues(alpha: opacity);
    final inner = mix(0xFFFFF2A8, 0xFFFFD9A0);
    final body = mix(0xFFFFC93C, 0xFFFF9A56);
    final edge = mix(0xFFFF9F1C, 0xFFF2603A);
    final ray = mix(0xFFFFAE27, 0xFFFF7F4F);

    _paintGlow(canvas, 40, body.withValues(alpha: 0.55 * opacity));
    canvas
      ..save()
      ..rotate(spin.value * math.pi * 2);
    final fill = Paint()..color = ray;
    final outline = Paint()
      ..color = ray
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    for (var i = 0; i < 12; i++) {
      final (half, tip) = i.isOdd ? (2.7, -28.0) : (3.6, -34.0);
      final shape = Path()
        ..moveTo(-half, -19.5)
        ..quadraticBezierTo(0, tip, half, -19.5)
        ..close();
      canvas
        ..drawPath(shape, fill)
        ..drawPath(shape, outline)
        ..rotate(math.pi / 6);
    }
    canvas.restore();
    const radius = 16.5;
    canvas
      ..drawCircle(
        Offset.zero,
        radius,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.24, -0.32),
            radius: 0.75,
            colors: [inner, body, edge],
            stops: const [0, 0.5, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
      )
      ..drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 12),
        math.pi * 1.14,
        math.pi * 0.29,
        false,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.75 * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );
  }

  static void _paintMoon(Canvas canvas) {
    _paintGlow(canvas, 30, const Color(0x8CFFF6D6));
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 17.5)),
      Path()
        ..addOval(Rect.fromCircle(center: const Offset(10, -7), radius: 14.5)),
    );
    canvas
      ..drawPath(moon, Paint()..color = const Color(0xFFFFF3C9))
      ..drawPath(
          moon,
          Paint()
            ..color = const Color(0xFFF1D98A)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2);
    final star = Paint()..color = Colors.white;
    for (final (x, y, radius) in const [
      (22.0, -16.0, 1.8),
      (27.0, -3.0, 1.3),
      (-24.0, -14.0, 1.3),
    ]) {
      canvas.drawCircle(Offset(x, y), radius, star);
    }
  }

  static void _paintGlow(Canvas canvas, double radius, Color color) =>
      canvas.drawCircle(
        Offset.zero,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [color, color, color.withValues(alpha: 0)],
            stops: const [0, 0.3, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: radius)),
      );

  static void _paintCloud(Canvas canvas, double scale, Color color) {
    canvas
      ..save()
      ..translate(scale > 1 ? 6 : 10, scale > 1 ? 8 : 12)
      ..scale(scale)
      ..drawPath(
        Path()
          ..moveTo(-15, 8)
          ..relativeCubicTo(-7, 0, -8, -10, 0, -11)
          ..relativeCubicTo(1, -9, 14, -11, 18, -3)
          ..relativeCubicTo(6, -5, 16, -1, 15, 6)
          ..relativeCubicTo(8, 1, 8, 8, 1, 8)
          ..close(),
        Paint()..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_SunPainter old) =>
      old.hour != hour || old.weather != weather || old.outlook != outlook;
}
