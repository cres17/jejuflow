import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../core/constants/colors.dart';
import '../../core/models/trip.dart';
import '../../core/utils/jeju_travel.dart';
import '../../providers/app_providers.dart';
import '../flow_labels.dart';
import '../trip_labels.dart';

/// 버스 번호표. 같은 구간을 함께 다니는 버스는 나란히 놓는다.
class BusNumber extends StatelessWidget {
  const BusNumber(this.number, {super.key, required this.color});

  final String number;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Text(
            number,
            style: GoogleFonts.montserrat(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      );
}

/// 이동 방법을 한 줄로 줄인 것. 예: 걷기 5분 › 260 › 걷기 3분
class TripChips extends StatelessWidget {
  const TripChips({
    super.key,
    required this.trip,
    required this.color,
    required this.lang,
  });

  final Trip trip;
  final Color color;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    // 여러 번 갈아타면 짧은 걷기는 빼고 버스 번호만 잇는다
    final steps = [
      for (final step in trip.steps)
        if (step is BusStep ||
            trip.onFoot ||
            (trip.transfers < 2 && step.minutes > 2))
          step,
    ];
    if (steps.isEmpty) {
      return Icon(travelIcon(trip), size: 18, color: AppColors.text2);
    }
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (index, step) in steps.indexed) ...[
          if (index > 0)
            const Icon(Icons.chevron_right_rounded,
                size: 15, color: AppColors.text3),
          switch (step) {
            BusStep(:final lines) => BusNumber(
                lines.take(trip.transfers > 0 ? 1 : 2).join(', '),
                color: color),
            WalkStep(:final minutes) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.directions_walk_rounded,
                      size: 16, color: AppColors.text2),
                  Flexible(
                    child: Text(
                      durationLabel(lang, minutes),
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppColors.text2),
                    ),
                  ),
                ],
              ),
          },
        ],
      ],
    );
  }
}

/// 한 이동의 모든 단계. 어디까지 걸어가 몇 번을 타고 어디서 내리는지 시각과 함께 보여 준다.
class TripSteps extends StatelessWidget {
  const TripSteps({
    super.key,
    required this.trip,
    required this.departure,
    required this.from,
    required this.to,
    required this.lang,
    required this.color,
    this.live = false,
    this.onShow,
  });

  final Trip trip;
  final DateTime departure;

  /// 출발하는 곳과 도착하는 곳의 이름
  final String from;
  final String to;
  final AppLanguage lang;
  final Color color;

  /// 첫 정류장에 곧 오는 버스를 함께 보여 줄지. 지금 나설 이동에만 쓴다.
  final bool live;

  /// 단계를 누르면 그 자리나 길을 지도에서 보여 준다.
  final ValueChanged<List<GeoPoint>>? onShow;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    var clock = departure;
    var before = _Line.none;
    void add({
      required Widget child,
      required _Line after,
      _Node node = _Node.none,
      bool timed = false,
      List<GeoPoint>? shows,
    }) {
      rows.add(_StepRow(
        time: timed ? clock : null,
        above: node == _Node.none ? after : before,
        below: after,
        node: node,
        color: color,
        onTap: shows == null || onShow == null ? null : () => onShow!(shows),
        child: child,
      ));
      before = after;
    }

    final steps = trip.steps;
    final path = trip.path;
    _Line lineOf(TripStep? step) => switch (step) {
          null => trip.isRough ? _Line.walk : _Line.none,
          WalkStep() => _Line.walk,
          BusStep() => _Line.ride,
        };

