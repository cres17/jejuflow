import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/features/routes/routes_screen.dart';
import 'package:jejuflow/providers/app_providers.dart';

import '../support/forecast_fixture.dart';
import '../support/google_fonts_stub.dart';
import '../support/saved_route_fixture.dart';

/// 저장소 없이 일정만 들고 있는다.
class _Routes extends SavedRoutesNotifier {
  _Routes(this.routes);

  final List<SavedRoute> routes;

  @override
  Future<List<SavedRoute>> build() async => routes;

  @override
  Future<void> add(SavedRoute route) async =>
      state = AsyncData([route, ...state.requireValue]);

  @override
  Future<void> reorderVisitsOfDay(List<String> orderedIds) async =>
      state = AsyncData(reorderVisits(state.requireValue, orderedIds));
}

void main() {
  setUp(stubGoogleFonts);

  final tomorrow = DateTime.now().add(const Duration(days: 1));
  final day = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);

  SavedRoute visit(String id, int hour, double lat, double lng) =>
      savedRoute(id, day.add(Duration(hours: hour)),
          lat: lat, lng: lng, category: SpotCategory.outdoor);

  // 서쪽과 동쪽을 번갈아 가는 하루
  final routes = [
    visit('한림공원', 9, 33.3977, 126.2497),
    visit('성산일출봉', 11, 33.4580, 126.9425),
    visit('애월해안', 13, 33.4622, 126.3095),
    visit('섭지코지', 15, 33.4242, 126.9310),
  ];

  final cafe = Spot(
    id: 'api-cafe',
    nameEn: '한담 카페',
    emoji: '',
    sub: '',
    category: SpotCategory.indoor,
    region: SpotRegion.jejuCity,
    nearestStop: '',
    stopId: '',
    busRoutes: const ['KakaoMap'],
    bgColor: Colors.white,
    accentColor: Colors.black,
    fee: 0,
    hours: '',
    tags: const ['api', 'cafe'],
    altSpotId: null,
    contentId: '',
    lat: 33.4600,
    lng: 126.3120,
  );

  Future<ProviderContainer> open(
    WidgetTester tester, {
    AppLanguage language = AppLanguage.ko,
    Size size = const Size(390, 2200),
    double textScale = 1,
    Map<WeatherZone, ZoneForecast> forecasts = const {},
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      appLanguageProvider.overrideWith((ref) => language),
      savedRoutesProvider.overrideWith(() => _Routes(routes)),
      islandForecastProvider.overrideWith((ref) async => forecasts),
      allPlaceSpotsProvider.overrideWith((ref, type) async =>
          type == PlaceType.cafe ? [cafe] : const <Spot>[]),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          // 지도의 구름과 귤이 계속 움직여 화면이 멈추지 않는다
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const RoutesScreen(),
      ),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  List<String> order(ProviderContainer container) => [
        for (final item
            in container.read(dayFlowProvider(dayKeyOf(day))).plan)
          item.route.id,
      ];

  testWidgets('더 나은 순서로 바꾸고 되돌릴 수 있다', (tester) async {
    final container = await open(tester);
    final before = order(container);
    expect(find.text('순서를 바꾸면 더 좋아요'), findsOneWidget);
    expect(find.textContaining('버스로 약'), findsWidgets);

    await tester.tap(find.text('이 순서로 바꾸기'));
    await tester.pumpAndSettle();
    expect(order(container), isNot(before));
    expect(find.text('순서를 바꾸면 더 좋아요'), findsNothing);
    // 방문 시각은 그대로다
    expect(
      container
          .read(savedRoutesProvider)
          .requireValue
          .map((route) => route.savedAt.hour)
          .toSet(),
      {9, 11, 13, 15},
    );

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(order(container), before);
  });

  testWidgets('가는 길에 들를 곳을 그 자리에 끼워 넣는다', (tester) async {
    final container = await open(tester);
    expect(find.text('가는 길에 들를 만한 곳'), findsOneWidget);
    await tester.tap(find.byTooltip('추가'));
    await tester.pumpAndSettle();
    final ids = order(container);
    final added = ids.indexWhere((id) => id.startsWith('api-cafe'));
    expect(ids, hasLength(5));
    // 250m 떨어진 애월해안의 바로 앞이나 뒤에 들어간다
    expect([ids[added - 1], ids[added + 1]], contains('애월해안'));
    expect(find.text('가는 길에 들를 만한 곳'), findsNothing);
  });

  testWidgets('비를 맞는 야외 일정을 눈에 띄게 알린다', (tester) async {
    await open(tester, forecasts: {
      WeatherZone.east: rainyHours(day, from: 0, until: 24),
    });
    expect(find.text('도착 때 비'), findsNWidgets(2));
  });

  for (final language in AppLanguage.values) {
    testWidgets('작은 화면과 큰 글씨에서 넘치지 않는다 (${language.name})',
        (tester) async {
      await open(
        tester,
        language: language,
        size: const Size(320, 640),
        textScale: 1.3,
        forecasts: {
          WeatherZone.east: rainyHours(day, from: 0, until: 24),
        },
      );
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).last, const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
