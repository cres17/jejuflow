import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../app.dart';
import '../../core/constants/colors.dart';
import '../../core/constants/spot_data.dart';
import '../../core/models/forecast.dart';
import '../../core/models/spot.dart';
import '../../core/models/weather.dart' show WeatherCondition;
import '../../core/utils/daylight.dart';
import '../../core/utils/jeju_travel.dart';
import '../../core/utils/recommender.dart';
import '../../core/utils/route_utils.dart';
import '../../providers/app_providers.dart';
import '../../shared/flow_labels.dart';
import '../../shared/widgets/app_ui.dart';
import '../../shared/widgets/jejuflow_logo.dart';
import '../../shared/widgets/sun_arc.dart';
import '../routes/day_labels.dart' show dateLabel;
import 'swipe_cards.dart';

/// 지금 갈 만한 곳을 한 장씩 보여 준다. 화면은 위아래로 움직이지 않고, 높이에 맞춰 해와 카드의
/// 크기가 정해진다.
class NowScreen extends ConsumerStatefulWidget {
  const NowScreen({super.key});

  @override
  ConsumerState<NowScreen> createState() => _NowScreenState();
}

class _NowScreenState extends ConsumerState<NowScreen> {
  final _cards = GlobalKey<SwipeCardsState>();
  bool _loadLiveData = false;

