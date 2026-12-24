import 'dart:convert';
import 'dart:io';

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/local.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/app.dart';
import 'package:jejuflow/core/constants/spot_data.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/models/place.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/models/weather.dart';
import 'package:jejuflow/core/utils/kma_forecast.dart';
import 'package:jejuflow/providers/app_providers.dart';

import '../support/memory_routes.dart';
import '../support/saved_route_fixture.dart';

const families = ['Inter', 'Montserrat', 'JetBrainsMono', 'NotoSansKR', 'NotoSansJP', 'NotoSansSC', 'Outfit'];
const weights = ['Thin', 'ExtraLight', 'Light', 'Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold', 'Black'];

/// 사진은 test/readme_shots/photos 에 있는 것을 쓴다.
class LocalPhotos extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(String url,
      {String? key, Map<String, String>? headers, bool withProgress = false}) async* {
    final file = const LocalFileSystem().file(photoFile(url));
    yield FileInfo(file, FileSource.Cache, DateTime(2100), url);
  }
}

const photoNames = ['yongduam', 'aqua', 'hamdeok', 'bijarim', 'seongsan', 'seopji', 'hallim', 'aewol'];
String photoUrl(String name) => 'https://photo.test/$name.jpg';
String photoFile(String url) => '${Directory.current.path}/test/readme_shots/photos/${url.split('/').last}';

Future<void> loadPhoto(ImageProvider provider) {
  final done = Completer<void>();
  provider.resolve(ImageConfiguration.empty).addListener(ImageStreamListener(
    (_, __) => done.isCompleted ? null : done.complete(),
    onError: (error, _) {
      debugPrint('PHOTO $error');
      if (!done.isCompleted) done.complete();
    },
  ));
  return done.future;
}