    add(
      child: _Place(name: from, note: departLabel(lang)),
      node: _Node.place,
      timed: true,
      after: lineOf(steps.firstOrNull),
      shows: path.isEmpty ? null : [path.first],
    );
    if (trip.isRough) {
      add(
        child: _Detail(travelLabel(lang, trip)),
        after: _Line.walk,
        shows: path,
      );
      clock = clock.add(Duration(minutes: trip.minutes));
    }
    var rides = 0;
    for (final (index, step) in steps.indexed) {
      final next = index + 1 < steps.length ? steps[index + 1] : null;
      switch (step) {
        case WalkStep():
          add(
            child: _Detail(walkLabel(lang, step),
                icon: Icons.directions_walk_rounded),
            after: _Line.walk,
            shows: step.path,
          );
          clock = clock.add(Duration(minutes: step.minutes));
        case BusStep():
          rides++;
          // 내린 곳에서 바로 갈아타면 정류장을 한 번만 적는다
          if (index == 0 || steps[index - 1] is! BusStep) {
            add(
              child: _Stop(
                stop: step.board,
                note: boardLabel(lang, isTransfer: rides > 1),
                lang: lang,
              ),
              node: _Node.stop,
              timed: true,
              after: _Line.ride,
              shows: [step.board.point],
            );
          }
          add(
            child: _Ride(
              step: step,
              lang: lang,
              color: color,
              live: live && rides == 1,
            ),
            after: _Line.ride,
            shows: step.path,
          );
          clock =
              clock.add(Duration(minutes: step.waitMinutes + step.minutes));
          add(
            child: _Stop(
              stop: step.alight,
              note: next is BusStep
                  ? boardLabel(lang, isTransfer: true)
                  : alightLabel(lang),
              lang: lang,
            ),
            node: _Node.stop,
            timed: true,
            after: lineOf(next),
            shows: [step.alight.point],
          );
      }
    }
    add(
      child: _Place(name: to, note: arriveLabel(lang)),
      node: _Node.place,
      timed: true,
      after: _Line.none,
      shows: path.isEmpty ? null : [path.last],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...rows,
        if (trip.isRough || !trip.onFoot)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              trip.isRough ? tripUnknownNote(lang) : tripEstimateNote(lang),
              style: GoogleFonts.inter(
                  fontSize: 12, height: 1.45, color: AppColors.text3),
            ),
          ),
      ],
    );
  }
}

enum _Line { none, walk, ride }

enum _Node { none, place, stop }

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.time,
    required this.above,
    required this.below,
    required this.node,
    required this.color,
    required this.onTap,
    required this.child,
  });

  static const _railLeft = 50.0;
  static const _contentLeft = 82.0;

  final DateTime? time;
  final _Line above;
  final _Line below;
  final _Node node;
  final Color color;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          children: [
            Positioned(
              left: _railLeft,
              top: 0,
              bottom: 0,
              width: 22,
              child: CustomPaint(
                painter: _RailPainter(
                    above: above, below: below, node: node, color: color),
              ),
            ),
            if (time case final time?)
              Positioned(
                left: 0,
                top: 11,
                width: _railLeft - 2,
                child: Text(
                  DateFormat('HH:mm').format(time),
                  maxLines: 1,
                  overflow: TextOverflow.visible,
                  softWrap: false,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.2),
                  style: GoogleFonts.montserrat(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text1,
                  ),
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  _contentLeft, node == _Node.none ? 4 : 9, 4, 9),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                    minHeight: 22, minWidth: double.infinity),
                child: child,
              ),
            ),
          ],
        ),
      );
}

class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.above,
    required this.below,
    required this.node,
    required this.color,
  });

  static const _nodeY = 20.0;

  final _Line above;
  final _Line below;
  final _Node node;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    _drawLine(canvas, above, x, 0, _nodeY);
    _drawLine(canvas, below, x, _nodeY, size.height);
    if (node == _Node.none) return;
    final center = Offset(x, _nodeY);
    final radius = node == _Node.place ? 8.0 : 6.5;
    canvas
      ..drawCircle(center, radius + 2, Paint()..color = AppColors.surfaceLow)
      ..drawCircle(center, radius,
          Paint()..color = node == _Node.place ? color : Colors.white);
    if (node == _Node.stop) {
      canvas.drawCircle(
          center,
          radius - 1.5,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
  }

  void _drawLine(Canvas canvas, _Line line, double x, double from, double to) {
    switch (line) {
      case _Line.none:
        return;
      case _Line.ride:
        canvas.drawLine(
            Offset(x, from),
            Offset(x, to),
            Paint()
              ..color = color
              ..strokeWidth = 6);
      case _Line.walk:
        final dot = Paint()..color = color.withValues(alpha: 0.75);
        for (var y = from + 4; y < to; y += 8) {
          canvas.drawCircle(Offset(x, y), 2, dot);
        }
    }
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.above != above ||
      old.below != below ||
      old.node != node ||
      old.color != color;
}

/// 출발하는 곳과 도착하는 곳
class _Place extends StatelessWidget {
  const _Place({required this.name, required this.note});

  final String name;
  final String note;

  @override
  Widget build(BuildContext context) => _NameAndNote(
        name: name,
        note: note,
        style: GoogleFonts.inter(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: AppColors.text1,
        ),
      );
}

class _Stop extends StatelessWidget {
  const _Stop({required this.stop, required this.note, required this.lang});

  final BusStop stop;
  final String note;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    final korean = plainStopName(stop.name);
    final name = stopLabel(lang, stop.name);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _NameAndNote(
          name: name,
          note: note,
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.text1,
          ),
        ),
        if (name != korean) _KoreanName(korean),
      ],
    );
  }
}