  /// 해를 끄는 동안의 시각. 손을 떼면 그 시각에 맞춰 다시 추천한다.
  double? _draggedHour;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshAfterResume);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 1200), () {
        if (!mounted) return;
        setState(() => _loadLiveData = true);
      });
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  // 앱을 켜 둔 채 돌아오면 시각과 날씨가 처음 열었을 때 값에 머물러 있다.
  void _refreshAfterResume() {
    ref.read(previewTimeProvider.notifier).state = null;
    if (!_loadLiveData) return;
    final weather = ref.read(currentWeatherProvider).valueOrNull;
    if (weather != null &&
        (weather.isFallback ||
            DateTime.now().difference(weather.updatedAt) >
                const Duration(minutes: 10))) {
      ref.invalidate(zoneForecastProvider);
    }
    setState(() {});
  }

  /// 다른 곳을 추천받고 날씨를 새로 받는다.
  void _refresh() {
    ref.read(appOpenSeedProvider.notifier).state =
        DateTime.now().microsecondsSinceEpoch;
    ref.read(skippedSpotIdsProvider.notifier).state = {};
    ref.invalidate(zoneForecastProvider);
  }

  void _chooseHour() {
    final hour = _draggedHour;
    if (hour == null) return;
    final now = DateTime.now();
    final minutes = (hour * 60).round();
    // 지금과 거의 같은 시각에 놓으면 다시 지금을 따라간다
    final isNow = (minutes - now.hour * 60 - now.minute).abs() < 20;
    ref.read(previewTimeProvider.notifier).state = isNow
        ? null
        : DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
    setState(() => _draggedHour = null);
  }

  @override
  Widget build(BuildContext context) {
    final lang = ref.watch(appLanguageProvider);
    final region = ref.watch(regionProvider);
    final origin = ref.watch(travelOriginProvider);
    final skippedIds = ref.watch(skippedSpotIdsProvider);
    final hidden = {
      ...skippedIds,
      for (final spot in ref.watch(routeDraftProvider)) spot.id,
      for (final route
          in ref.watch(savedRoutesProvider).valueOrNull ?? const [])
        route.spotId,
    };
    final now = DateTime.now();
    final preview = ref.watch(previewTimeProvider);
    final time = preview ?? now;
    final hour = _draggedHour ?? time.hour + time.minute / 60;
    final sky = _skyOf(now, hour);

    // 전체 장소를 받는 동안에는 내장 장소를 같은 기준으로 보여 준다
    final recommended =
        (_loadLiveData ? ref.watch(recommendedSpotsProvider) : null)
                ?.valueOrNull ??
            rankSpots(
              kSpots,
              origin: origin.point,
              now: time,
              seed: ref.watch(appOpenSeedProvider),
            );
    final cards = recommended
        .where((ranked) => !hidden.contains(ranked.spot.id))
        .take(20)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: MediaQuery.withClampedTextScaling(
        // 한 화면에 고정하려면 글씨가 커지는 데 한계가 있다
        maxScaleFactor: 1.3,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _SkyPainter(hour: hour, weather: sky.weather),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 90),
                child: LayoutBuilder(
                  // 낮은 화면에서는 해를 줄여 카드의 자리를 남긴다
                  builder: (context, box) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        flowIndoor: sky.isBad || sky.isDark,
                        lang: lang,
                        region: region,
                        onRefresh: _refresh,
                      ),
                      SizedBox(
                        height:
                            (box.maxHeight * (box.maxHeight < 540 ? 0.2 : 0.26))
                                .clamp(88.0, 204.0),
                        child: SunArc(
                          hour: hour,
                          temperature: sky.temperature,
                          weatherLabel: sky.label,
                          weather: sky.weather,
                          outlook: sky.outlook,
                          hint: _dragSunHint(lang),
                          semanticLabel: _timeLabel(lang),
                          onHourChanged: (hour) =>
                              setState(() => _draggedHour = hour),
                          onHourChosen: _chooseHour,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sky.copy,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                            fontSize: 14, color: AppColors.text2, height: 1.35),
                      ),
                      const SizedBox(height: 8),
                      _TitleRow(
                        lang: lang,
                        count: cards.length,
                        onBackToNow: preview == null
                            ? null
                            : () => ref
                                .read(previewTimeProvider.notifier)
                                .state = null,
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: cards.isEmpty
                            ? _NoRecommendations(
                                lang: lang,
                                onAgain: skippedIds.isEmpty ? null : _refresh,
                              )
                            : SwipeCards(
                                key: _cards,
                                cards: cards.take(3).toList(),
                                addLabel: tr(lang, 'add'),
                                skipLabel: tr(lang, 'skip'),
                                onOpen: _open,
                                onAdd: _askToAdd,
                                onSkip: _skip,
                                builder: (ranked) => _SpotCard(
                                  ranked: ranked,
                                  fromHere: origin.isHere,
                                  lang: lang,
                                ),
                              ),
                      ),
                      const SizedBox(height: 8),
                      _Buttons(
                        lang: lang,
                        onSkip: cards.isEmpty
                            ? null
                            : () => _cards.currentState?.skip(),
                        onAdd: cards.isEmpty
                            ? null
                            : () => _cards.currentState?.add(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// [hour]의 하늘과 그에 맞는 안내.
  _Sky _skyOf(DateTime now, double hour) {
    final lang = ref.read(appLanguageProvider);
    final loaded =
        _loadLiveData ? ref.watch(currentWeatherProvider).valueOrNull : null;
    final failed = loaded?.isFallback ?? false;
    final forecast = _loadLiveData
        ? ref
            .watch(zoneForecastProvider(ref.watch(currentZoneProvider)))
            .valueOrNull
        : null;
    DateTime at(double hour) => DateTime(
        now.year, now.month, now.day, hour.floor(), ((hour % 1) * 60).round());
    final time = at(hour);
    // 지금은 관측에 가까운 현재 날씨를, 다른 시각은 예보를 쓴다
    final isNow = _draggedHour == null && ref.read(previewTimeProvider) == null;
    final previewed = isNow ? null : forecast?.at(time);
    final weather = failed
        ? null
        : isNow
            ? loaded?.condition
            : previewed?.condition;
    final temperature = failed
        ? null
        : isNow
            ? loaded?.temperature
            : previewed?.temperature;
    final isBad = weather?.isBad ?? false;
    final isDark = Daylight.on(time).isDark(time);
    final clearZone = isBad
        ? _clearZone(ref.watch(islandForecastProvider).valueOrNull, time)
        : null;
    return _Sky(
      weather: weather,
      temperature: temperature ?? '--',
      label: weather == null
          ? _weatherPendingLabel(lang, failed: failed || !isNow)
          : weatherLabelFor(lang, weather),
      copy: weather == null
          ? _weatherPendingCopy(lang, failed: failed || !isNow)
          : clearZone != null
              ? clearElsewhereLabel(lang, clearZone)
              : isBad
                  ? _weatherIndoorCopy(lang)
                  : isDark
                      ? _darkCopy(lang)
                      : _weatherOutdoorCopy(lang),
      isDark: isDark,
      outlook: [
        for (var h = 6; h <= 20; h++)
          forecast?.at(at(h.toDouble()))?.condition,
      ],
    );
  }

  /// 지금 있는 곳 말고, 한 시간쯤 뒤에 날씨가 괜찮은 지역 중 가장 가까운 곳.
  WeatherZone? _clearZone(
      Map<WeatherZone, ZoneForecast>? forecasts, DateTime time) {
    final here = ref.read(currentZoneProvider);
    final arrival = time.add(const Duration(hours: 1));
    final clear = [
      for (final zone in WeatherZone.values)
        if (zone != here &&
            forecasts?[zone]?.at(arrival)?.condition.isBad == false)
          zone,
    ]..sort((a, b) => roadKm(here.point, a.point)
        .compareTo(roadKm(here.point, b.point)));
    return clear.firstOrNull;
  }

  void _open(RankedSpot ranked) {
    ref.read(selectedSpotProvider.notifier).state = ranked.spot;
    ref.read(tabIndexProvider.notifier).state = 1;
  }

  void _skip(RankedSpot ranked) {
    ref.read(tasteProvider.notifier).skipped(ranked.spot);
    ref.read(skippedSpotIdsProvider.notifier).state = {
      ...ref.read(skippedSpotIdsProvider),
      ranked.spot.id,
    };
  }

  /// 언제 갈지 묻는다. 넣기로 하면 저장하는 일을 돌려주고, 카드가 넘어간 뒤에 저장한다.
  Future<Future<void> Function()?> _askToAdd(RankedSpot ranked) async {
    final spot = ranked.spot;
    final lang = ref.read(appLanguageProvider);
    // 카드가 넘어가는 사이에 탭을 옮기면 이 화면이 없어진다
    final routes = ref.read(savedRoutesProvider.notifier);
    final draft = ref.read(routeDraftProvider.notifier);
    final schedule = ref.read(routeDraftScheduleProvider.notifier);
    final taste = ref.read(tasteProvider.notifier);
    final result = await showDialog<({bool added, DateTime? scheduledAt})>(
      context: context,
      builder: (context) => _AddSpotDialog(spot: spot, lang: lang),
    );
    if (result == null || !result.added) return null;
    return () async {
      taste.added(spot);
      final visitAt = result.scheduledAt;
      draft.update((spots) => [
            ...spots,
            if (!spots.any((other) => other.id == spot.id)) spot,
          ]);
      if (visitAt != null) {
        schedule.update((times) => {...times, spot.id: visitAt});
      }
      final savedAt = visitAt ?? DateTime.now();
      await routes.add(buildSavedRoute(spot, null, scheduledAt: savedAt));
      if (mounted) _tellSaved(savedToTripsLabel(lang, savedAt));
    };
  }

  void _tellSaved(String message) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.paddingOf(context).bottom + 90),
        content: Text(message),
      ));
}

