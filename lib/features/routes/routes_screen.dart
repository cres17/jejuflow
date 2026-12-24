import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/colors.dart';
import '../../core/constants/spot_data.dart';
import '../../core/models/saved_route.dart';
import '../../core/models/spot.dart';
import '../../core/models/weather.dart' show WeatherCondition;
import '../../core/utils/flow_planner.dart';
import '../../core/utils/jeju_travel.dart';
import '../../core/utils/journey.dart';
import '../../core/utils/route_utils.dart';
import '../../core/utils/trip_finder.dart';
import '../../providers/app_providers.dart';
import '../../shared/trip_labels.dart';
import 'add_place_sheet.dart';
import 'day_labels.dart';
import 'day_map.dart';
import 'day_player.dart';
import 'leg_guide.dart';
import 'map_view.dart';
import 'order_compare.dart';
import 'place_thumb.dart';
import 'plan_list.dart';

const _paper = Color(0xFFFCF9F2);

/// 장소마다 다른 색. 지도의 핀과 길, 시간표의 번호가 같은 색을 쓴다.
const _palette = [
  Color(0xFFE4570C),
  Color(0xFF2E8055),
  Color(0xFF8B4BC4),
  Color(0xFFD0386A),
  Color(0xFF9A6A0C),
  Color(0xFF0E7F8C),
  Color(0xFF4B55C6),
  Color(0xFF7A4B33),
];

/// 시트가 멈추는 높이
enum _Snap { high, guide, middle, low }

/// 화면 가득한 지도와, 끌어올려 바로 고치는 하루 시간표.
class RoutesScreen extends ConsumerStatefulWidget {
  const RoutesScreen({super.key});

