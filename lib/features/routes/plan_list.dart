import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/constants/colors.dart';
import '../../core/models/forecast.dart';
import '../../core/models/trip.dart';
import '../../core/models/weather.dart';
import '../../core/utils/flow_planner.dart';
import '../../core/utils/route_utils.dart';
import '../../core/utils/visit_fit.dart';
import '../../providers/app_providers.dart';
import '../../shared/flow_labels.dart';
import '../../shared/trip_labels.dart';
import '../../shared/widgets/trip_steps.dart';
import 'day_labels.dart';
import 'place_thumb.dart';

const _warning = Color(0xFFA81616);

/// 이보다 늦으면 정한 시각을 지키지 못한다고 알린다(분).
const _noticeLateMinutes = 10;

/// 이보다 여유가 길면 들를 곳을 넣으라고 권한다(분).
const _spareMinutes = 20;

/// 장소 하나를 펼쳤을 때 할 수 있는 일
class PlanActions {
  const PlanActions({
    required this.onChangeTime,
    required this.onChangeStay,
    required this.onMoveDay,
    required this.onInfo,
    required this.onDirections,
    required this.onRemove,
  });

  final ValueChanged<DayPlanItem> onChangeTime;
  final void Function(DayPlanItem item, int minutes) onChangeStay;
  final ValueChanged<DayPlanItem> onMoveDay;
  final ValueChanged<DayPlanItem> onInfo;
  final ValueChanged<DayPlanItem> onDirections;
  final ValueChanged<DayPlanItem> onRemove;
}

/// 지도에서도 눈에 띄게 할 문제가 있는 일정인지
bool needsAttention(
        DayPlanItem item, Map<WeatherZone, ZoneForecast> forecasts) =>
    item.lateMinutes >= _noticeLateMinutes ||
    !isOpenAt(item.spot?.hours, item.arrival) ||
    _badWeather(item, weatherDuring(item, forecasts)?.condition) ||
    isDarkDuring(item);

bool _badWeather(DayPlanItem item, WeatherCondition? weather) =>
    item.isOutdoor == true && (weather?.isBad ?? false);

/// 하루의 시간표. 손잡이를 끌어 순서를 바꾸고, 장소를 눌러 바로 고친다.
class PlanList extends StatelessWidget {
  const PlanList({
    super.key,
    required this.plan,
    required this.forecasts,
    required this.lang,
    required this.colorOf,
    required this.nameOf,
    required this.openedId,
    required this.controller,
    required this.bottomPadding,
    required this.onToggle,
    required this.onReorder,
    required this.onOpenLeg,
    required this.onFillGap,
    required this.actions,
  });

  final List<DayPlanItem> plan;
  final Map<WeatherZone, ZoneForecast> forecasts;
  final AppLanguage lang;
  final Color Function(DayPlanItem item) colorOf;
  final String Function(DayPlanItem item) nameOf;

  /// 펼친 일정
  final String? openedId;
  final ScrollController controller;
  final double bottomPadding;
  final ValueChanged<DayPlanItem> onToggle;
  final ValueChanged<List<String>> onReorder;

  /// 이 순번의 장소에서 다음 장소로 가는 방법을 연다.
  final ValueChanged<int> onOpenLeg;
  final ValueChanged<int> onFillGap;
  final PlanActions actions;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      scrollController: controller,
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) {
        final ids = [for (final item in plan) item.route.id];
        ids.insert(to, ids.removeAt(from));
        onReorder(ids);
      },
      proxyDecorator: (child, _, __) => Material(
        color: Colors.white,
        elevation: 8,
        borderRadius: BorderRadius.circular(22),
        child: child,
      ),
      itemCount: plan.length,
      itemBuilder: (context, index) {
        final item = plan[index];
        final next = index + 1 < plan.length ? plan[index + 1] : null;
        return Column(
          key: ValueKey(item.route.id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PlaceRow(
              item: item,
              index: index,
              weather: weatherDuring(item, forecasts)?.condition,
              lang: lang,
              color: colorOf(item),
              name: nameOf(item),
              isOpen: item.route.id == openedId,
              isLast: next == null,
              onToggle: () => onToggle(item),
              actions: actions,
            ),
            if (next != null)
              _BetweenRow(
                item: item,
                next: next,
                lang: lang,
                color: colorOf(next),
                label: openLegLabel(lang, nameOf(item), nameOf(next)),
                onOpen: next.travel == null ? null : () => onOpenLeg(index),
                onFillGap: () => onFillGap(index),
              ),
          ],
        );
      },
    );
  }
}

const _timeWidth = 46.0;
const _railWidth = 28.0;
const _cardLeft = _timeWidth + _railWidth + 6;

