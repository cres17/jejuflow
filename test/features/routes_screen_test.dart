import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/features/routes/day_labels.dart';
import 'package:jejuflow/features/routes/day_map.dart';
import 'package:jejuflow/features/routes/day_player.dart';
import 'package:jejuflow/features/routes/leg_guide.dart';
import 'package:jejuflow/features/routes/order_compare.dart';
import 'package:jejuflow/features/routes/plan_list.dart';
import 'package:jejuflow/features/routes/routes_screen.dart';
import 'package:jejuflow/providers/app_providers.dart';
import 'package:jejuflow/shared/widgets/trip_steps.dart';

import '../support/forecast_fixture.dart';
import '../support/google_fonts_stub.dart';
import '../support/memory_routes.dart';
import '../support/saved_route_fixture.dart';
import '../support/spot_fixture.dart';

void main() {
  setUp(stubGoogleFonts);

  final tomorrow = DateTime.now().add(const Duration(days: 1));
  final day = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);

  SavedRoute visit(String id, int hour, double lat, double lng) =>
      savedRoute(id, day.add(Duration(hours: hour)),
          lat: lat, lng: lng, category: SpotCategory.outdoor);

  // 서쪽과 동쪽을 번갈아 가는 하루
  final zigzag = [
    visit('한림공원', 9, 33.3977, 126.2497),
    visit('성산일출봉', 11, 33.4580, 126.9425),
    visit('애월해안', 13, 33.4622, 126.3095),
    visit('섭지코지', 15, 33.4242, 126.9310),
  ];

  final cafe = testSpot('한담 카페', (lat: 33.4600, lng: 126.3120),
      category: SpotCategory.indoor, tags: const ['api', 'cafe']);

  final rainyEast = {
    WeatherZone.east: rainyHours(day, from: 0, until: 24),
  };

  Future<ProviderContainer> open(
    WidgetTester tester, {
    List<SavedRoute>? routes,
    AppLanguage language = AppLanguage.ko,
    Size size = const Size(390, 844),
    double textScale = 1,
    bool still = true,
    Map<WeatherZone, ZoneForecast> forecasts = const {},
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      appLanguageProvider.overrideWith((ref) => language),
      savedRoutesProvider.overrideWith(() => MemoryRoutes(routes ?? zigzag)),
      islandForecastProvider.overrideWith((ref) async => forecasts),
      allPlaceSpotsProvider.overrideWith((ref, type) async =>
          type == PlaceType.cafe ? [cafe] : const <Spot>[]),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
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

  /// 목록을 내려 [finder]가 보이게 한다.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 120,
        scrollable: find
            .descendant(
              of: find.byWidgetPredicate((widget) =>
                  widget is PlanList ||
                  widget is LegGuide ||
                  widget is OrderCompare),
              matching: find.byType(Scrollable),
            )
            .first);
    await tester.pumpAndSettle();
  }

  group('순서 변경', () {
    testWidgets('견주어 보고 바꾼 다음 되돌릴 수 있다', (tester) async {
      final container = await open(tester);
      final before = order(container);
      await tester.tap(find.text('순서 변경'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderCompare), findsOneWidget);
      expect(find.text('이동 시간'), findsOneWidget);

      await reveal(tester, find.text('이 순서로 바꾸기'));
      await tester.tap(find.text('이 순서로 바꾸기'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanList), findsOneWidget);
      expect(order(container), isNot(before));
      expect(find.text('순서 변경'), findsNothing);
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

    testWidgets('그대로 두거나 제안을 닫을 수 있다', (tester) async {
      final container = await open(tester);
      final before = order(container);
      await tester.tap(find.text('순서 변경'));
      await tester.pumpAndSettle();
      await reveal(tester, find.text('그대로 두기'));
      await tester.tap(find.text('그대로 두기'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanList), findsOneWidget);

      await tester.tap(find.byTooltip('순서 변경 제안 닫기'));
      await tester.pumpAndSettle();
      expect(find.text('순서 변경'), findsNothing);
      expect(order(container), before);
    });
  });

  group('이동 안내', () {
    testWidgets('무엇을 어디서 타고 내리는지 보여 준다', (tester) async {
      await open(tester);
      await tester.tap(find.text('한림고등학교 정류장에서 타기').first);
      await tester.pumpAndSettle();
      expect(find.byType(LegGuide), findsOneWidget);
      expect(find.byType(TripSteps), findsOneWidget);
      expect(find.text('102'), findsWidgets);
      expect(find.text('제주버스터미널 방면'), findsOneWidget);
      expect(find.text('갈아타기'), findsOneWidget);
      expect(find.text('성산일출봉입구'), findsOneWidget);

      await tester.tap(find.byTooltip('뒤로'));
      await tester.pumpAndSettle();
      expect(find.byType(PlanList), findsOneWidget);
    });

    testWidgets('다른 방법을 고르면 도착 시각도 함께 바뀐다', (tester) async {
      final container = await open(tester, routes: [
        visit('성산일출봉', 9, 33.4580, 126.9425),
        visit('올레시장', 10, 33.2530, 126.5600),
      ]);
      DateTime arrival() =>
          container.read(dayFlowProvider(dayKeyOf(day))).plan.last.arrival;
      final before = arrival();
      await tester.tap(find.textContaining('정류장에서 타기'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('환승 없음'));
      await tester.pumpAndSettle();
      expect(arrival().isAfter(before), isTrue);
      expect(find.text('201'), findsWidgets);
    });

    testWidgets('뒤로 가기는 안쪽부터 닫는다', (tester) async {
      final container = await open(tester);
      final back = container.read(innerBackProvider);
      expect(back.close!(), isFalse);
      await tester.tap(find.textContaining('정류장에서 타기').first);
      await tester.pumpAndSettle();
      expect(back.close!(), isTrue);
      await tester.pumpAndSettle();
      expect(find.byType(PlanList), findsOneWidget);
    });
  });

  group('하루 보기', () {
    testWidgets('눌러야 열리고 닫으면 시간표로 돌아온다', (tester) async {
      await open(tester, forecasts: rainyEast);
      expect(find.byType(DayPlayer), findsNothing);
      await tester.tap(find.text('하루 보기'));
      await tester.pumpAndSettle();
      expect(find.byType(DayPlayer), findsOneWidget);
      expect(find.text('09:00 한림공원'), findsOneWidget);

      // 움직임을 줄였으면 다음 장소로 건너뛴다
      await tester.tap(find.byTooltip('하루 따라가 보기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('성산일출봉, 비'), findsOneWidget);
      expect(find.text('2. 성산일출봉'), findsOneWidget);

      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(DayPlayer), findsNothing);
      expect(find.byType(PlanList), findsOneWidget);
    });

    testWidgets('끝까지 이어 보면 멈춘다', (tester) async {
      await open(tester, still: false);
      await tester.tap(find.text('하루 보기'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byTooltip('멈추기'), findsOneWidget);
      for (var i = 0; i < 260; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('하루 따라가 보기'), findsOneWidget);
      expect(find.text('4. 섭지코지'), findsOneWidget);
    });
  });

  testWidgets('다른 탭에 다녀와도 보던 날과 닫은 제안이 그대로다', (tester) async {
    final next = day.add(const Duration(days: 1));
    final container = await open(tester, routes: [
      for (final route in zigzag)
        route.copyWith(savedAt: route.savedAt.add(const Duration(days: 1))),
      savedRoute('비자림', day.add(const Duration(hours: 9)),
          lat: 33.4912, lng: 126.8105),
    ]);
    Future<void> show(Widget screen) async {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: screen,
        ),
      ));
      await tester.pumpAndSettle();
    }

    expect(find.text('비자림'), findsOneWidget);
    await tester.tap(find.text(dateLabel(AppLanguage.ko, next)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(dismissReorderLabel(AppLanguage.ko)));
    await tester.pumpAndSettle();
    expect(find.text('순서 변경'), findsNothing);

    await show(const SizedBox());
    await show(const RoutesScreen());
    expect(find.text('한림공원'), findsOneWidget);
    expect(find.text('비자림'), findsNothing);
    expect(find.text('순서 변경'), findsNothing);
  });

  group('고치기', () {
    testWidgets('장소를 넣고 되돌린다', (tester) async {
      final container = await open(tester);
      await tester.tap(find.text('장소 추가'));
      await tester.pumpAndSettle();
      expect(find.text('한담 카페'), findsOneWidget);
      await tester.tap(find.byTooltip('넣기'));
      await tester.pumpAndSettle();
      final ids = order(container);
      final added = ids.indexWhere((id) => id.startsWith('api-한담 카페'));
      expect(ids, hasLength(5));
      // 250m 떨어진 애월해안의 바로 앞이나 뒤에 들어간다
      expect([ids[added - 1], ids[added + 1]], contains('애월해안'));

      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(order(container), hasLength(4));
    });

    testWidgets('찾는 이름의 장소만 보여 준다', (tester) async {
      await open(tester);
      await tester.tap(find.text('장소 추가'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '없는 곳');
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('찾는 곳이 없어요'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '한담카페');
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('한담 카페'), findsOneWidget);
    });

    testWidgets('펼쳐서 머무는 시간을 늘리고 뺀다', (tester) async {
      final container = await open(tester);
      await tester.tap(find.text('한림공원'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('머무는 시간 10분 늘리기'));
      await tester.pumpAndSettle();
      expect(
          container
              .read(dayFlowProvider(dayKeyOf(day)))
              .plan
              .first
              .stayMinutes,
          80);

      await tester.tap(find.text('빼기'));
      await tester.pumpAndSettle();
      expect(order(container), isNot(contains('한림공원')));
      await tester.tap(find.text('되돌리기'));
      await tester.pumpAndSettle();
      expect(order(container).first, '한림공원');
    });

    testWidgets('지도의 번호를 누르면 그 장소가 펼쳐진다', (tester) async {
      await open(tester);
      final map = tester.widget<DayMap>(find.byType(DayMap));
      await tester.tapAt(map.view.locate(map.scene.pins.first.point));
      await tester.pumpAndSettle();
      expect(find.text('빼기'), findsOneWidget);
    });

    testWidgets('시트를 내리면 지도가 넓어진다', (tester) async {
      await open(tester);
      double frame() =>
          tester.widget<DayMap>(find.byType(DayMap)).view.frame.height;
      final before = frame();
      await tester.drag(find.textContaining('4곳, 이동'), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(frame(), greaterThan(before + 100));
    });
  });

  testWidgets('지도의 핀과 길은 순서를 바꿔도 같은 색이다', (tester) async {
    final container = await open(tester);
    Map<String, Color> colors() => {
          for (final pin
              in tester.widget<DayMap>(find.byType(DayMap)).scene.pins)
            pin.name: pin.color,
        };
    final before = colors();
    expect(before.values.toSet(), hasLength(4));
    final scene = tester.widget<DayMap>(find.byType(DayMap)).scene;
    expect(scene.legs.map((leg) => leg.color),
        scene.pins.skip(1).map((pin) => pin.color));
    await container
        .read(savedRoutesProvider.notifier)
        .reorderVisitsOfDay(order(container).reversed.toList());
    await tester.pumpAndSettle();
    expect(colors(), before);
  });

  testWidgets('비를 맞는 야외 일정을 알린다', (tester) async {
    await open(tester,
        size: const Size(390, 2200), forecasts: rainyEast);
    expect(find.textContaining('비 예보가 있어요').evaluate().length +
        find.textContaining('늦게 도착해요').evaluate().length, 3);
    final pins = tester.widget<DayMap>(find.byType(DayMap)).scene.pins;
    expect([for (final pin in pins) pin.warns], [false, true, true, true]);
  });

  testWidgets('일정이 없으면 오늘을 비워 보여 주고 가까운 곳을 넣는다', (tester) async {
    final container = await open(tester, routes: const []);
    expect(find.text('비어 있는 날'), findsOneWidget);
    expect(find.textContaining('오늘'), findsOneWidget);
    expect(find.text('하루 보기'), findsNothing);
    await tester.tap(find.text('장소 추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('넣기'));
    await tester.pumpAndSettle();
    final saved = container.read(savedRoutesProvider).requireValue.single;
    expect(DateUtils.isSameDay(saved.savedAt, DateTime.now()), isTrue);
    expect(find.text('한담 카페'), findsWidgets);
  });

  for (final language in AppLanguage.values) {
    testWidgets('작은 화면과 큰 글씨에서 넘치지 않는다 (${language.name})',
        (tester) async {
      final container = await open(
        tester,
        language: language,
        size: const Size(320, 640),
        textScale: 1.3,
        forecasts: rainyEast,
      );
      final back = container.read(innerBackProvider);
      expect(tester.takeException(), isNull);

      final list = find.descendant(
          of: find.byType(PlanList), matching: find.byType(Scrollable));
      final chips = find.byType(TripChips);
      await tester.scrollUntilVisible(chips.first, 80,
          scrollable: list.first);
      await tester.ensureVisible(chips.first);
      await tester.pumpAndSettle();
      await tester.tap(chips.first);
      await tester.pumpAndSettle();
      expect(find.byType(LegGuide), findsOneWidget);
      await tester.drag(find.byType(LegGuide), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      back.close!();
      await tester.pumpAndSettle();

      await tester.tap(find.text(reorderLabel(language)));
      await tester.pumpAndSettle();
      expect(find.byType(OrderCompare), findsOneWidget);
      expect(tester.takeException(), isNull);
      back.close!();
      await tester.pumpAndSettle();

      await tester.tap(find.text(viewDayLabel(language)));
      await tester.pumpAndSettle();
      expect(find.byType(DayPlayer), findsOneWidget);
      expect(tester.takeException(), isNull);
      back.close!();
      await tester.pumpAndSettle();

      await tester.tap(find.text(addPlaceLabel(language)));
      await tester.pumpAndSettle();
      expect(find.byTooltip(insertLabel(language)), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.pop(tester.element(find.byType(TextField)));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(PlanList), const Offset(0, -900));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
