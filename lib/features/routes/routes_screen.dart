
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/spot_data.dart';
import '../../core/models/saved_route.dart';
import '../../core/models/spot.dart';
import '../../core/models/weather.dart' show WeatherCondition;
import '../../core/utils/flow_planner.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/flow_labels.dart';
import '../../shared/widgets/app_ui.dart';
import 'clear_path_map.dart';

// ─── Design tokens (mirrors jf-tokens.jsx EG palette) ────────────────────────
class _C {
  static const surface = Color(0xFFFCF9F2);
  static const surfaceLow = Color(0xFFF6F3ED);
  static const surfaceCt = Color(0xFFF0EEE7);
  static const ink = Color(0xFF1C1C18);
  static const ink2 = Color(0xFF444844);
  static const outline = Color(0xFF757873);
  static const outlineV = Color(0xFFC5C7C2);
  static const primary = Color(0xFF4B6450);
  static const primaryC = Color(0xFFDAF7DD);
  static const onPrimaryC = Color(0xFF334C3A);
  static const tertiary = Color(0xFFA43D00);
}

class RoutesScreen extends ConsumerStatefulWidget {
  const RoutesScreen({super.key});

  @override
  ConsumerState<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends ConsumerState<RoutesScreen> {
  String? _selectedDateKey;
  bool _editMode = false;

  /// 지도의 귤이 머물거나 가고 있는 장소의 순번
  int? _currentStop;

  @override
  Widget build(BuildContext context) {
    final routesAsync = ref.watch(savedRoutesProvider);
    final lang = ref.watch(appLanguageProvider);

    return Scaffold(
      backgroundColor: _C.surface,
      body: SafeArea(
        child: routesAsync.when(
          loading: () =>
              const Center(child: CircularProgressIndicator(color: _C.primary)),
          error: (_, __) => const SizedBox.shrink(),
          data: (routes) {
            final grouped = <String, List<SavedRoute>>{};
            for (final r in routes) {
              grouped
                  .putIfAbsent(dayKeyOf(r.savedAt), () => [])
                  .add(r);
            }
            final dateKeys = grouped.keys.toList()..sort();

            if ((_selectedDateKey == null ||
                    !dateKeys.contains(_selectedDateKey)) &&
                dateKeys.isNotEmpty) {
              final today = dayKeyOf(DateTime.now());
              _selectedDateKey = dateKeys.lastWhere(
                (k) => k.compareTo(today) <= 0,
                orElse: () => dateKeys.first,
              );
            }

            final selectedRoutes = _selectedDateKey != null
                ? (grouped[_selectedDateKey] ?? [])
                : <SavedRoute>[];
            final flow = ref.watch(dayFlowProvider(_selectedDateKey ?? ''));
            final totalSpots = selectedRoutes.length;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ──────────────────────────────────────────────
                _Header(
                  lang: lang,
                  spotCount: totalSpots,
                  editMode: _editMode,
                  hasRoutes: routes.isNotEmpty,
                  onToggleEdit: () => setState(() => _editMode = !_editMode),
                ),

                // ── Date tabs ─────────────────────────────────────────────
                if (dateKeys.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _DateTabBar(
                    dateKeys: dateKeys,
                    selected: _selectedDateKey,
                    onSelect: (k) => setState(() {
                      _selectedDateKey = k;
                      _editMode = false;
                      _currentStop = null;
                    }),
                  ),
                ],

                if (_editMode && selectedRoutes.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
                    child: Row(children: [
                      const Icon(Icons.drag_handle_rounded,
                          size: 14, color: _C.outline),
                      const SizedBox(width: 6),
                      Text(_dragHint(lang),
                          style: GoogleFonts.inter(
                              fontSize: 11, color: _C.outline)),
                    ]),
                  ),

                const SizedBox(height: 10),

                // ── List ─────────────────────────────────────────────────
                Expanded(
                  child: routes.isEmpty
                      ? _EmptyState(lang: lang)
                      : selectedRoutes.isEmpty
                          ? const SizedBox.shrink()
                          : _editMode
                              ? _buildReorderableList(
                                  context, flow, lang, selectedRoutes)
                              : _buildTimelineList(flow, lang),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTimelineList(DayFlow flow, AppLanguage lang) {
    final plan = flow.plan;
    final suggestion = flow.suggestion;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 120),
      children: [
        ClearPathMap(
          key: ValueKey(_selectedDateKey),
          plan: plan,
          forecasts: flow.forecasts,
          lang: lang,
          nameOf: (item) => _displayRouteName(item.route, lang),
          onStopChanged: (stop) => setState(() => _currentStop = stop),
        ),
        const SizedBox(height: 14),
        if (suggestion != null)
          _SuggestionCard(
            lang: lang,
            suggestion: suggestion,
            onApply: () => _applySuggestion(plan, suggestion),
          ),
        for (var i = 0; i < plan.length; i++)
          _TimelineRow(
            item: plan[i],
            next: i + 1 < plan.length ? plan[i + 1] : null,
            weather: weatherDuring(plan[i], flow.forecasts)?.condition,
            index: i,
            isCurrent: i == _currentStop,
            total: plan.length,
            lang: lang,
            editMode: false,
            onDelete: null,
            onNavigate: () => _navigateRoute(plan[i].route),
            onOpen: () => _useRoute(plan[i].route),
          ),
        if (flow.detours.isNotEmpty)
          _DetourStrip(
            lang: lang,
            detours: flow.detours,
            onAdd: (detour) => _addDetour(plan, detour),
          ),
      ],
    );
  }

  Future<void> _applySuggestion(
      List<DayPlanItem> plan, FlowSuggestion suggestion) async {
    final before = [for (final item in plan) item.route.id];
    final notifier = ref.read(savedRoutesProvider.notifier);
    final lang = ref.read(appLanguageProvider);
    await notifier.reorderVisitsOfDay(suggestion.ids);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(_reorderedLabel(lang)),
        action: SnackBarAction(
          label: _undoLabel(lang),
          onPressed: () => notifier.reorderVisitsOfDay(before),
        ),
      ));
  }

  /// 앞 장소 바로 다음에 끼워 넣는다. 시각을 정하지 않은 날이면 새 장소도 정하지 않는다.
  Future<void> _addDetour(List<DayPlanItem> plan, DetourSpot detour) async {
    final before = plan[detour.afterIndex].route;
    final day = before.savedAt;
    final route = buildSavedRoute(
      detour.ranked.spot,
      null,
      scheduledAt: hasVisitTime(before)
          ? detour.arrival
          : DateTime(day.year, day.month, day.day),
    );
    final ids = [for (final item in plan) item.route.id]
      ..insert(detour.afterIndex + 1, route.id);
    final notifier = ref.read(savedRoutesProvider.notifier);
    await notifier.add(route);
    await notifier.reorderVisitsOfDay(ids);
  }

  Widget _buildReorderableList(BuildContext context, DayFlow flow,
      AppLanguage lang, List<SavedRoute> selectedRoutes) {
    final plan = flow.plan;
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 120),
      onReorderItem: (oldIndex, newIndex) {
        // 이 목록은 선택한 날짜를 시간순으로 정렬한 것이라, 저장 목록의 순번과 다르다.
        final ids = [for (final item in plan) item.route.id];
        ids.insert(newIndex, ids.removeAt(oldIndex));
        ref.read(savedRoutesProvider.notifier).reorderVisitsOfDay(ids);
      },
      proxyDecorator: (child, _, __) => Material(
          color: Colors.transparent,
          elevation: 10,
          borderRadius: BorderRadius.circular(24),
          child: child),
      itemCount: plan.length,
      itemBuilder: (ctx, i) => _TimelineRow(
        key: ValueKey(plan[i].route.id),
        item: plan[i],
        next: i + 1 < plan.length ? plan[i + 1] : null,
        weather: weatherDuring(plan[i], flow.forecasts)?.condition,
        index: i,
        total: plan.length,
        lang: lang,
        editMode: true,
        onDelete: () =>
            ref.read(savedRoutesProvider.notifier).remove(plan[i].route.id),
        onNavigate: () => _navigateRoute(plan[i].route),
        onOpen: () => _useRoute(plan[i].route),
      ),
    );
  }

  void _useRoute(SavedRoute route) {
    final spot = _spotFromRoute(route);
    if (spot != null) {
      ref.read(selectedSpotProvider.notifier).state = spot;
      ref.read(tabIndexProvider.notifier).state = 1;
    }
  }

  Future<void> _navigateRoute(SavedRoute route) async {
    final lang = ref.read(appLanguageProvider);
    final spot = kSpotById[route.spotId];
    final lat = spot?.lat ?? route.lat;
    final lng = spot?.lng ?? route.lng;
    if (lat == null || lng == null) return;
    final name = spot == null
        ? _localizedRouteName(route, lang)
        : spotDisplayName(spot, lang);
    final appUri = Uri(scheme: 'kakaomap', host: 'route', queryParameters: {
      'ep': '$lat,$lng',
      'ename': name,
      'by': 'PUBLICTRANSIT'
    });
    final webUri = Uri.https('map.kakao.com', '/link/to/$name,$lat,$lng');
    if (await canLaunchUrl(appUri)) {
      await launchUrl(appUri, mode: LaunchMode.externalApplication);
      return;
    }
    if (await canLaunchUrl(webUri)) {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(_navUnavailable(lang)),
      backgroundColor: _C.primary,
    ));
  }