  @override
  ConsumerState<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends ConsumerState<RoutesScreen>
    with TickerProviderStateMixin {
  late final MapView _view;
  late final AnimationController _slide;
  late final InnerBack _innerBack;
  final _scroll = ScrollController();
  final _time = ValueNotifier<DateTime>(DateTime(0));

  late final ItinerarySession _session;

  _Snap _snap = _Snap.middle;
  double? _sheetTop;
  double _slideFrom = 0;
  Map<_Snap, double> _tops = const {};

  /// 시간표에서 펼친 일정
  String? _openedId;

  /// 자세히 보는 이동이 떠나는 장소의 순번
  int? _leg;
  bool _comparing = false;
  bool _playing = false;

  /// 하루를 이어 볼 때 머물거나 가고 있는 장소의 순번
  int? _stop;

  /// 지도에서 고른 들를 곳
  String? _pickedDetour;
  List<DayPlanItem> _plan = const [];
  String? _shown;

  AppLanguage get _lang => ref.read(appLanguageProvider);
  SavedRoutesNotifier get _routes => ref.read(savedRoutesProvider.notifier);
  Map<String, int> get _colors => _session.colors;
  DateTime? get _day => _session.day;
  set _day(DateTime? day) => _session.day = day;

  @override
  void initState() {
    super.initState();
    _view = MapView(this);
    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )
      ..addListener(_moveSheet)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _showOnMapNextFrame();
      });
    _innerBack = ref.read(innerBackProvider)..close = _closeInner;
    _session = ref.read(itinerarySessionProvider);
    // 비어 있는 날은 보고 있던 하루만 남긴다
    _session.addedDays.removeWhere((day) => day != _day);
  }

  @override
  void dispose() {
    if (_innerBack.close == _closeInner) _innerBack.close = null;
    _slide.dispose();
    _view.dispose();
    _scroll.dispose();
    _time.dispose();
    super.dispose();
  }

  // ── 시트 ──

  /// 화면 높이에 맞춰 시트가 멈출 자리를 정한다.
  void _layOut(Size size, EdgeInsets safe) {
    final chips = safe.top + 68;
    final high = chips + 6;
    final low = math.max(high + 80, size.height - _dockHeight(safe) - 128);
    final middle = math.min(size.height * 0.48, low - 40);
    final before = _tops[_snap];
    _tops = {
      _Snap.high: high,
      _Snap.guide: math.max(high, math.min(middle, size.height - 500)),
      _Snap.middle: math.max(high, middle),
      _Snap.low: low,
    };
    // 화면을 돌리면 같은 높이의 새 자리로 옮긴다
    if (!_slide.isAnimating && _sheetTop == before) _sheetTop = _tops[_snap];
    final top = _sheetTop!;
    _view.frame = Rect.fromLTRB(
      0,
      chips,
      size.width,
      math.max(chips + 70, top - (_playing ? 116 : 58)),
    );
  }

  /// 화면 아래 탭이 차지하는 높이
  static double _dockHeight(EdgeInsets safe) => safe.bottom + 90;

  void _snapTo(_Snap snap) {
    _snap = snap;
    final target = _tops[snap];
    if (target == null) return;
    if (_view.still || _sheetTop == target) {
      setState(() => _sheetTop = target);
      _showOnMapNextFrame();
      return;
    }
    _slideFrom = _sheetTop ?? target;
    _slide.forward(from: 0);
  }

  void _moveSheet() {
    final target = _tops[_snap]!;
    final t = Curves.easeOutCubic.transform(_slide.value);
    setState(() => _sheetTop = _slideFrom + (target - _slideFrom) * t);
  }

  void _dragSheet(DragUpdateDetails details) {
    _slide.stop();
    setState(() {
      _pickedDetour = null;
      _sheetTop = (_sheetTop! + details.delta.dy)
          .clamp(_tops[_Snap.high]!, _tops[_Snap.low]!);
    });
  }

  void _releaseSheet(DragEndDetails details) {
    final landing = _sheetTop! + details.velocity.pixelsPerSecond.dy * 0.12;
    final stops = _isFocused
        ? const [_Snap.high, _Snap.guide, _Snap.low]
        : const [_Snap.high, _Snap.middle, _Snap.low];
    _snapTo(stops.reduce((a, b) =>
        (_tops[a]! - landing).abs() <= (_tops[b]! - landing).abs() ? a : b));
  }

  /// 하루 대신 이동 하나나 순서 비교를 보고 있는지
  bool get _isFocused => _leg != null || _comparing;

  // ── 지도 ──

  /// 시트가 자리를 잡은 뒤의 크기에 맞춘다.
  void _showOnMapNextFrame() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _showOnMap());

  /// 지금 보고 있는 것이 모두 들어오게 지도를 맞춘다.
  void _showOnMap() {
    if (!mounted) return;
    final leg = _leg;
    if (leg != null && leg + 1 < _plan.length) {
      final trip = _plan[leg + 1].travel;
      if (trip != null) {
        return _view.show(trip.path, closest: 220, smallestKm: 0.5);
      }
    }
    final opened =
        _plan.where((item) => item.route.id == _openedId).firstOrNull;
    if (opened?.point case final point?) {
      return _view.show([point], closest: 17);
    }
    _view.show([
      for (final item in _plan) ...[
        if (item.point case final point?) point,
        ...?item.travel?.path,
      ],
    ]);
  }

  Color _colorOf(DayPlanItem item) =>
      _palette[_colors[item.route.id]! % _palette.length];

  /// 새 일정에 이 날 아직 쓰지 않은 색을 준다.
  void _assignColors(List<DayPlanItem> plan) {
    final used = <int>{};
    for (final item in plan) {
      final id = item.route.id;
      final color = _colors[id];
      if (color != null && used.add(color)) continue;
      final taken = {
        ...used,
        for (final other in plan)
          if (_colors[other.route.id] case final color? when other != item)
            color,
      };
      var next = 0;
      while (taken.contains(next)) {
        next++;
      }
      _colors[id] = next;
      used.add(next);
    }
  }

  // ── 열고 닫기 ──

  void _openLeg(int leg) {
    if (leg + 1 >= _plan.length || _plan[leg + 1].travel == null) return;
    setState(() {
      _leg = leg;
      _openedId = null;
      _pickedDetour = null;
      _playing = false;
    });
    _rewind();
    _snapTo(_Snap.guide);
  }

  /// 안쪽에 연 것을 하나 닫는다. 닫을 것이 없으면 false다.
  bool _closeInner() {
    final picked = _pickedDetour != null;
    if (!picked && !_isFocused && !_playing && _openedId == null) return false;
    final wasGuide = _isFocused || _playing;
    setState(() {
      _pickedDetour = null;
      if (picked) return;
      _leg = null;
      _comparing = false;
      _playing = false;
      _stop = null;
      _openedId = null;
    });
    if (!picked) {
      wasGuide ? _snapTo(_Snap.middle) : _showOnMap();
    }
    return true;
  }

  void _toggle(DayPlanItem item) {
    setState(() {
      _pickedDetour = null;
      _openedId = item.route.id == _openedId ? null : item.route.id;
    });
    _showOnMap();
  }

  void _openPlayer() {
    final first = _plan.first.arrival;
    final now = DateTime.now();
    _time.value = DateUtils.isSameDay(now, first) && now.isAfter(first)
        ? now
        : first;
    setState(() {
      _playing = true;
      _openedId = null;
      _pickedDetour = null;
    });
    _snapTo(_Snap.low);
  }

  void _rewind() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _selectDay(DateTime day) {
    setState(() {
      _day = day;
      _leg = null;
      _comparing = false;
      _playing = false;
      _stop = null;
      _openedId = null;
      _pickedDetour = null;
    });
    _rewind();
    if (_snap == _Snap.guide || _snap == _Snap.low) _snapTo(_Snap.middle);
  }

  // ── 고치기 ──

  /// 고친 다음 되돌릴 수 있게 알린다.
  Future<void> _edit(String message, Future<void> Function() change) async {
    final before = ref.read(savedRoutesProvider).valueOrNull ?? const [];
    final day = _day;
    final routes = _routes;
    final lang = _lang;
    // 마지막 장소를 빼거나 옮겨도 보던 날에 머문다
    if (day != null) _session.addedDays.add(day);
    await change();
    if (!mounted) return;
    final after = ref.read(savedRoutesProvider).valueOrNull ?? const [];
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
            16, 0, 16, _dockHeight(MediaQuery.paddingOf(context))),
        content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: undoLabel(lang),
          onPressed: () {
            routes.undo(before, after);
            if (mounted) setState(() => _day = day);
          },
        ),
      ));
  }

  Future<void> _reorder(List<String> ids) =>
      _edit(reorderedLabel(_lang), () => _routes.reorderVisitsOfDay(ids));

  Future<void> _applySuggestion(FlowSuggestion suggestion) async {
    _closeInner();
    await _reorder(suggestion.ids);
  }

  Future<void> _addPlace({int? only}) async {
    final day = _day!;
    final picked = await showAddPlaceSheet(context, day: day, only: only);
    if (picked != null) await _insert(picked);
  }

  Future<void> _insert(PickedPlace picked) async {
    final (:spot, :detour) = picked;
    final day = _day!;
    final name = spotDisplayName(spot, _lang);
    setState(() => _pickedDetour = null);
    if (detour == null) {
      return _edit(addedLabel(_lang, name),
          () => _routes.add(buildSavedRoute(spot, null, scheduledAt: day)));
    }
    final plan = ref.read(dayFlowProvider(dayKeyOf(day))).plan;
    if (!hasVisitTime(plan[detour.afterIndex].route)) {
      // 시각을 정하지 않은 날이면 새 장소도 정하지 않고 순서만 맞춘다
      final route = buildSavedRoute(spot, null, scheduledAt: day);
      final ids = [for (final item in plan) item.route.id]
        ..insert(detour.afterIndex + 1, route.id);
      return _edit(addedLabel(_lang, name), () async {
        await _routes.add(route);
        await _routes.reorderVisitsOfDay(ids);
      });
    }
    final route = buildSavedRoute(spot, null, scheduledAt: detour.arrival);
    await _edit(
      addedLabel(_lang, name),
      () => _routes.updateDay(insertVisit(plan, route, detour.afterIndex,
          choices: ref.read(tripChoicesProvider))),
    );
  }

  Future<void> _changeTime(DayPlanItem item) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(item.arrival),
    );
    if (picked == null) return;
    final day = item.route.savedAt;
    await _routes.reschedule(
      item.route.id,
      DateTime(day.year, day.month, day.day, picked.hour, picked.minute),
    );
  }

  Future<DateTime?> _pickDate(DateTime initial) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return showDatePicker(
      context: context,
      initialDate: initial.isBefore(today) ? today : initial,
      firstDate: today.subtract(const Duration(days: 1)),
      lastDate: today.add(const Duration(days: 365)),
    );
  }

  Future<void> _moveDay(DayPlanItem item) async {
    final from = item.route.savedAt;
    final picked = await _pickDate(from);
    if (picked == null || DateUtils.isSameDay(picked, from)) return;
    await _edit(
      movedDayLabel(_lang, picked),
      () => _routes.reschedule(
        item.route.id,
        DateTime(
            picked.year, picked.month, picked.day, from.hour, from.minute),
      ),
    );
  }

  Future<void> _addDay() async {
    final picked = await _pickDate(_day!.add(const Duration(days: 1)));
    if (picked == null || !mounted) return;
    final day = DateTime(picked.year, picked.month, picked.day);
    _session.addedDays.add(day);
    _selectDay(day);
  }

  void _showInfo(SavedRoute route) {
    final spot = _spotOf(route);
    if (spot != null) _openSpot(spot);
  }

  void _openSpot(Spot spot) {
    ref.read(selectedSpotProvider.notifier).state = spot;
    ref.read(tabIndexProvider.notifier).state = 1;
  }

  /// [from]에서 [to]까지 가는 대중교통 길을 카카오맵에서 연다.
  Future<void> _openKakao(DayPlanItem to, {GeoPoint? from}) async {
    final point = to.point;
    if (point == null) return;
    final (:lat, :lng) = point;
    final name = _nameOf(to);
    final app = Uri(scheme: 'kakaomap', host: 'route', queryParameters: {
      if (from != null) 'sp': '${from.lat},${from.lng}',
      'ep': '$lat,$lng',
      'ename': name,
      'by': 'PUBLICTRANSIT',
    });
    final web = Uri.https('map.kakao.com', '/link/to/$name,$lat,$lng');
    for (final uri in [app, web]) {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
        return;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(kakaoUnavailableLabel(_lang))));
  }

  String _nameOf(DayPlanItem item) => _routeName(item.route, _lang);

  // ── 화면 ──

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final routes = ref.watch(savedRoutesProvider);
    return Scaffold(
      backgroundColor: const Color(0xFFBFE0E3),
      // 장소를 검색하는 동안 지도와 시트가 눌리지 않게 한다
      resizeToAvoidBottomInset: false,
      body: routes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const SizedBox.shrink(),
        data: (routes) => _buildDay(context, routes, lang),
      ),
    );
  }

  /// 일정이 있는 날과 새로 추가한 날. 아무것도 없으면 오늘이다.
  Map<DateTime, int> _daysOf(List<SavedRoute> routes) {
    final counts = <DateTime, int>{
      for (final day in _session.addedDays) day: 0,
    };
    for (final route in routes) {
      final at = route.savedAt;
      final day = DateTime(at.year, at.month, at.day);
      counts[day] = (counts[day] ?? 0) + 1;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (counts.isEmpty) counts[today] = 0;
    final sorted = counts.keys.toList()..sort();
    if (_day == null || !counts.containsKey(_day)) {
      _day = sorted.lastWhere((day) => !day.isAfter(today),
          orElse: () => sorted.first);
    }
    return {for (final day in sorted) day: counts[day]!};
  }

  Widget _buildDay(
      BuildContext context, List<SavedRoute> routes, AppLanguage lang) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    _view.still = MediaQuery.disableAnimationsOf(context);
    final days = _daysOf(routes);
    final day = _day!;
    final flow = ref.watch(dayFlowProvider(dayKeyOf(day)));
    final choices = ref.watch(tripChoicesProvider);
    _plan = flow.plan;
    _assignColors(flow.plan);
    final suggestion = _liveSuggestion(flow);
    if (suggestion == null) _comparing = false;
    // 되돌리거나 다른 탭에서 고쳐 보던 이동이 없어졌으면 하루로 돌아간다
    if (_leg case final leg?
        when leg + 1 >= flow.plan.length ||
            flow.plan[leg + 1].travel == null) {
      _leg = null;
    }
    if (flow.plan.isEmpty) _playing = false;
    _layOut(size, safe);
    _showWhenChanged(flow, choices);

    final compared = _comparing
        ? buildDayPlan(
            reorderVisits(
                [for (final item in flow.plan) item.route], suggestion!.ids),
            kSpotById,
            choices: choices,
          )
        : null;
    final journey = _playing ? Journey(flow.plan) : null;
    final detours = _isFocused || _playing
        ? const <DetourSpot>[]
        : flow.detours.take(7).toList();
    final top = _sheetTop!;
    final above = size.height - top + 8;
    final showsControls = top > _tops[_Snap.high]! + 60 && !_playing;
    final picked = detours
        .where((detour) => detour.ranked.spot.id == _pickedDetour)
        .firstOrNull;

    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            label: mapLabel(lang),
            container: true,
            child: DayMap(
              view: _view,
              scene: _sceneOf(flow, compared, journey, detours),
              lang: lang,
              time: _time,
              onTapPin: (index) {
                if (_isFocused || _playing) return;
                _toggle(flow.plan[index]);
                if (_snap == _Snap.low) _snapTo(_Snap.middle);
              },
              onTapLeg: (index) {
                if (!_comparing) _openLeg(index);
              },
              onTapDetour: (index) => setState(
                  () => _pickedDetour = detours[index].ranked.spot.id),
              onTapEmpty: () => setState(() => _pickedDetour = null),
            ),
          ),
        ),
        Positioned(
          top: safe.top + 10,
          left: 0,
          right: 0,
          child: _DayChips(
            days: days,
            selected: day,
            lang: lang,
            onSelect: _selectDay,
            onAdd: _addDay,
          ),
        ),
        if (picked != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: above,
            child: _DetourCard(
              detour: picked,
              lang: lang,
              onOpen: () => _openSpot(picked.ranked.spot),
              onInsert: () =>
                  _insert((spot: picked.ranked.spot, detour: picked)),
            ),
          )
        else if (showsControls)
          Positioned(
            left: 12,
            right: 12,
            bottom: above,
            child: _MapControls(
              lang: lang,
              onPlay: flow.plan.isEmpty || _isFocused ? null : _openPlayer,
              onFit: () {
                setState(() => _openedId = null);
                _showOnMap();
              },
              onZoom: _view.zoom,
            ),
          ),
        if (journey != null && journey.stops.isNotEmpty)
          Positioned(
            left: 10,
            right: 10,
            bottom: above,
            child: DayPlayer(
              plan: flow.plan,
              journey: journey,
              forecasts: flow.forecasts,
              colorOf: _colorOf,
              nameOf: _nameOf,
              lang: lang,
              time: _time,
              onStopChanged: (stop) => setState(() => _stop = stop),
              onClose: _closeInner,
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: top,
          height: size.height - top,
          child: Material(
            color: _paper,
            elevation: 12,
            shadowColor: const Color(0x401C1C18),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragUpdate: _dragSheet,
                  onVerticalDragEnd: _releaseSheet,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: AppColors.separator,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        _headerOf(flow, suggestion, lang),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _bodyOf(
                      flow, suggestion, compared, choices, lang, safe),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 닫지 않은 순서 변경 제안
  FlowSuggestion? _liveSuggestion(DayFlow flow) =>
      _session.dismissed.contains(_orderKey(flow.plan))
          ? null
          : flow.suggestion;

  String _orderKey(List<DayPlanItem> plan) =>
      [dayKeyOf(_day!), for (final item in plan) item.route.id].join('|');

  /// 보고 있는 것이 달라졌을 때만 지도를 다시 맞춘다. 직접 끈 지도는 그대로 둔다.
  void _showWhenChanged(DayFlow flow, TripChoices choices) {
    final shown = '${_orderKey(flow.plan)} $_leg $_comparing ${choices.length} '
        '${flow.plan.map((item) => item.travel?.minutes).join(',')}';
    if (shown == _shown) return;
    _shown = shown;
    _showOnMapNextFrame();
  }

  MapScene _sceneOf(DayFlow flow, List<DayPlanItem>? compared,
      Journey? journey, List<DetourSpot> detours) {
    final plan = compared ?? flow.plan;
    List<MapLeg> legsOf(List<DayPlanItem> plan) => [
          for (final (index, item) in plan.indexed)
            if (item.travel case final trip?)
              MapLeg(index: index - 1, color: _colorOf(item), trip: trip),
        ];
    final leg = _leg;
    return MapScene(
      pins: [
        for (final (index, item) in plan.indexed)
          if (item.point case final point?)
            MapPin(
              index: index,
              point: point,
              name: _nameOf(item),
              color: _colorOf(item),
              isCurrent:
                  item.route.id == _openedId || (_playing && index == _stop),
              warns: needsAttention(item, flow.forecasts),
            ),
      ],
      legs: legsOf(plan),
      before: compared == null ? const [] : legsOf(flow.plan),
      detours: [
        for (final (index, detour) in detours.indexed)
          MapDetour(
            index: index,
            point: (lat: detour.ranked.spot.lat, lng: detour.ranked.spot.lng),
            name: spotDisplayName(detour.ranked.spot, _lang),
            color: detour.ranked.spot.tags.contains('cafe')
                ? const Color(0xFF96694A)
                : detour.ranked.spot.isMeal
                    ? const Color(0xFFC9602B)
                    : const Color(0xFF5B8F63),
            isPicked: detour.ranked.spot.id == _pickedDetour,
          ),
      ],
      guide: leg == null
          ? null
          : switch (flow.plan[leg + 1]) {
              DayPlanItem(:final travel?) && final item => (
                  leg: leg,
                  trip: travel,
                  color: _colorOf(item)
                ),
              _ => null,
            },
      journey: journey,
      forecasts: flow.forecasts,
    );
  }

  Widget _headerOf(
      DayFlow flow, FlowSuggestion? suggestion, AppLanguage lang) {
    final plan = flow.plan;
    final clock = DateFormat('HH:mm');
    if (_leg case final leg?) {
      final to = plan[leg + 1];
      return _FocusHeader(
        title: _nameOf(to),
        note: '${clock.format(to.setOff!)} – ${clock.format(to.arrival)}',
        trailing: durationLabel(lang, to.travel!.minutes),
        color: _colorOf(to),
        lang: lang,
        onBack: _closeInner,
      );
    }
    if (_comparing) {
      return _FocusHeader(
        title: reorderLabel(lang),
        lang: lang,
        onBack: _closeInner,
      );
    }
    final travelMinutes =
        plan.fold(0, (sum, item) => sum + (item.travel?.minutes ?? 0));
    return _DayHeader(
      title: plan.isEmpty
          ? emptyDayLabel(lang)
          : '${clock.format(plan.first.arrival)} – ${clock.format(plan.last.departure)}',
      summary: plan.isEmpty
          ? null
          : daySummaryLabel(lang, plan.length, travelMinutes),
      lang: lang,
      onAdd: _addPlace,
      onReorder: suggestion == null || _playing
          ? null
          : () {
              setState(() {
                _comparing = true;
                _openedId = null;
                _pickedDetour = null;
              });
              _rewind();
              _snapTo(_Snap.guide);
            },
      onDismissReorder: () =>
          setState(() => _session.dismissed.add(_orderKey(plan))),
    );
  }

  Widget _bodyOf(
    DayFlow flow,
    FlowSuggestion? suggestion,
    List<DayPlanItem>? compared,
    TripChoices choices,
    AppLanguage lang,
    EdgeInsets safe,
  ) {
    final plan = flow.plan;
    final bottom = _dockHeight(safe) + 14;
    if (plan.isEmpty) {
      return _EmptyDay(lang: lang, onAdd: _addPlace, bottomPadding: bottom);
    }
    if (compared != null) {
      return OrderCompare(
        suggestion: suggestion!,
        plan: compared,
        lang: lang,
        colorOf: _colorOf,
        nameOf: _nameOf,
        controller: _scroll,
        bottomPadding: bottom,
        onKeep: _closeInner,
        onApply: () => _applySuggestion(suggestion),
      );
    }
    if (_leg case final leg?) {
      final to = plan[leg + 1];
      // 위치를 모르는 장소는 건너뛰고 그 앞에서 떠난다
      final from = plan
          .take(leg + 1)
          .lastWhere((item) => item.point != null)
          .point!;
      final trips = findTrips(from, to.point!);
      return LegGuide(
        plan: plan,
        leg: leg,
        trips: trips,
        chosen: math.min(choices[(from, to.point!)] ?? 0, trips.length - 1),
        lang: lang,
        colorOf: _colorOf,
        nameOf: _nameOf,
        controller: _scroll,
        bottomPadding: bottom,
        onSelectLeg: _openLeg,
        onChoose: (index) => ref.read(tripChoicesProvider.notifier).state = {
          ...choices,
          (from, to.point!): index,
        },
        onShow: (path) => path.length == 1
            ? _view.show(path, closest: 150, smallestKm: 0.9)
            : _view.show(path, closest: 220, smallestKm: 0.3),
        onOpenKakao: () => _openKakao(to, from: from),
      );
    }
    if (_playing) {
      final item = plan[(_stop ?? 0).clamp(0, plan.length - 1)];
      return _NowAtCard(
        item: item,
        weather: weatherDuring(item, flow.forecasts)?.condition,
        name: _nameOf(item),
        color: _colorOf(item),
        lang: lang,
        bottomPadding: bottom,
      );
    }
    return PlanList(
      plan: plan,
      forecasts: flow.forecasts,
      lang: lang,
      colorOf: _colorOf,
      nameOf: _nameOf,
      openedId: _openedId,
      controller: _scroll,
      bottomPadding: bottom,
      onToggle: _toggle,
      onReorder: _reorder,
      onOpenLeg: _openLeg,
      onFillGap: (index) => _addPlace(only: index),
      actions: PlanActions(
        onChangeTime: _changeTime,
        onChangeStay: (item, minutes) =>
            _routes.setStay(item.route.id, minutes),
        onMoveDay: _moveDay,
        onInfo: (item) => _showInfo(item.route),
        onDirections: _openKakao,
        onRemove: (item) => _edit(removedLabel(lang, _nameOf(item)),
            () => _routes.remove(item.route.id)),
      ),
    );
  }
}

class _DayChips extends StatelessWidget {
  const _DayChips({
    required this.days,
    required this.selected,
    required this.lang,
    required this.onSelect,
    required this.onAdd,
  });

  /// 날짜와 그날 가는 곳의 수
  final Map<DateTime, int> days;
  final DateTime selected;
  final AppLanguage lang;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.15,
          child: Row(
            children: [
              for (final MapEntry(key: day, value: count) in days.entries) ...[
                _chip(day, count),
                const SizedBox(width: 6),
              ],
              IconButton.filled(
                onPressed: onAdd,
                tooltip: addDayLabel(lang),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.text1,
                  minimumSize: const Size(48, 48),
                ),
                icon: const Icon(Icons.add_rounded, size: 21),
              ),
            ],
          ),
        ),
      );

  Widget _chip(DateTime day, int count) {
    final isSelected = day == selected;
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? AppColors.text1 : Colors.white,
        elevation: 2,
        shadowColor: const Color(0x401C1C18),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: () => onSelect(day),
          borderRadius: BorderRadius.circular(17),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateLabel(lang, day),
                  style: GoogleFonts.inter(
                    fontSize: 14,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : AppColors.text1,
                  ),
                ),
                Text(
                  dayCountLabel(lang, day, count),
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    height: 1.3,
                    color: isSelected ? AppColors.surfaceDim : AppColors.text2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapControls extends StatelessWidget {
  const _MapControls({
    required this.lang,
    required this.onPlay,
    required this.onFit,
    required this.onZoom,
  });

  final AppLanguage lang;

  /// 이어 볼 하루가 없으면 null이고 단추를 숨긴다.
  final VoidCallback? onPlay;
  final VoidCallback onFit;
  final ValueChanged<double> onZoom;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: onPlay == null
                ? const SizedBox.shrink()
                : Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: onPlay,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.text1,
                        elevation: 3,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                        textStyle: GoogleFonts.inter(
                            fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded,
                          size: 22, color: Color(0xFFE4570C)),
                      label: Text(viewDayLabel(lang), maxLines: 1),
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          _button(Icons.fit_screen_rounded, fitMapLabel(lang), onFit),
          const SizedBox(width: 6),
          _button(Icons.remove_rounded, zoomOutLabel(lang),
              () => onZoom(1 / 1.7)),
          const SizedBox(width: 6),
          _button(Icons.add_rounded, zoomInLabel(lang), () => onZoom(1.7)),
        ],
      );

  static Widget _button(IconData icon, String label, VoidCallback onPressed) =>
      IconButton.filled(
        onPressed: onPressed,
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: AppColors.text1,
          elevation: 3,
          minimumSize: const Size(44, 44),
          padding: EdgeInsets.zero,
        ),
        icon: Icon(icon, size: 21),
      );
}

