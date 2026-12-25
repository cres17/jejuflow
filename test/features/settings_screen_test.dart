import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/features/settings/settings_screen.dart';
import 'package:jejuflow/providers/app_providers.dart';

import '../support/google_fonts_stub.dart';
import '../support/spot_fixture.dart';

void main() {
  setUp(stubGoogleFonts);

  testWidgets('언어와 알림만 고른다', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        appLanguageProvider.overrideWith((ref) => AppLanguage.ko),
        routeRemindersEnabledProvider.overrideWith((ref) => false),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();
    for (final name in ['언어', '한국어', 'English', '日本語', '中文', '일정 알림']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('방문자'), findsNothing);
    expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
  });

  testWidgets('익힌 취향이 있을 때만 지울 수 있게 보여 준다', (tester) async {
    final container = ProviderContainer(overrides: [
      appLanguageProvider.overrideWith((ref) => AppLanguage.ko),
      routeRemindersEnabledProvider.overrideWith((ref) => false),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('지우기'), findsNothing);

    container.read(tasteProvider.notifier).added(
        testSpot('비자림', (lat: 33.4912, lng: 126.8105)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('지우기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('지우기'));
    await tester.pumpAndSettle();
    expect(container.read(tasteProvider).isEmpty, isTrue);
    expect(find.text('지우기'), findsNothing);
  });
}