class _Clock extends StatelessWidget {
  const _Clock(this.time, {this.isMain = false});

  final DateTime time;
  final bool isMain;

  @override
  Widget build(BuildContext context) => Text(
        DateFormat('HH:mm').format(time),
        softWrap: false,
        overflow: TextOverflow.visible,
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.1),
        style: isMain
            ? GoogleFonts.montserrat(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.text1)
            : GoogleFonts.montserrat(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.text3),
      );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({
    required this.item,
    required this.index,
    required this.weather,
    required this.lang,
    required this.color,
    required this.name,
    required this.isOpen,
    required this.isLast,
    required this.onToggle,
    required this.actions,
  });

  final DayPlanItem item;
  final int index;

  /// 머무는 동안의 날씨. 예보가 없는 날이면 null이다.
  final WeatherCondition? weather;
  final AppLanguage lang;
  final Color color;
  final String name;
  final bool isOpen;
  final bool isLast;
  final VoidCallback onToggle;
  final PlanActions actions;

  /// 살펴봐야 할 것 하나. 늦음, 문 닫음, 비바람, 어두움 순서로 급한 것을 고른다.
  String? _notice() {
    if (item.lateMinutes >= _noticeLateMinutes) {
      return lateLabel(lang, DateFormat('HH:mm').format(item.route.savedAt),
          item.lateMinutes);
    }
    final hours = item.spot?.hours;
    if (!isOpenAt(hours, item.arrival)) {
      return closedOnArrivalLabel(lang, hours!);
    }
    if (_badWeather(item, weather)) {
      return badWeatherLabel(lang, weatherLabelFor(lang, weather!));
    }
    return isDarkDuring(item) ? darkThenLabel(lang) : null;
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice();
    final weather = this.weather;
    final meta = GoogleFonts.inter(fontSize: 13, color: AppColors.text2);
    return Stack(
      children: [
        if (!isLast)
          const Positioned(
            left: _timeWidth + _railWidth / 2 - 1,
            top: 28,
            bottom: 0,
            width: 2,
            child: ColoredBox(color: AppColors.surfaceDim),
          ),
        Positioned(
          left: _timeWidth,
          top: 14,
          width: _railWidth,
          height: _railWidth,
          child: Center(child: _Number(index + 1, color: color)),
        ),
        Positioned(left: 0, top: 19, child: _Clock(item.arrival, isMain: true)),
        Positioned(left: 0, bottom: 8, child: _Clock(item.departure)),
        Padding(
          padding: const EdgeInsets.only(left: _cardLeft),
          child: Material(
            color: isOpen ? const Color(0xFFE3EEE2) : AppColors.surfaceLow,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        button: true,
                        expanded: isOpen,
                        child: InkWell(
                          onTap: onToggle,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
                            child: Row(
                              children: [
                                PlaceThumb(
                                  url: item.route.photoUrl,
                                  emoji: item.route.spotEmoji,
                                  category: item.route.category,
                                  isMeal: item.route.isMeal,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.inter(
                                          fontSize: 15.5,
                                          height: 1.25,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.text1,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 8,
                                        children: [
                                          Text(
                                              durationLabel(
                                                  lang, item.stayMinutes),
                                              style: meta),
                                          if (weather != null)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(weatherIcon(weather),
                                                    size: 15,
                                                    color: _badWeather(
                                                            item, weather)
                                                        ? _warning
                                                        : AppColors.text3),
                                                const SizedBox(width: 3),
                                                Text(
                                                    weatherLabelFor(
                                                        lang, weather),
                                                    style: meta),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: SizedBox(
                        width: 40,
                        height: 56,
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 20,
                          color: AppColors.text3,
                          semanticLabel: reorderHandleLabel(lang, name),
                        ),
                      ),
                    ),
                  ],
                ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: Text(
                      notice,
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: _warning,
                      ),
                    ),
                  ),
                if (isOpen)
                  _Editor(item: item, lang: lang, actions: actions),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.number, {required this.color});

  final int number;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(
          '$number',
          textScaler: TextScaler.noScaling,
          style: GoogleFonts.montserrat(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      );
}

/// 펼친 장소에서 시각과 머무는 시간을 바로 고친다.
class _Editor extends StatelessWidget {
  const _Editor({
    required this.item,
    required this.lang,
    required this.actions,
  });

  static const _shortest = 10;
  static const _longest = 480;

  final DayPlanItem item;
  final AppLanguage lang;
  final PlanActions actions;

  @override
  Widget build(BuildContext context) {
    final stay = item.stayMinutes;
    void changeStay(int minutes) =>
        actions.onChangeStay(item, minutes.clamp(_shortest, _longest));
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 12, color: Color(0x2637503D)),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                stayLabel(lang),
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.text2),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: stay <= _shortest
                        ? null
                        : () => changeStay(stay - 10),
                    tooltip: shorterStayLabel(lang),
                    icon: const Icon(Icons.remove_rounded, size: 20),
                  ),
                  Text(
                    durationLabel(lang, stay),
                    style: GoogleFonts.inter(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text1,
                    ),
                  ),
                  IconButton(
                    onPressed:
                        stay >= _longest ? null : () => changeStay(stay + 10),
                    tooltip: longerStayLabel(lang),
                    icon: const Icon(Icons.add_rounded, size: 20),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _ActionButton(Icons.schedule_rounded, changeTimeLabel(lang),
                  () => actions.onChangeTime(item)),
              _ActionButton(Icons.calendar_today_rounded, moveDayLabel(lang),
                  () => actions.onMoveDay(item)),
              _ActionButton(Icons.info_outline_rounded, placeInfoLabel(lang),
                  () => actions.onInfo(item)),
              _ActionButton(Icons.near_me_outlined, directionsLabel(lang),
                  () => actions.onDirections(item)),
              _ActionButton(Icons.close_rounded, removeLabel(lang),
                  () => actions.onRemove(item),
                  color: _warning),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton(this.icon, this.label, this.onPressed,
      {this.color = AppColors.accent});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: color,
          backgroundColor: Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle:
              GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700),
        ),
        icon: Icon(icon, size: 17),
        label: Text(label),
      );
}

/// 두 장소 사이. 무엇을 타고 얼마나 걸리는지 줄여 보여 주고, 누르면 자세히 연다.
class _BetweenRow extends StatelessWidget {
  const _BetweenRow({
    required this.item,
    required this.next,
    required this.lang,
    required this.color,
    required this.label,
    required this.onOpen,
    required this.onFillGap,
  });

  final DayPlanItem item;
  final DayPlanItem next;
  final AppLanguage lang;
  final Color color;
  final String label;
  final VoidCallback? onOpen;
  final VoidCallback onFillGap;

  @override
  Widget build(BuildContext context) {
    final trip = next.travel;
    if (trip == null) return const SizedBox(height: 14);
    final leaving = next.setOff!;
    final spare = leaving.difference(item.departure).inMinutes;
    return Stack(
      children: [
        Positioned(
          left: _timeWidth,
          top: 0,
          bottom: 0,
          width: _railWidth,
          child: CustomPaint(painter: _DottedRail(color)),
        ),
        if (spare > 0)
          Positioned(left: 0, bottom: 14, child: _Clock(leaving)),
        Padding(
          padding: const EdgeInsets.fromLTRB(_cardLeft, 6, 0, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (spare >= _spareMinutes)
                _SpareTime(minutes: spare, lang: lang, onFill: onFillGap),
              Semantics(
                button: true,
                label: label,
                child: InkWell(
                  onTap: onOpen,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                    child: Row(
                      children: [
                        Expanded(child: _summary(trip)),
                        const Icon(Icons.chevron_right_rounded,
                            size: 20, color: AppColors.text3),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summary(Trip trip) {
    final board = trip.rides.firstOrNull?.board;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TripChips(trip: trip, color: color, lang: lang),
        const SizedBox(height: 3),
        // 좁거나 글씨가 크면 걸리는 시간을 다음 줄에 적는다
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              durationLabel(lang, trip.minutes),
              style: GoogleFonts.inter(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.text1,
              ),
            ),
            Text(
              board == null
                  ? distanceLabel(trip.km)
                  : boardAtLabel(lang, board),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(fontSize: 12.5, color: AppColors.text2),
            ),
          ],
        ),
      ],
    );
  }
}

class _SpareTime extends StatelessWidget {
  const _SpareTime({
    required this.minutes,
    required this.lang,
    required this.onFill,
  });

  final int minutes;
  final AppLanguage lang;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onFill,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Text(
                  spareTimeLabel(lang, minutes),
                  style:
                      GoogleFonts.inter(fontSize: 13, color: AppColors.text2),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_rounded,
                        size: 18, color: AppColors.accent),
                    const SizedBox(width: 3),
                    Text(
                      fillGapLabel(lang),
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _DottedRail extends CustomPainter {
  const _DottedRail(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = color;
    for (var y = 4.0; y < size.height; y += 8) {
      canvas.drawCircle(Offset(size.width / 2, y), 2, dot);
    }
  }

  @override
  bool shouldRepaint(_DottedRail old) => old.color != color;
}