/// 지도에서 누른 들를 곳
class _DetourCard extends StatelessWidget {
  const _DetourCard({
    required this.detour,
    required this.lang,
    required this.onOpen,
    required this.onInsert,
  });

  final DetourSpot detour;
  final AppLanguage lang;
  final VoidCallback onOpen;
  final VoidCallback onInsert;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        elevation: 6,
        shadowColor: const Color(0x401C1C18),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
            child: Row(
              children: [
                SpotThumb(detour.ranked.spot, size: 52),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spotDisplayName(detour.ranked.spot, lang),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text1,
                        ),
                      ),
                      Text(
                        detourLabel(
                            lang, detour.afterIndex + 1, detour.extraMinutes),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 13, color: AppColors.text2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onInsert,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: Text(insertLabel(lang)),
                ),
              ],
            ),
          ),
        ),
      );
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({
    required this.title,
    required this.summary,
    required this.lang,
    required this.onAdd,
    required this.onReorder,
    required this.onDismissReorder,
  });

  final String title;
  final String? summary;
  final AppLanguage lang;
  final VoidCallback onAdd;

  /// 권할 순서가 없으면 null이다.
  final VoidCallback? onReorder;
  final VoidCallback onDismissReorder;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                // 시각은 줄여 적으면 읽을 수 없어 글씨를 줄인다
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: GoogleFonts.montserrat(
                      fontSize: 20,
                      letterSpacing: -0.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onAdd,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
                  textStyle: GoogleFonts.inter(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: Text(
                  addPlaceLabel(lang),
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.2),
                ),
              ),
            ],
          ),
          if (summary case final summary?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    summary,
                    style: GoogleFonts.inter(
                        fontSize: 13.5, color: AppColors.text2),
                  ),
                  if (onReorder != null) _reorderPill(),
                ],
              ),
            ),
        ],
      );

  Widget _reorderPill() => Material(
        color: AppColors.greenBg,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onReorder,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.swap_vert_rounded,
                        size: 17, color: AppColors.accent),
                    const SizedBox(width: 4),
                    Text(
                      reorderLabel(lang),
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Tooltip(
              message: dismissReorderLabel(lang),
              child: InkWell(
                onTap: onDismissReorder,
                child: const Padding(
                  padding: EdgeInsets.fromLTRB(8, 9, 12, 9),
                  child: Icon(Icons.close_rounded,
                      size: 16, color: AppColors.accent),
                ),
              ),
            ),
          ],
        ),
      );
}