/// 한 시각의 하늘과 안내
class _Sky {
  const _Sky({
    required this.weather,
    required this.temperature,
    required this.label,
    required this.copy,
    required this.isDark,
    required this.outlook,
  });

  /// 아직 모르거나 받지 못했으면 null이다.
  final WeatherCondition? weather;
  final String temperature;
  final String label;
  final String copy;

  /// 야외를 둘러보기에 어두운지
  final bool isDark;

  /// 6시부터 20시까지의 날씨
  final List<WeatherCondition?> outlook;

  bool get isBad => weather?.isBad ?? false;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.flowIndoor,
    required this.lang,
    required this.region,
    required this.onRefresh,
  });

  final bool flowIndoor;
  final AppLanguage lang;
  final SpotRegion region;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const JejuFlowLogo(size: 42, decorative: true),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'JEJUFLOW',
                maxLines: 1,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1,
                  color: AppColors.text2,
                ),
              ),
              Text(
                regionLabelFor(lang, region),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(fontSize: 13, color: AppColors.text2),
              ),
            ],
          ),
        ),
        AppChip(
          label: flowIndoor ? _indoorLabel(lang) : _outdoorLabel(lang),
          active: true,
          tone: flowIndoor ? AppChipTone.secondary : AppChipTone.primary,
        ),
        IconButton(
          onPressed: onRefresh,
          tooltip: _refreshLabel(lang),
          color: AppColors.text2,
          icon: const Icon(Icons.refresh_rounded, size: 22),
        ),
      ],
    );
  }
}

