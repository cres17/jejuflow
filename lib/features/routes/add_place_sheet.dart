import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../core/constants/colors.dart';
import '../../core/models/place.dart';
import '../../core/models/spot.dart';
import '../../core/utils/flow_planner.dart';
import '../../core/utils/recommender.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/flow_labels.dart';
import 'day_labels.dart';
import 'place_thumb.dart';

/// 하루에 넣기로 고른 장소. 비어 있는 날이면 [detour]가 null이다.
typedef PickedPlace = ({Spot spot, DetourSpot? detour});

/// 넣을 장소를 고르는 창을 연다. [only]를 주면 그 순번의 장소 다음에 넣을 곳만 견준다.
Future<PickedPlace?> showAddPlaceSheet(
  BuildContext context, {
  required DateTime day,
  int? only,
}) =>
    showModalBottomSheet<PickedPlace>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.bg,
      builder: (context) => _AddPlaceSheet(day: day, only: only),
    );

enum _Kind { all, sight, food, cafe }

class _AddPlaceSheet extends ConsumerStatefulWidget {
  const _AddPlaceSheet({required this.day, required this.only});

  final DateTime day;
  final int? only;

  @override
  ConsumerState<_AddPlaceSheet> createState() => _AddPlaceSheetState();
}

class _AddPlaceSheetState extends ConsumerState<_AddPlaceSheet> {
  static const _shown = 40;

  _Kind _kind = _Kind.all;
  String _query = '';
  Timer? _typing;

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  // 장소가 수천 곳이라 글자마다 다시 견주지 않고 입력이 멈추면 찾는다
  void _search(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _query = _squeeze(text));
    });
  }

  static String _squeeze(String text) =>
      text.toLowerCase().replaceAll(RegExp(r'\s'), '');

  bool _matches(Spot spot, AppLanguage lang) =>
      _query.isEmpty ||
      _squeeze('${spotDisplayName(spot, lang)} ${spot.nameEn}')
          .contains(_query);

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final flow = ref.watch(dayFlowProvider(dayKeyOf(widget.day)));
    final loaded = {
      for (final type in PlaceType.values)
        type: ref.watch(allPlaceSpotsProvider(type)),
    };
    final kinds = switch (_kind) {
      _Kind.all => PlaceType.values,
      _Kind.sight => const [PlaceType.tourist],
      _Kind.food => const [PlaceType.restaurant],
      _Kind.cafe => const [PlaceType.cafe],
    };
    final spots = [
      for (final kind in kinds)
        for (final spot in loaded[kind]!.valueOrNull ?? const <Spot>[])
          if (_matches(spot, lang)) spot,
    ];
    final places = _placesFrom(spots, flow);
    final isLoading = kinds.any((kind) => loaded[kind]!.isLoading);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.92,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                widget.only == null ? addPlaceLabel(lang) : fillGapLabel(lang),
                style: GoogleFonts.montserrat(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text1,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: searchPlaceLabel(lang),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: Row(
                children: [
                  for (final (kind, label) in [
                    (_Kind.all, allPlacesLabel(lang)),
                    (_Kind.sight, sightsLabel(lang)),
                    (_Kind.food, foodLabel(lang)),
                    (_Kind.cafe, cafeLabel(lang)),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(label),
                        selected: kind == _kind,
                        showCheckmark: false,
                        selectedColor: AppColors.greenBg,
                        onSelected: (_) => setState(() => _kind = kind),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: places.isEmpty
                  ? Center(
                      child: Text(
                        isLoading
                            ? loadingPlacesLabel(lang)
                            : nothingFoundLabel(lang),
                        style: GoogleFonts.inter(
                            fontSize: 14, color: AppColors.text2),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 12, 24),
                      itemCount: places.length,
                      itemBuilder: (context, index) =>
                          _PlaceTile(place: places[index], lang: lang),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// 이동이 가장 덜 늘어나는 순서. 비어 있는 날이면 지금 있는 곳에서 가까운 순서다.
  List<_Candidate> _placesFrom(List<Spot> spots, DayFlow flow) {
    if (flow.plan.isEmpty) {
      return [
        for (final ranked in rankSpots(
          spots,
          origin: ref.watch(travelOriginProvider).point,
          now: widget.day.add(const Duration(hours: dayStartHour)),
          seed: 0,
          forecasts: flow.forecasts,
          limit: _shown,
        ))
          (ranked: ranked, detour: null),
      ];
    }
    return [
      for (final detour in findDetours(
        flow.plan,
        spots,
        forecasts: flow.forecasts,
        limit: _shown,
        anySpot: true,
        only: widget.only,
      ))
        (ranked: detour.ranked, detour: detour),
    ];
  }
}

typedef _Candidate = ({RankedSpot ranked, DetourSpot? detour});

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({required this.place, required this.lang});

  final _Candidate place;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    final (:ranked, :detour) = place;
    final spot = ranked.spot;
    void pick() =>
        Navigator.pop<PickedPlace>(context, (spot: spot, detour: detour));
    final weather = ranked.weather?.condition;
    final (note, isProblem) = switch (detour) {
      DetourSpot(isClosed: true) => (closedThenLabel(lang), true),
      DetourSpot(isWet: true) => (
          badWeatherLabel(lang, weatherLabelFor(lang, weather!)),
          true
        ),
      DetourSpot(isDark: true) => (darkThenLabel(lang), true),
      DetourSpot(:final arrival) => (
          arriveAtLabel(lang, DateFormat('HH:mm').format(arrival)),
          false
        ),
      null => (travelLabel(lang, ranked.travel), false),
    };
    return InkWell(
      onTap: pick,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            SpotThumb(spot),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spotDisplayName(spot, lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.text1,
                    ),
                  ),
                  if (detour != null)
                    Text(
                      detourLabel(
                          lang, detour.afterIndex + 1, detour.extraMinutes),
                      style: GoogleFonts.inter(
                          fontSize: 13, color: AppColors.text2),
                    ),
                  Text(
                    note,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color:
                          isProblem ? const Color(0xFFA81616) : AppColors.accent,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: pick,
              tooltip: insertLabel(lang),
              color: AppColors.accent,
              iconSize: 30,
              icon: const Icon(Icons.add_circle_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