/// 이동 안내나 순서 비교를 볼 때의 머리글
class _FocusHeader extends StatelessWidget {
  const _FocusHeader({
    required this.title,
    required this.lang,
    required this.onBack,
    this.note,
    this.trailing,
    this.color = AppColors.text1,
  });

  final String title;
  final String? note;
  final String? trailing;
  final Color color;
  final AppLanguage lang;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          IconButton(
            onPressed: onBack,
            tooltip: backLabel(lang),
            color: AppColors.text1,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.montserrat(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text1,
                  ),
                ),
                if (note case final note?)
                  Text(
                    note,
                    style:
                        GoogleFonts.inter(fontSize: 13, color: AppColors.text2),
                  ),
              ],
            ),
          ),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 10),
            Text(
              trailing,
              style: GoogleFonts.montserrat(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ],
        ],
      );
}

/// 하루를 이어 보는 동안 시간표 대신 지금 있는 곳만 보여 준다.
class _NowAtCard extends StatelessWidget {
  const _NowAtCard({
    required this.item,
    required this.weather,
    required this.name,
    required this.color,
    required this.lang,
    required this.bottomPadding,
  });

  final DayPlanItem item;
  final WeatherCondition? weather;
  final String name;
  final Color color;
  final AppLanguage lang;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final clock = DateFormat('HH:mm');
    final weather = this.weather;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPadding),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceLow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            PlaceThumb(
              url: item.route.photoUrl,
              emoji: item.route.spotEmoji,
              category: item.route.category,
              isMeal: item.route.isMeal,
              size: 58,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.order}. $name',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    [
                      '${clock.format(item.arrival)} – ${clock.format(item.departure)}',
                      if (weather != null) weatherLabelFor(lang, weather),
                    ].join(', '),
                    style:
                        GoogleFonts.inter(fontSize: 13.5, color: AppColors.text2),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({
    required this.lang,
    required this.onAdd,
    required this.bottomPadding,
  });

  final AppLanguage lang;
  final VoidCallback onAdd;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 24, 24, bottomPadding),
        child: Column(
          children: [
            Text(
              emptyDayHint(lang),
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                  fontSize: 15, height: 1.45, color: AppColors.text2),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.accent,
                minimumSize: const Size(0, 48),
                side: const BorderSide(color: AppColors.separator),
              ),
              icon: const Icon(Icons.search_rounded, size: 19),
              label: Text(searchPlaceLabel(lang)),
            ),
          ],
        ),
      );
}

/// 저장된 일정을 장소 화면에서 열 수 있는 장소로 되돌린다. 위치를 모르면 null이다.
Spot? _spotOf(SavedRoute route) {
  final local = kSpotById[route.spotId];
  if (local != null) return local;
  final (lat, lng) = (route.lat, route.lng);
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

String _routeName(SavedRoute route, AppLanguage lang) {
  final spot = kSpotById[route.spotId];
  if (spot != null) return spotDisplayName(spot, lang);
  final source =
      route.koreanName?.isNotEmpty == true ? route.koreanName! : route.spotName;
  return localizeKoreanTourText(source, lang, titleCase: true);
}