class _TitleRow extends StatelessWidget {
  const _TitleRow({
    required this.lang,
    required this.count,
    required this.onBackToNow,
  });

  final AppLanguage lang;
  final int count;

  /// 다른 시각을 미리 보는 중이 아니면 null이다.
  final VoidCallback? onBackToNow;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
              tr(lang, 'todayFlow'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appHeadingStyle(lang,
                  fontSize: 23, height: 1.2, fontWeight: FontWeight.w800),
            ),
          ),
          if (onBackToNow != null)
            TextButton(
              onPressed: onBackToNow,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                minimumSize: const Size(44, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(_backToNowLabel(lang)),
            )
          else
            Text(
              _countLabel(lang, count),
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.text2,
              ),
            ),
        ],
      );
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.lang,
    required this.onSkip,
    required this.onAdd,
  });

  final AppLanguage lang;
  final VoidCallback? onSkip;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final text = GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800);
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: onSkip,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.text1,
              backgroundColor: Colors.white,
              side: BorderSide.none,
              fixedSize: const Size.fromHeight(48),
              textStyle: text,
            ),
            child: Text(tr(lang, 'skip'), maxLines: 1),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: onAdd,
            style: FilledButton.styleFrom(
              fixedSize: const Size.fromHeight(48),
              textStyle: text,
            ),
            child: Text(tr(lang, 'add'), maxLines: 1),
          ),
        ),
      ],
    );
  }
}

String _weatherPendingLabel(AppLanguage lang, {required bool failed}) =>
    switch (lang) {
      AppLanguage.ko => failed ? '날씨 정보 없음' : '날씨 확인 중',
      AppLanguage.en => failed ? 'Weather unavailable' : 'Checking weather',
      AppLanguage.ja => failed ? '天気情報なし' : '天気を確認中',
      AppLanguage.zh => failed ? '暂无天气信息' : '正在获取天气',
    };

String _weatherPendingCopy(AppLanguage lang, {required bool failed}) =>
    switch (lang) {
      AppLanguage.ko => failed
          ? '날씨를 불러오지 못했어요. 출발 전에 예보를 확인해주세요.'
          : '지금 날씨에 맞는 곳을 찾고 있어요.',
      AppLanguage.en => failed
          ? "Couldn't load the weather. Check the forecast before you go."
          : 'Finding places that suit the weather right now.',
      AppLanguage.ja => failed
          ? '天気を読み込めませんでした。出発前に予報をご確認ください。'
          : '今の天気に合う場所を探しています。',
      AppLanguage.zh => failed
          ? '无法获取天气。出发前请先查看天气预报。'
          : '正在寻找适合当前天气的地点。',
    };

String _weatherIndoorCopy(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '날씨가 거칠어요. 실내에서 천천히 둘러보세요.',
      AppLanguage.en => 'Weather is rough. Stay slow, stay in.',
      AppLanguage.ja => '天気が荒れています。屋内でゆっくり過ごしましょう。',
      AppLanguage.zh => '天气不太好。建议慢慢逛室内景点。',
    };

String _weatherOutdoorCopy(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '야외 활동하기 좋아요. 버스로 편하게 이동해보세요.',
      AppLanguage.en => 'Clear enough outside. Follow the easy bus flow.',
      AppLanguage.ja => '屋外でも過ごしやすいです。バスで気軽に移動しましょう。',
      AppLanguage.zh => '适合户外活动。可以轻松搭乘巴士移动。',
    };

String _darkCopy(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '어두운 시간이에요. 불이 켜진 곳부터 보여 드려요.',
      AppLanguage.en => "It's dark out. Starting with places still lit up.",
      AppLanguage.ja => '暗い時間です。明かりのある場所からご案内します。',
      AppLanguage.zh => '天色已暗。先为您推荐亮着灯的地方。',
    };

