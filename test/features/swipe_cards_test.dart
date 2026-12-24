import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/utils/flow_planner.dart';
import 'package:jejuflow/core/utils/trip_finder.dart';
import 'package:jejuflow/features/now/swipe_cards.dart';

import '../support/google_fonts_stub.dart';
import '../support/spot_fixture.dart';

void main() {
  setUp(stubGoogleFonts);

  const terminal = (lat: 33.4996, lng: 126.5147);
  const beach = (lat: 33.4622, lng: 126.3095);
  final card = RankedSpot(
    spot: testSpot('애월해안', beach),
    travel: findTrips(terminal, beach).first,
    weather: null,
  );
  final cards = GlobalKey<SwipeCardsState>();

  Future<void> open(
    WidgetTester tester,
    Future<Future<void> Function()?> Function(RankedSpot card) onAdd, {
    ValueChanged<RankedSpot>? onSkip,
  }) =>
      tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            width: 300,
            height: 300,
            child: SwipeCards(
              key: cards,
              cards: [card],
              addLabel: '추가',
              skipLabel: '건너뛰기',
              onOpen: (_) {},
              onAdd: onAdd,
              onSkip: onSkip ?? (_) {},
              builder: (card) => Text(card.spot.nameEn),
            ),
          ),
        ),
      ));

  testWidgets('묻는 사이에 카드가 사라져도 넣기로 한 곳은 저장한다', (tester) async {
    final answer = Completer<Future<void> Function()?>();
    var saved = 0;
    await open(tester, (_) => answer.future);
    unawaited(cards.currentState!.add());
    await tester.pump(const Duration(milliseconds: 300));

    await tester.pumpWidget(const SizedBox());
    answer.complete(() async => saved++);
    await tester.pump();
    expect(saved, 1);
  });

  testWidgets('저장하지 못하면 카드를 다시 보여 주고 이어서 쓸 수 있다', (tester) async {
    var skipped = 0;
    await open(
      tester,
      (_) async => () async => throw StateError('disk full'),
      onSkip: (_) => skipped++,
    );
    final adding = expectLater(cards.currentState!.add(), throwsStateError);
    await tester.pumpAndSettle();
    await adding;
    await tester.pumpAndSettle();
    expect(find.text('애월해안'), findsOneWidget);

    unawaited(cards.currentState!.skip());
    await tester.pumpAndSettle();
    expect(skipped, 1);
  });
}