class _NameAndNote extends StatelessWidget {
  const _NameAndNote({
    required this.name,
    required this.note,
    required this.style,
  });

  final String name;
  final String note;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(name, style: style)),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              note,
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.text2),
            ),
          ),
        ],
      );
}

/// 표지판과 맞춰 볼 한글 이름
class _KoreanName extends StatelessWidget {
  const _KoreanName(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Text(
        name,
        locale: const Locale('ko'),
        style: GoogleFonts.notoSansKr(fontSize: 12.5, color: AppColors.text3),
      );
}

class _Detail extends StatelessWidget {
  const _Detail(this.text, {this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: AppColors.text2),
            const SizedBox(width: 5),
          ],
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.inter(fontSize: 13.5, color: AppColors.text2),
            ),
          ),
        ],
      );
}

class _Ride extends StatelessWidget {
  const _Ride({
    required this.step,
    required this.lang,
    required this.color,
    required this.live,
  });

  final BusStep step;
  final AppLanguage lang;
  final Color color;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final headsign = headsignLabel(lang, step.headsign);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final line in step.lines) BusNumber(line, color: color),
            Text(
              headsign,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.text1,
              ),
            ),
          ],
        ),
        if (lang == AppLanguage.en || lang == AppLanguage.ja)
          _KoreanName(step.headsign),
        const SizedBox(height: 4),
        Text(
          '${busKindLabel(lang, step.kind)}, ${waitLabel(lang, step.waitMinutes)}',
          style: GoogleFonts.inter(fontSize: 13, color: AppColors.text2),
        ),
        if (live) _NextBus(step: step, lang: lang),
        _BetweenStops(step: step, lang: lang),
      ],
    );
  }
}

/// 첫 정류장에 곧 오는 버스. 받지 못하면 자리를 차지하지 않는다.
class _NextBus extends ConsumerWidget {
  const _NextBus({required this.step, required this.lang});

  final BusStep step;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final arrivals = [
      for (final bus
          in ref.watch(busArrivalsProvider(step.board.id)).valueOrNull ??
              const [])
        if (step.lines.contains(bus.routeNo)) bus,
    ]..sort((a, b) => a.arrivalMinutes.compareTo(b.arrivalMinutes));
    final next = arrivals.firstOrNull;
    if (next == null) return const SizedBox.shrink();
    return Text(
      nextBusLabel(lang, next.routeNo, next.arrivalMinutes),
      style: GoogleFonts.inter(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.accent,
      ),
    );
  }
}

/// 타고 내리는 사이의 정류장. 누르면 이름을 펼친다.
class _BetweenStops extends StatefulWidget {
  const _BetweenStops({required this.step, required this.lang});

  final BusStep step;
  final AppLanguage lang;

  @override
  State<_BetweenStops> createState() => _BetweenStopsState();
}

class _BetweenStopsState extends State<_BetweenStops> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final step = widget.step;
    final style = GoogleFonts.inter(fontSize: 13, color: AppColors.text2);
    final summary = rideLabel(widget.lang, step);
    if (step.between.isEmpty) return Text(summary, style: style);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text(summary, style: style)),
                  Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 19,
                    color: AppColors.text2,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open)
          for (final stop in step.between)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Text(stopLabel(widget.lang, stop.name), style: style),
            ),
      ],
    );
  }
}