String _indoorLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '실내',
      AppLanguage.en => 'Indoor',
      AppLanguage.ja => '屋内',
      AppLanguage.zh => '室内',
    };

String _outdoorLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '야외',
      AppLanguage.en => 'Outdoor',
      AppLanguage.ja => '屋外',
      AppLanguage.zh => '户外',
    };

String _dragSunHint(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '해를 끌어 보세요',
      AppLanguage.en => 'Drag the sun',
      AppLanguage.ja => '太陽を動かしてみて',
      AppLanguage.zh => '拖动太阳试试',
    };

String _timeLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '추천받을 시각',
      AppLanguage.en => 'Time to recommend for',
      AppLanguage.ja => 'おすすめを見る時刻',
      AppLanguage.zh => '推荐的时间',
    };

String _refreshLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '새로 추천받기',
      AppLanguage.en => 'Refresh',
      AppLanguage.ja => 'おすすめを更新',
      AppLanguage.zh => '换一批推荐',
    };

String _backToNowLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '지금으로',
      AppLanguage.en => 'Back to now',
      AppLanguage.ja => '今に戻る',
      AppLanguage.zh => '回到现在',
    };

String _countLabel(AppLanguage lang, int count) => switch (lang) {
      AppLanguage.ko => '$count곳',
      AppLanguage.en => '$count place${count == 1 ? '' : 's'}',
      AppLanguage.ja => '$countか所',
      AppLanguage.zh => '$count处',
    };

class _SpotCard extends StatelessWidget {
  const _SpotCard({
    required this.ranked,
    required this.fromHere,
    required this.lang,
  });

  final RankedSpot ranked;

  /// 이동 시간을 지금 있는 곳에서 쟀는지. 아니면 버스터미널에서 잰 것이다.
  final bool fromHere;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) {
    final spot = ranked.spot;
    final weather = ranked.weather;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppColors.separator.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: AppColors.text1.withValues(alpha: 0.08),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      // 낮은 화면에서는 설명부터 빼고 사진을 줄인다
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AppSpotImage(spot: spot, height: double.infinity),
                  ),
                  if (ranked.reason case final reason?)
                    Positioned(
                      left: 10,
                      right: 10,
                      top: 10,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: _Reason(reason, lang: lang),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              spotDisplayName(spot, lang),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appHeadingStyle(lang,
                  fontSize: 20, height: 1.2, fontWeight: FontWeight.w800),
            ),
            if (box.maxHeight > 210)
              Text(
                spotDisplayDescription(spot, lang),
                maxLines: box.maxHeight > 270 ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                    fontSize: 13, height: 1.4, color: AppColors.text2),
              ),
            const SizedBox(height: 6),
            // 한 줄에 들어가지 않는 표시는 보이지 않는다
            SizedBox(
              height: 31,
              child: Wrap(
                spacing: 6,
                clipBehavior: Clip.hardEdge,
                children: [
                  AppChip(
                      label: travelFromLabel(lang, ranked.travel,
                          isHere: fromHere),
                      tone: AppChipTone.outline,
                      icon: travelIcon(ranked.travel)),
                  weather == null
                      ? AppChip(
                          label: _spotCategoryLabel(lang, spot.category),
                          tone: AppChipTone.primary)
                      : AppChip(
                          label: arrivalWeatherLabel(lang, weather.condition),
                          tone: weather.condition.isBad
                              ? AppChipTone.secondary
                              : AppChipTone.primary,
                          icon: weatherIcon(weather.condition)),
                  AppChip(
                      label: _spotTypeLabel(lang, spot),
                      tone: AppChipTone.tertiary),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 이 장소를 권하는 까닭. 사진 위에 얹어 카드의 높이를 늘리지 않는다.
class _Reason extends StatelessWidget {
  const _Reason(this.reason, {required this.lang});

  final SpotReason reason;
  final AppLanguage lang;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(9, 5, 11, 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(reasonIcon(reason), size: 15, color: AppColors.accent),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                reasonLabel(lang, reason),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text1,
                ),
              ),
            ),
          ],
        ),
      );
}

