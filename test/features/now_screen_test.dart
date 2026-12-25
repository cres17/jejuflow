import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/place_kind.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';
import 'package:jejuflow/core/utils/recommender.dart';
import 'package:jejuflow/core/utils/trip_finder.dart';
import 'package:jejuflow/features/now/now_screen.dart';
import 'package:jejuflow/features/now/swipe_cards.dart';
import 'package:jejuflow/providers/app_providers.dart';
import 'package:jejuflow/shared/widgets/sun_arc.dart';

import '../support/google_fonts_stub.dart';
import '../support/memory_routes.dart';
import '../support/spot_fixture.dart';

void main() {
  setUp(stubGoogleFonts);

  const terminal = (lat: 33.4996, lng: 126.5147);
  RankedSpot ranked(String name, GeoPoint point, [SpotReason? reason]) =>
      RankedSpot(
        spot: testSpot(name, point, category: SpotCategory.indoor),
        travel: findTrips(terminal, point).first,
        weather: null,
        reason: reason,
      );

  Future<ProviderContainer> open(
    WidgetTester tester, {
    AppLanguage language = AppLanguage.ko,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      appLanguageProvider.overrideWith((ref) => language),
      savedRoutesProvider.overrideWith(() => MemoryRoutes(const [])),
      zoneForecastProvider.overrideWith((ref, zone) async => null),
      spotPhotosProvider.overrideWith((ref, id) async => const []),
      recommendedSpotsProvider.overrideWith((ref) async => [
            ranked('애월해안', (lat: 33.4622, lng: 126.3095), SpotReason.sunset),
            ranked('비자림', (lat: 33.4912, lng: 126.8105)),
            ranked('성산일출봉', (lat: 33.4580, lng: 126.9425)),
          ]),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          // 햇살이 계속 돌아 화면이 멈추지 않는다
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: const NowScreen(),
      ),
    ));
    // 화면을 연 뒤 잠시 있다가 실시간 자료를 부른다
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('화면이 위아래로 움직이지 않는다', (tester) async {
    await open(tester);
    final title = find.text('오늘의 추천');
    final before = tester.getTopLeft(title);
    await tester.drag(title, const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(title), before);
    expect(find.byType(Scrollable), findsNothing);
    expect(find.textContaining('↓'), findsNothing);
    expect(find.textContaining('↑'), findsNothing);
  });

  testWidgets('권하는 까닭을 보여 주고, 넘긴 종류를 기억한다', (tester) async {
    final container = await open(tester);
    expect(find.text('노을 질 때 도착해요'), findsOneWidget);
    expect(container.read(tasteProvider).isEmpty, isTrue);
    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    expect(find.text('노을 질 때 도착해요'), findsNothing);
    expect(container.read(tasteProvider).minutesFor(PlaceKind.coast),
        lessThan(0));
  });

  testWidgets('왼쪽으로 넘기면 건너뛰고, 덜 끌면 제자리로 돌아온다', (tester) async {
    final container = await open(tester);
    await tester.drag(find.text('애월해안'), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(container.read(skippedSpotIdsProvider), isEmpty);
    await tester.drag(find.text('애월해안'), const Offset(-160, 0));
    await tester.pumpAndSettle();
    expect(container.read(skippedSpotIdsProvider), {'api-애월해안'});
    expect(find.text('애월해안'), findsNothing);
    expect(find.text('2곳'), findsOneWidget);
  });

  testWidgets('오른쪽으로 넘기면 언제 갈지 묻고 일정에 넣는다', (tester) async {
    final container = await open(tester);
    await tester.drag(find.text('애월해안'), const Offset(160, 0));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(Dialog), matching: find.text('취소')));
    await tester.pumpAndSettle();
    expect(container.read(savedRoutesProvider).requireValue, isEmpty);
    expect(find.text('애월해안'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '추가'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(Dialog), matching: find.text('추가')));
    await tester.pumpAndSettle();
    expect(container.read(savedRoutesProvider).requireValue.single.spotId,
        'api-애월해안');
    expect(
        find.descendant(
            of: find.byType(SwipeCards), matching: find.text('애월해안')),
        findsNothing);
  });

  testWidgets('모두 넘기면 다시 볼 수 있다', (tester) async {
    await open(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('건너뛰기'));
      await tester.pumpAndSettle();
    }
    expect(find.text('추천을 모두 봤어요'), findsOneWidget);
    await tester.tap(find.text('다시 보기'));
    await tester.pumpAndSettle();
    expect(find.text('애월해안'), findsOneWidget);
  });

  testWidgets('해를 끌면 그 시각으로 추천받고 다시 지금으로 돌아온다', (tester) async {
    final container = await open(tester);
    final later = DateTime.now().hour < 13;
    final sun = tester.getCenter(find.byType(SunArc));
    final gesture = await tester.startGesture(sun);
    await gesture.moveTo(sun + Offset(later ? 130 : -130, 40));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final preview = container.read(previewTimeProvider)!;
    expect(preview.hour, later ? greaterThan(16) : lessThan(10));
    await tester.tap(find.text('지금으로'));
    await tester.pumpAndSettle();
    expect(container.read(previewTimeProvider), isNull);
  });

  for (final language in AppLanguage.values) {
    for (final size in const [Size(320, 568), Size(430, 932)]) {
      testWidgets(
          '한 화면에 모두 들어간다 (${language.name}, ${size.height.round()})',
          (tester) async {
        await open(tester, language: language, size: size, textScale: 1.5);
        expect(tester.takeException(), isNull);
        final add = tester.getRect(find.byType(FilledButton));
        expect(add.bottom, lessThanOrEqualTo(size.height - 90));
        expect(tester.getSize(find.byType(SwipeCards)).height,
            greaterThan(110));
      });
    }
  }
}