  // ignore: unused_element
  Future<void> _rescheduleRoute(SavedRoute route) async {
    final pickedDate = await showDatePicker(
        context: context,
        initialDate: route.savedAt,
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 365)));
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(route.savedAt));
    if (pickedTime == null) return;
    final scheduled = DateTime(pickedDate.year, pickedDate.month,
        pickedDate.day, pickedTime.hour, pickedTime.minute);
    await ref
        .read(savedRoutesProvider.notifier)
        .reschedule(route.id, scheduled);
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({
    required this.lang,
    required this.spotCount,
    required this.editMode,
    required this.hasRoutes,
    required this.onToggleEdit,
  });
  final AppLanguage lang;
  final int spotCount;
  final bool editMode;
  final bool hasRoutes;
  final VoidCallback onToggleEdit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                _routeLabel(lang).toUpperCase(),
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.12 * 11,
                  color: _C.ink2,
                ),
              ),
              const Spacer(),
              if (hasRoutes)
                GestureDetector(
                  onTap: onToggleEdit,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: editMode ? _C.primary : _C.surfaceLow,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: editMode ? _C.primary : _C.outlineV,
                      ),
                    ),
                    child: Text(
                      editMode ? 'DONE' : 'EDIT',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.12 * 11,
                        color: editMode ? Colors.white : _C.ink2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // big spot count
              RichText(
                text: TextSpan(
                  children: [
                    TextSpan(
                      text: '$spotCount',
                      style: GoogleFonts.montserrat(
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.03 * 40,
                        height: 1,
                        color: _C.ink,
                      ),
                    ),
                    TextSpan(
                      text: '  ${_spotsWord(lang, spotCount)}',
                      style: GoogleFonts.inter(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: _C.ink2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Date Tab Bar ──────────────────────────────────────────────────────────────

class _DateTabBar extends StatelessWidget {
  const _DateTabBar({
    required this.dateKeys,
    required this.selected,
    required this.onSelect,
  });
  final List<String> dateKeys;
  final String? selected;
  final void Function(String) onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        itemCount: dateKeys.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (ctx, i) {
          final key = dateKeys[i];
          final isSelected = key == selected;
          return GestureDetector(
            onTap: () => onSelect(key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: isSelected ? _C.ink : _C.surfaceLow,
                borderRadius: BorderRadius.circular(999),
              ),
              alignment: Alignment.center,
              child: Text(
                DateFormat('M/d (E)').format(DateTime.parse(key)).toUpperCase(),
                style: GoogleFonts.inter(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.02 * 11,
                  color: isSelected ? _C.surface : _C.ink2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Timeline Row ──────────────────────────────────────────────────────────────

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    super.key,
    required this.item,
    required this.next,
    required this.weather,
    required this.index,
    required this.total,
    required this.lang,
    required this.editMode,
    this.isCurrent = false,
    required this.onDelete,
    required this.onNavigate,
    required this.onOpen,
  });

  final DayPlanItem item;
  final DayPlanItem? next;

  /// 머무는 동안의 날씨. 예보가 없는 날이면 null이다.
  final WeatherCondition? weather;
  final int index;
  final int total;
  final AppLanguage lang;
  final bool editMode;

  /// 지도에서 보고 있는 시각의 장소인지
  final bool isCurrent;
  final VoidCallback? onDelete;
  final VoidCallback onNavigate;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final route = item.route;
    final isFirst = index == 0;
    final isLast = index == total - 1;
    final dotColor = isFirst ? _C.tertiary : _C.surface;
    final travel = next?.travel;
    final weather = this.weather;
    final hours = kSpotById[route.spotId]?.hours ?? '';
    // 비를 맞는 곳에 비가 오면 눈에 띄게 한다
    final wet = item.isOutdoor == true && (weather?.isBad ?? false);

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── index column ─────────────────────────────────────
          SizedBox(
            width: 32,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${index + 1}',
                textAlign: TextAlign.center,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _C.ink,
                ),
              ),
            ),
          ),

          const SizedBox(width: 10),

          // ── dot + vertical line ───────────────────────────────
          SizedBox(
            width: 22,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: dotColor,
                    border: Border.all(color: _C.primary, width: 2),
                  ),
                ),
                if (!isLast)
                  Container(
                    width: 2,
                    height: travel == null ? 82 : 108,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          _C.outlineV,
                          _C.outlineV.withValues(alpha: 0.3),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(width: 10),

          // ── card ──────────────────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: editMode ? null : onOpen,
                  child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      color:
                          isCurrent ? const Color(0xFFFFECE3) : _C.surfaceLow,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        // drag handle (edit mode only)
                        if (editMode)
                          ReorderableDragStartListener(
                            index: index,
                            child: Container(
                              width: 28,
                              height: 90,
                              decoration: const BoxDecoration(
                                color: _C.surfaceCt,
                                borderRadius: BorderRadius.horizontal(
                                    left: Radius.circular(24)),
                              ),
                              child: const Icon(Icons.drag_indicator_rounded,
                                  size: 16, color: _C.outline),
                            ),
                          ),

                        // photo
                        ClipRRect(
                          borderRadius: BorderRadius.only(
                            topLeft: Radius.circular(editMode ? 0 : 24),
                            bottomLeft: Radius.circular(editMode ? 0 : 24),
                          ),
                          child: SizedBox(
                            width: 72,
                            height: 90,
                            child: route.photoUrl != null
                                ? Image.network(
                                    route.photoUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        _PhotoFallback(route: route),
                                  )
                                : _PhotoFallback(route: route),
                          ),
                        ),

                        // info
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 12, 40, 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _displayRouteName(route, lang),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.montserrat(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: -0.01 * 15,
                                    color: _C.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _categoryText(route, lang),
                                  style: GoogleFonts.inter(
                                      fontSize: 11, color: _C.ink2),
                                ),
                                const SizedBox(height: 8),
                                // 좁거나 글씨가 크면 도착 날씨를 다음 줄에 적는다
                                Wrap(
                                  spacing: 7,
                                  runSpacing: 2,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      DateFormat('HH:mm').format(item.arrival),
                                      style: GoogleFonts.jetBrainsMono(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: _C.ink),
                                    ),
                                    if (weather != null)
                                      Icon(weatherIcon(weather),
                                          size: 13,
                                          semanticLabel:
                                              weatherLabelFor(lang, weather),
                                          color: wet
                                              ? _C.tertiary
                                              : _C.outline),
                                    if (wet || hours.isNotEmpty)
                                      Text(
                                        wet
                                            ? arrivalWeatherLabel(
                                                lang, weather!)
                                            : hours,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.jetBrainsMono(
                                            fontSize: 10,
                                            color: wet
                                                ? _C.tertiary
                                                : _C.outline),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // delete button — bottom right (edit mode only)
                  if (editMode)
                    Positioned(
                      bottom: 24,
                      right: 10,
                      child: GestureDetector(
                        onTap: onDelete,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFBA1A1A),
                          ),
                          child: const Icon(Icons.close_rounded,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  // nav button — bottom right (normal mode only)
                  if (!editMode)
                    Positioned(
                      bottom: 24,
                      right: 10,
                      child: GestureDetector(
                        onTap: onNavigate,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: _C.primaryC,
                          ),
                          child: const Icon(Icons.near_me_rounded,
                              size: 13, color: _C.onPrimaryC),
                        ),
                      ),
                    ),
                ],
              ),
                ),
                if (travel != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Row(
                      children: [
                        Icon(travelIcon(travel), size: 14, color: _C.outline),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            travelLabel(lang, travel),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                                fontSize: 11.5, color: _C.ink2),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _categoryText(SavedRoute route, AppLanguage lang) {
    final tags =
        kSpotById[route.spotId]?.tags.map((t) => t.toLowerCase()).toSet() ??
            {};
    if (tags.isEmpty && route.isMeal) {
      return switch (lang) {
        AppLanguage.ko => '음식점·카페',
        AppLanguage.en => 'Food & café',
        AppLanguage.ja => '飲食店・カフェ',
        AppLanguage.zh => '餐饮',
      };
    }
    if (tags.contains('restaurant')) {
      return switch (lang) {
        AppLanguage.ko => '음식점',
        AppLanguage.en => 'Restaurant',
        AppLanguage.ja => 'レストラン',
        AppLanguage.zh => '餐厅',
      };
    }
    if (tags.contains('cafe')) {
      return switch (lang) {
        AppLanguage.ko => '카페',
        AppLanguage.en => 'Café',
        AppLanguage.ja => 'カフェ',
        AppLanguage.zh => '咖啡厅',
      };
    }
    if (tags.contains('oreum') || tags.contains('오름')) {
      return switch (lang) {
        AppLanguage.ko => '오름',
        AppLanguage.en => 'Oreum',
        AppLanguage.ja => '오름',
        AppLanguage.zh => '山丘',
      };
    }
    return switch (lang) {
      AppLanguage.ko => '관광지',
      AppLanguage.en => 'Attraction',
      AppLanguage.ja => '観光地',
      AppLanguage.zh => '景点',
    };
  }
}

class _PhotoFallback extends StatelessWidget {
  const _PhotoFallback({required this.route});
  final SavedRoute route;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _C.surfaceCt,
      alignment: Alignment.center,
      child: Text(route.spotEmoji, style: const TextStyle(fontSize: 26)),
    );
  }
}

// ── Suggestions ───────────────────────────────────────────────────────────────

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.lang,
    required this.suggestion,
    required this.onApply,
  });

  final AppLanguage lang;
  final FlowSuggestion suggestion;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: _C.primaryC,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _suggestionTitle(lang),
            style: GoogleFonts.inter(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _C.onPrimaryC,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            suggestionLabel(lang, suggestion),
            style: GoogleFonts.inter(
              fontSize: 13,
              height: 1.5,
              color: _C.onPrimaryC,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: onApply,
            style: FilledButton.styleFrom(
              backgroundColor: _C.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: Text(_applyLabel(lang)),
          ),
        ],
      ),
    );
  }
}