String _spotCategoryLabel(AppLanguage lang, SpotCategory category) {
  return switch ((lang, category)) {
    (AppLanguage.ko, SpotCategory.outdoor) => '야외',
    (AppLanguage.ko, SpotCategory.indoor) => '실내',
    (AppLanguage.ko, SpotCategory.both) => '실내/야외',
    (AppLanguage.ja, SpotCategory.outdoor) => '屋外',
    (AppLanguage.ja, SpotCategory.indoor) => '屋内',
    (AppLanguage.ja, SpotCategory.both) => '屋内/屋外',
    (AppLanguage.zh, SpotCategory.outdoor) => '户外',
    (AppLanguage.zh, SpotCategory.indoor) => '室内',
    (AppLanguage.zh, SpotCategory.both) => '室内/户外',
    (AppLanguage.en, SpotCategory.outdoor) => 'Outdoor',
    (AppLanguage.en, SpotCategory.indoor) => 'Indoor',
    (AppLanguage.en, SpotCategory.both) => 'Indoor/Outdoor',
  };
}

String _spotTypeLabel(AppLanguage lang, Spot spot) {
  final tags = spot.tags.map((tag) => tag.toLowerCase()).toSet();
  final type = tags.contains('restaurant')
      ? 'restaurant'
      : tags.contains('cafe')
          ? 'cafe'
          : 'tourism';

  return switch ((lang, type)) {
    (AppLanguage.ko, 'restaurant') => '음식점',
    (AppLanguage.ko, 'cafe') => '카페',
    (AppLanguage.ko, _) => '관광지',
    (AppLanguage.ja, 'restaurant') => 'レストラン',
    (AppLanguage.ja, 'cafe') => 'カフェ',
    (AppLanguage.ja, _) => '観光地',
    (AppLanguage.zh, 'restaurant') => '餐厅',
    (AppLanguage.zh, 'cafe') => '咖啡馆',
    (AppLanguage.zh, _) => '景点',
    (AppLanguage.en, 'restaurant') => 'Restaurant',
    (AppLanguage.en, 'cafe') => 'Cafe',
    (AppLanguage.en, _) => 'Attraction',
  };
}

class _NoRecommendations extends StatelessWidget {
  const _NoRecommendations({required this.lang, required this.onAgain});

  final AppLanguage lang;

  /// 넘긴 곳이 없으면 null이다.
  final VoidCallback? onAgain;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                switch (lang) {
                  AppLanguage.ko => '추천을 모두 봤어요',
                  AppLanguage.en => "That's everything for now",
                  AppLanguage.ja => 'おすすめをすべて見ました',
                  AppLanguage.zh => '推荐已全部看完',
                },
                textAlign: TextAlign.center,
                style: appHeadingStyle(lang,
                    fontSize: 20, fontWeight: FontWeight.w800),
              ),
              if (onAgain != null) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: onAgain,
                  child: Text(switch (lang) {
                    AppLanguage.ko => '다시 보기',
                    AppLanguage.en => 'Start over',
                    AppLanguage.ja => 'もう一度見る',
                    AppLanguage.zh => '再看一遍',
                  }),
                ),
              ],
            ],
          ),
        ),
      );
}

/// 시각과 날씨에 따라 바뀌는 하늘
class _SkyPainter extends CustomPainter {
  const _SkyPainter({required this.hour, required this.weather});

  final double hour;
  final WeatherCondition? weather;

  static const _colors = [
    (6.0, Color(0xFFF9C9B4)),
    (8.0, Color(0xFFFDE3BE)),
    (11.0, Color(0xFFCBE8F6)),
    (14.0, Color(0xFFD6EDF5)),
    (16.0, Color(0xFFFBE2AE)),
    (17.5, Color(0xFFFFBE98)),
    (18.5, Color(0xFFD5C3E0)),
    (20.0, Color(0xFFB9B8DE)),
  ];

