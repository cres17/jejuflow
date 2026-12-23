import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/constants/colors.dart';
import '../../core/models/trip.dart';
import '../../core/utils/jeju_travel.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/trip_labels.dart';
import '../../shared/widgets/trip_steps.dart';
import 'day_labels.dart';

/// 한 이동의 자세한 안내. 다른 방법이 있으면 골라 바꾼다.
class LegGuide extends StatelessWidget {
  const LegGuide({
    super.key,
    required this.plan,
    required this.leg,
    required this.trips,
    required this.chosen,
    required this.lang,
    required this.colorOf,
    required this.nameOf,
    required this.controller,
    required this.bottomPadding,
    required this.onSelectLeg,
    required this.onChoose,
    required this.onShow,
    required this.onOpenKakao,
  });

  final List<DayPlanItem> plan;

  /// 떠나는 장소의 순번
  final int leg;

  /// 갈 수 있는 방법. 가장 편한 것이 먼저 온다.
  final List<Trip> trips;

  /// [trips]에서 고른 방법의 순번
  final int chosen;
  final AppLanguage lang;
  final Color Function(DayPlanItem item) colorOf;
  final String Function(DayPlanItem item) nameOf;
  final ScrollController controller;
  final double bottomPadding;
  final ValueChanged<int> onSelectLeg;
  final ValueChanged<int> onChoose;
  final ValueChanged<List<GeoPoint>> onShow;
  final VoidCallback onOpenKakao;

  @override
  Widget build(BuildContext context) {
    final to = plan[leg + 1];
    final trip = to.travel!;
    final color = colorOf(to);
    final now = DateTime.now();
    final leaving = to.setOff!;
    final legs = [
      for (var i = 0; i + 1 < plan.length; i++)
        if (plan[i + 1].travel != null) i,
    ];
    return ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      children: [
        if (legs.length > 1)
          _Scroller(children: [
            for (final i in legs)
              _LegPill(
                from: i + 1,
                fromColor: colorOf(plan[i]),
                to: i + 2,
                toColor: colorOf(plan[i + 1]),
                label: openLegLabel(lang, nameOf(plan[i]), nameOf(plan[i + 1])),
                isSelected: i == leg,
                onTap: () => onSelectLeg(i),
              ),
          ]),
        if (trips.length > 1)
          _Scroller(children: [
            for (final (index, option) in trips.indexed)
              _OptionPill(
                trip: option,
                lang: lang,
                color: color,
                isSelected: index == chosen,
                onTap: () => onChoose(index),
              ),
          ]),
        const SizedBox(height: 4),
        TripSteps(
          trip: trip,
          departure: leaving,
          from: nameOf(plan[leg]),
          to: nameOf(to),
          lang: lang,
          color: color,
          // 곧 나설 이동에만 실시간 도착을 묻는다
          live: leaving.difference(now).inMinutes.abs() <= 30,
          onShow: onShow,
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onOpenKakao,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.accent,
            minimumSize: const Size.fromHeight(48),
            side: const BorderSide(color: AppColors.separator),
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: Text(openInKakaoLabel(lang)),
        ),
      ],
    );
  }
}

class _Scroller extends StatelessWidget {
  const _Scroller({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final child in children) ...[
                child,
                const SizedBox(width: 6),
              ],
            ],
          ),
        ),
      );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.isSelected,
    required this.onTap,
    required this.child,
    this.label,
    this.edge = AppColors.accent,
  });

  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;
  final String? label;
  final Color edge;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: isSelected,
        label: label,
        excludeSemantics: label != null,
        onTap: label == null ? null : onTap,
        child: Material(
          color: isSelected ? Colors.white : AppColors.surfaceLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSelected ? edge : Colors.transparent,
              width: 2,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: child,
              ),
            ),
          ),
        ),
      );
}

class _LegPill extends StatelessWidget {
  const _LegPill({
    required this.from,
    required this.fromColor,
    required this.to,
    required this.toColor,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  final int from;
  final Color fromColor;
  final int to;
  final Color toColor;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Pill(
        isSelected: isSelected,
        onTap: onTap,
        label: label,
        edge: toColor,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _number(from, fromColor),
            const Icon(Icons.chevron_right_rounded,
                size: 16, color: AppColors.text3),
            _number(to, toColor),
          ],
        ),
      );

  static Widget _number(int number, Color color) => Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          '$number',
          textScaler: TextScaler.noScaling,
          style: GoogleFonts.montserrat(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );
}

class _OptionPill extends StatelessWidget {
  const _OptionPill({
    required this.trip,
    required this.lang,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final Trip trip;
  final AppLanguage lang;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _Pill(
        isSelected: isSelected,
        onTap: onTap,
        edge: color,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              durationLabel(lang, trip.minutes),
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.text1,
              ),
            ),
            Text(
              tripTraitLabel(lang, trip),
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.text2),
            ),
          ],
        ),
      );
}