void realFonts() {
  final directory = Platform.environment['UNIT_TEST_ASSETS']!;
  ByteData read(String path) => ByteData.sublistView(File(path).readAsBytesSync());
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
    final key = Uri.decodeFull(utf8.decode(
        message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)));
    if (key.startsWith('google_fonts/')) {
      var name = key.substring('google_fonts/'.length);
            // 글꼴에 없는 한글은 한글 글꼴로 이어진다. 테스트에서는 이어 주지 않아 하나로 맞춘다.
      name = name.replaceFirst(RegExp('^(Inter|Outfit|Montserrat|JetBrainsMono)-'), 'NotoSansKR-');
      return read('/tmp/fonts/$name');
    }
    if (key != 'AssetManifest.bin') return read('$directory/$key');
    final manifest = Map<Object?, Object?>.from(
        const StandardMessageCodec().decodeMessage(read('$directory/$key')) as Map);
    for (final family in families) {
      for (final weight in weights) {
        final asset = 'google_fonts/$family-$weight.ttf';
        manifest[asset] = [
          {'asset': asset}
        ];
      }
    }
    return const StandardMessageCodec().encodeMessage(manifest);
  });
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final family in manifest) {
      final loader = FontLoader(family['family'] as String);
      for (final font in family['fonts'] as List) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
    for (final name in ['Roboto', 'sans-serif']) {
      final loader = FontLoader(name);
      for (final w in weights) {
        loader.addFont(Future.value(ByteData.sublistView(File('/tmp/fonts/NotoSansKR-$w.ttf').readAsBytesSync())));
      }
      await loader.load();
    }
  });
  setUp(realFonts);
  setUpAll(() {
    CachedNetworkImageProvider.defaultCacheManager = LocalPhotos();
    for (final spot in kSpots) {
      final name = switch (spotDisplayName(spot, AppLanguage.ko)) {
        '용두암' => 'yongduam',
        '아쿠아플라넷 제주' => 'aqua',
        '한림공원' => 'hallim',
        _ => null,
      };
      if (name != null) spot.photoUrl = photoUrl(name);
    }
  });

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = today.add(const Duration(days: 1));

  // 시간마다 달라지는 예시 날씨. 낮에는 맑고 저녁에 비가 온다.
  const warm = {10: '7°C', 11: '8°C', 12: '9°C', 13: '10°C', 14: '10°C', 15: '9°C', 16: '8°C', 17: '7°C'};
  ZoneForecast evening() => ZoneForecast(issued: '202612240500', fetchedAt: now, hours: {
        for (var hour = 0; hour < 72; hour++)
          kmaHourKey(kstNow(today.add(Duration(hours: hour)))): HourForecast(
            condition: hour % 24 >= 16 ? WeatherCondition.rain : WeatherCondition.clear,
            temperature: warm[hour % 24] ?? '6°C',
            wind: 3,
          ),
      });

  ZoneForecast forecast({required int rainFrom, required int rainUntil, WeatherCondition base = WeatherCondition.clear, String temp = '9°C'}) =>
      ZoneForecast(issued: '202612240500', fetchedAt: now, hours: {
        for (var hour = 0; hour < 72; hour++)
          kmaHourKey(kstNow(today.add(Duration(hours: hour)))): HourForecast(
            condition: hour % 24 >= rainFrom && hour % 24 < rainUntil ? WeatherCondition.rain : base,
            temperature: temp,
            wind: 3,
          ),
      });

  final forecasts = {
    WeatherZone.north: forecast(rainFrom: 25, rainUntil: 25, base: WeatherCondition.cloudy, temp: '8°C'),
    WeatherZone.east: forecast(rainFrom: 12, rainUntil: 16, temp: '9°C'),
    WeatherZone.south: forecast(rainFrom: 25, rainUntil: 25, temp: '12°C'),
    WeatherZone.west: forecast(rainFrom: 25, rainUntil: 25, temp: '10°C'),
  };

  SavedRoute visit(String id, int hour, double lat, double lng, [SpotCategory c = SpotCategory.outdoor, bool meal = false]) =>
      savedRoute(id, day.add(Duration(hours: hour)), lat: lat, lng: lng, category: c, isMeal: meal).copyWith(photoUrl: photoUrl(const {
        '함덕해수욕장': 'hamdeok', '비자림': 'bijarim', '성산일출봉': 'seongsan',
        '섭지코지': 'seopji', '한림공원': 'hallim', '애월해안': 'aewol',
      }[id]!));

  final eastDay = [
    visit('함덕해수욕장', 9, 33.5431, 126.6696),
    visit('비자림', 11, 33.4912, 126.8105),
    visit('성산일출봉', 14, 33.4580, 126.9425),
    visit('섭지코지', 16, 33.4242, 126.9310),
  ];
  final zigzag = [
    visit('한림공원', 9, 33.3977, 126.2497),
    visit('성산일출봉', 11, 33.4580, 126.9425),
    visit('애월해안', 13, 33.4622, 126.3095),
    visit('섭지코지', 15, 33.4242, 126.9310),
  ];

  Future<ProviderContainer> open(WidgetTester tester, {List<SavedRoute> routes = const [], DateTime? preview, int tab = 0, Size size = const Size(390, 844), bool varied = false, AppLanguage lang = AppLanguage.ko}) async {
    debugDisableShadows = false;
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(tester.view.reset);
    final container = ProviderContainer(overrides: [
      appLanguageProvider.overrideWith((ref) => lang),
      languageSelectedProvider.overrideWith((ref) => true),
      routeRemindersEnabledProvider.overrideWith((ref) => true),
      appInitProvider.overrideWith((ref) async {}),
      savedRoutesProvider.overrideWith(() => MemoryRoutes(routes)),
      zoneForecastProvider.overrideWith((ref, zone) async => varied ? evening() : forecasts[zone]),
      spotPhotosProvider.overrideWith((ref, id) async => const []),
      allPlaceSpotsProvider.overrideWith((ref, type) async => type == PlaceType.tourist ? kSpots : const <Spot>[]),
      previewTimeProvider.overrideWith((ref) => preview),
      appOpenSeedProvider.overrideWith((ref) => 7),
    ]);
    addTearDown(container.dispose);
    await tester.runAsync(() async {
      for (final name in photoNames) {
        final photo = CachedNetworkImageProvider(photoUrl(name));
        await loadPhoto(photo);
        await loadPhoto(ResizeImage(photo, width: 200));
      }
      await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const JejuFlowApp()));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump(const Duration(milliseconds: 1300));
    if (tab != 0) {
      container.read(tabIndexProvider.notifier).state = tab;
    }
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    // 그림(로고)과 글꼴은 가짜 시계 밖에서 읽힌다
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 700)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
    debugDisableShadows = true;
  }

  DateTime at(int h) => today.add(Duration(hours: h));

  Future<void> beats(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('sunset', (tester) async {
    await open(tester, preview: DateTime(now.year, now.month, now.day, 15, 20), size: const Size(390, 844));
    await shot(tester, 'now-sunset-844');
    await close(tester);
  });
  for (final hour in [13, 17]) {
    for (final h in [660.0, 844.0]) {
      testWidgets('now $hour $h', (tester) async {
        await open(tester, preview: at(hour), varied: true, size: Size(390, h));
        await shot(tester, 'now-$hour-${h.toInt()}');
        await close(tester);
      });
    }
  }
  for (final size in const [Size(390, 844), Size(390, 1500), Size(820, 900)]) {
    final n = '${size.width.toInt()}x${size.height.toInt()}';
    testWidgets('plan $n', (tester) async {
      await open(tester, routes: eastDay, tab: 2, size: size);
      await shot(tester, 'plan-$n');
      await tester.tap(find.textContaining('정류장에서 타기').first);
      await beats(tester);
      await shot(tester, 'leg-$n');
      await close(tester);
    });
    testWidgets('order $n', (tester) async {
      await open(tester, routes: zigzag, tab: 2, size: size);
      await shot(tester, 'zigzag-$n');
      await tester.tap(find.text('순서 변경'));
      await beats(tester);
      await shot(tester, 'order-$n');
      await close(tester);
    });
    testWidgets('legfar $n', (tester) async {
      await open(tester, routes: zigzag, tab: 2, size: size);
      await tester.tap(find.textContaining('정류장에서 타기').first);
      await beats(tester);
      await shot(tester, 'legfar-$n');
      await close(tester);
    });
    testWidgets('player $n', (tester) async {
      await open(tester, routes: eastDay, tab: 2, size: size);
      await tester.tap(find.text('하루 보기'));
      await beats(tester);
      await tester.tap(find.byTooltip('하루 따라가 보기'));
      await beats(tester);
      await shot(tester, 'player-$n');
      await close(tester);
    });
  }
  testWidgets('move', (tester) async {
    await open(tester, tab: 1, varied: true, size: const Size(390, 1100));
    await shot(tester, 'move');
    await close(tester);
  });
}