  Color get _color {
    // 해가 뜨기 전은 밤하늘과 같다
    if (hour < _colors.first.$1) return _colors.last.$2;
    for (var i = 0; i + 1 < _colors.length; i++) {
      final ((from, a), (to, b)) = (_colors[i], _colors[i + 1]);
      if (hour <= to) return Color.lerp(a, b, (hour - from) / (to - from))!;
    }
    return _colors.last.$2;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final isBad = weather?.isBad ?? false;
    final top = isBad
        ? Color.lerp(_color, const Color(0xFFC6D0D6), 0.75)!
        : weather == WeatherCondition.cloudy
            ? Color.lerp(_color, const Color(0xFFDDE3E4), 0.35)!
            : _color;
    final height = math.min(size.height, 380.0);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, height),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, AppColors.bg],
        ).createShader(Rect.fromLTWH(0, 0, size.width, height)),
    );
    if (!isBad) return;
    final rain = Paint()
      ..color = const Color(0x525A7E96)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 30; i++) {
      final x = (i * 53 + 11) % size.width;
      final y = (i * 89 + 17) % 310.0;
      canvas.drawLine(Offset(x, y), Offset(x - 4, y + 14), rain);
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.hour != hour || old.weather != weather;
}

class _AddSpotDialog extends StatefulWidget {
  const _AddSpotDialog({required this.spot, required this.lang});

  final Spot spot;
  final AppLanguage lang;

  @override
  State<_AddSpotDialog> createState() => _AddSpotDialogState();
}

class _AddSpotDialogState extends State<_AddSpotDialog> {
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  String get _scheduleLabel {
    if (_selectedDate == null) return '';
    final dateFmt = dateLabel(widget.lang, _selectedDate!);
    if (_selectedTime == null) return dateFmt;
    final h = _selectedTime!.hour.toString().padLeft(2, '0');
    final m = _selectedTime!.minute.toString().padLeft(2, '0');
    return '$dateFmt  $h:$m';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? TimeOfDay.now(),
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  DateTime? get _scheduledAt {
    final t = _selectedTime;
    // 시각만 골랐으면 오늘로 본다
    final date = _selectedDate ?? (t == null ? null : DateTime.now());
    if (date == null) return null;
    return DateTime(
      date.year,
      date.month,
      date.day,
      t?.hour ?? 0,
      t?.minute ?? 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    return Dialog(
      backgroundColor: AppColors.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(lang, 'addQuestion'),
              style: appHeadingStyle(lang,
                  fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              spotDisplayName(widget.spot, lang),
              style: appBodyStyle(lang, fontSize: 14, color: AppColors.text2),
            ),
            const SizedBox(height: 20),
            Text(
              tr(lang, 'scheduleFor'),
              style: appBodyStyle(lang,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.text3),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: _pickDate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceLow,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: _selectedDate != null
                                ? AppColors.accent
                                : AppColors.separator),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_today_rounded,
                              size: 16,
                              color: _selectedDate != null
                                  ? AppColors.accent
                                  : AppColors.text3),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedDate == null
                                  ? tr(lang, 'selectDate')
                                  : dateLabel(lang, _selectedDate!),
                              style: appBodyStyle(lang,
                                  fontSize: 13,
                                  color: _selectedDate != null
                                      ? AppColors.text1
                                      : AppColors.text3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _pickTime,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: _selectedTime != null
                              ? AppColors.accent
                              : AppColors.separator),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.access_time_rounded,
                            size: 16,
                            color: _selectedTime != null
                                ? AppColors.accent
                                : AppColors.text3),
                        const SizedBox(width: 6),
                        Text(
                          _selectedTime == null
                              ? tr(lang, 'selectTime')
                              : '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}',
                          style: appBodyStyle(lang,
                              fontSize: 13,
                              color: _selectedTime != null
                                  ? AppColors.text1
                                  : AppColors.text3),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_scheduleLabel.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.greenBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 14, color: AppColors.accent),
                    const SizedBox(width: 6),
                    Text(_scheduleLabel,
                        style: appBodyStyle(lang,
                            fontSize: 12,
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      Navigator.pop(context, (added: false, scheduledAt: null)),
                  child: Text(tr(lang, 'cancel'),
                      style: appBodyStyle(lang,
                          fontSize: 14, color: AppColors.text2)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () => Navigator.pop(
                      context, (added: true, scheduledAt: _scheduledAt)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999)),
                  ),
                  child: Text(tr(lang, 'add'),
                      style: appHeadingStyle(lang,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
