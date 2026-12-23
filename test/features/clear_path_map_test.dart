import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/features/routes/clear_path_map.dart';
import 'package:jejuflow/providers/app_providers.dart';

import '../support/forecast_fixture.dart';
import '../support/google_fonts_stub.dart';
import '../support/saved_route_fixture.dart';

void main() {
  setUp(stubGoogleFonts);

  final tomorrow = DateTime.now().add(const Duration(days: 1));
  final day = DateTime(tomorrow.year, tomorrow.month, tomorrow.day);
  DateTime at(int hour) => day.add(Duration(hours: hour));

  final routes = [
    savedRoute('애월해안', at(9), lat: 33.4622, lng: 126.3095),
    savedRoute('성산일출봉', at(13), lat: 33.4580, lng: 126.9425),
    savedRoute('올레시장', at(17), lat: 33.2530, lng: 126.5600),
  ];

  // 동쪽만 온종일 비가 온다
  final forecasts = {
    for (final zone in WeatherZone.values)
      zone: rainyHours(day, from: 0, until: zone == WeatherZone.east ? 24 : 0),
  };

  Future<List<int>> open(
    WidgetTester tester, {
    List<SavedRoute>? visits,
    bool still = true,
  }) async {
    final stops = <int>[];
    final plan = buildDayPlan(visits ?? routes, const {});
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 342,
            child: ClearPathMap(
              plan: plan,
              forecasts: forecasts,
              lang: AppLanguage.ko,
              nameOf: (item) => item.route.id,
              onStopChanged: stops.add,
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    return stops;
  }

  testWidgets('해의 길을 누르면 그 시각의 장소와 날씨를 알려 준다', (tester) async {
    final stops = await open(tester);
    expect(find.text('09:00 애월해안, 맑음'), findsOneWidget);
    // 8시부터 20시까지를 x 40부터 302까지에 놓는다
    await tester.tapAt(const Offset(160, 240));
    await tester.pump();
    expect(find.text('13:30 성산일출봉, 비'), findsOneWidget);
    expect(stops, [0, 1]);

    await tester.dragFrom(const Offset(160, 240), const Offset(-100, 0));
    await tester.pump();
    expect(find.textContaining('애월해안'), findsOneWidget);
    expect(stops, [0, 1, 0]);
  });

  testWidgets('움직임을 줄이면 다음 장소로 건너뛴다', (tester) async {
    await open(tester);
    final play = find.byTooltip('하루 따라가 보기');
    for (final text in [
      '13:00 성산일출봉, 비',
      '17:00 올레시장, 맑음',
      '09:00 애월해안, 맑음',
    ]) {
      await tester.tap(play);
      await tester.pump();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('이어 보면 하루 끝까지 가서 멈춘다', (tester) async {
    final stops = await open(tester, still: false);
    await tester.tap(find.byTooltip('하루 따라가 보기'));
    await tester.pump();
    expect(find.byTooltip('멈추기'), findsOneWidget);
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('20:00 올레시장, 맑음'), findsOneWidget);
    expect(find.byTooltip('하루 따라가 보기'), findsOneWidget);
    expect(stops, [0, 1, 2]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('화면 읽기에서는 한 시간씩 옮긴다', (tester) async {
    await open(tester);
    SemanticsNode node() =>
        tester.getSemantics(find.bySemanticsLabel('하루 동선 지도'));
    expect(node().value, '09:00 애월해안, 맑음');
    node().owner!.performAction(node().id, SemanticsAction.increase);
    await tester.pump();
    expect(node().value, '10:00 애월해안, 맑음');
    node().owner!.performAction(node().id, SemanticsAction.decrease);
    await tester.pump();
    expect(node().value, '09:00 애월해안, 맑음');
  });

  testWidgets('위치를 아는 장소가 없어도 섬과 날씨는 보여 준다', (tester) async {
    await open(tester, visits: [savedRoute('이름뿐인 곳', at(9))]);
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).onPressed,
      isNull,
    );
  });
}