class _DetourStrip extends StatelessWidget {
  const _DetourStrip({
    required this.lang,
    required this.detours,
    required this.onAdd,
  });

  final AppLanguage lang;
  final List<DetourSpot> detours;
  final ValueChanged<DetourSpot> onAdd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          _detourTitle(lang),
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: _C.ink,
          ),
        ),
        const SizedBox(height: 10),
        for (final detour in detours)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: AppSpotImage(
                      spot: detour.ranked.spot, height: 56, borderRadius: 16),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spotDisplayName(detour.ranked.spot, lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: _C.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _detourLabel(lang, detour),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            GoogleFonts.inter(fontSize: 12, color: _C.ink2),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => onAdd(detour),
                  tooltip: tr(lang, 'add'),
                  color: _C.primary,
                  icon: const Icon(Icons.add_circle_rounded),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

// ── Empty State ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.lang});
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                  color: _C.surfaceLow,
                  shape: BoxShape.circle,
                  border: Border.all(color: _C.outlineV, width: 1.5)),
              child:
                  const Icon(Icons.map_outlined, size: 32, color: _C.outline),
            ),
            const SizedBox(height: 20),
            Text(
              _emptyTitle(lang),
              textAlign: TextAlign.center,
              style: GoogleFonts.montserrat(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.02 * 18,
                color: _C.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _emptySub(lang),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(fontSize: 13, color: _C.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

// ── helpers ───────────────────────────────────────────────────────────────────

Spot? _spotFromRoute(SavedRoute route) {
  final local = kSpotById[route.spotId];
  if (local != null) return local;
  final lat = route.lat;
  final lng = route.lng;
  if (lat == null || lng == null) return null;
  return Spot(
    id: route.spotId,
    nameEn: route.spotName,
    emoji: route.spotEmoji,
    sub: '',
    category: route.category ?? SpotCategory.outdoor,
    region: lat < 33.33 ? SpotRegion.seogwipo : SpotRegion.jejuCity,
    nearestStop: '',
    stopId: '',
    busRoutes: const ['KakaoMap'],
    bgColor: AppColors.greenBg,
    accentColor: route.accent,
    fee: route.fee,
    hours: 'Check before visit',
    tags: const ['api', 'saved'],
    altSpotId: null,
    contentId: route.contentId ?? '',
    lat: lat,
    lng: lng,
  )..photoUrl = route.photoUrl;
}

String _localizedRouteName(SavedRoute route, AppLanguage lang) {
  final source =
      route.koreanName?.isNotEmpty == true ? route.koreanName! : route.spotName;
  return localizeKoreanTourText(source, lang, titleCase: true);
}

String _displayRouteName(SavedRoute route, AppLanguage lang) {
  final spot = kSpotById[route.spotId];
  if (spot != null) return spotDisplayName(spot, lang);
  return _localizedRouteName(route, lang);
}

String _routeLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '여정',
      AppLanguage.en => 'Route',
      AppLanguage.ja => 'ルート',
      AppLanguage.zh => '路线',
    };

String _spotsWord(AppLanguage lang, int n) => switch (lang) {
      AppLanguage.ko => '곳',
      AppLanguage.en => n == 1 ? 'spot' : 'spots',
      AppLanguage.ja => 'ヶ所',
      AppLanguage.zh => '处',
    };

String _dragHint(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '길게 눌러 드래그해서 순서를 바꾸세요',
      AppLanguage.en => 'Long-press to drag and reorder',
      AppLanguage.ja => '長押しでドラッグして並べ替え',
      AppLanguage.zh => '长按拖动以调整顺序',
    };

String _suggestionTitle(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '순서를 바꾸면 더 좋아요',
      AppLanguage.en => 'A better order for this day',
      AppLanguage.ja => '順番を変えるともっと楽です',
      AppLanguage.zh => '换个顺序更合适',
    };

String _applyLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '이 순서로 바꾸기',
      AppLanguage.en => 'Use this order',
      AppLanguage.ja => 'この順番にする',
      AppLanguage.zh => '使用此顺序',
    };

String _reorderedLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '순서를 바꿨어요. 방문 시각은 그대로예요.',
      AppLanguage.en => 'Order changed. Visit times stay the same.',
      AppLanguage.ja => '順番を変えました。訪問時刻はそのままです。',
      AppLanguage.zh => '已调整顺序，到访时间不变。',
    };

String _undoLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '되돌리기',
      AppLanguage.en => 'Undo',
      AppLanguage.ja => '元に戻す',
      AppLanguage.zh => '撤销',
    };

String _detourTitle(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '가는 길에 들를 만한 곳',
      AppLanguage.en => 'Worth a stop on the way',
      AppLanguage.ja => '途中で寄れる場所',
      AppLanguage.zh => '顺路可去的地方',
    };

String _detourLabel(AppLanguage lang, DetourSpot detour) {
  final order = detour.afterIndex + 1;
  final minutes = detour.extraMinutes;
  return switch (lang) {
    AppLanguage.ko => '$order번 다음, 이동 약 $minutes분 추가',
    AppLanguage.en => 'After stop $order, about $minutes min extra',
    AppLanguage.ja => '$order番の次、移動は約$minutes分増',
    AppLanguage.zh => '第$order站之后，路程约增加$minutes分钟',
  };
}

String _navUnavailable(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '카카오맵을 열 수 없습니다.',
      AppLanguage.en => 'Kakao Map could not be opened.',
      AppLanguage.ja => 'Kakao Mapを開けませんでした。',
      AppLanguage.zh => '无法打开 Kakao Map。',
    };

String _emptyTitle(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '아직 비어있어요',
      AppLanguage.en => 'Empty for now',
      AppLanguage.ja => 'まだ空です',
      AppLanguage.zh => '尚为空',
    };

String _emptySub(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => 'Move 탭에서 관광지를 추가해보세요',
      AppLanguage.en => 'Add spots from the Move tab',
      AppLanguage.ja => '移動タブからスポットを追加',
      AppLanguage.zh => '从移动页添加景点',
    };
