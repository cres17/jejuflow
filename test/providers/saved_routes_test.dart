import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:jejuflow/core/models/saved_routes_codec.dart';
import 'package:jejuflow/providers/app_providers.dart';

import '../support/saved_route_fixture.dart';

void main() {
  late Directory directory;
  late Box<String> box;
  final day = DateTime(2026, 12, 24);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('jejuflow_routes');
    Hive.init(directory.path);
    await Hive.openBox<String>('cache');
    box = await Hive.openBox<String>('routes');
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  ProviderContainer open() {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    return container;
  }

  List<String> storedIds() =>
      [for (final route in decodeSavedRoutes(box.get('saved_routes')).routes) route.id];

  test('앱을 연 직후 추가해도 저장돼 있던 일정을 덮어쓰지 않는다', () async {
    final existing = [savedRoute('a', day), savedRoute('b', day)];
    await box.put('saved_routes', existing.map((r) => r.toJson()).join('||'));

    await open().read(savedRoutesProvider.notifier).add(savedRoute('new', day));

    expect(storedIds(), ['new', 'a', 'b']);
  });

  test('읽지 못한 항목은 따로 보관하고 나머지 일정에 이어서 저장한다', () async {
    await box.put('saved_routes', '${savedRoute('a', day).toJson()}||{"id":"broken"}');

    await open().read(savedRoutesProvider.notifier).add(savedRoute('new', day));

    expect(storedIds(), ['new', 'a']);
    expect(jsonDecode(box.get('saved_routes_unreadable')!), ['{"id":"broken"}']);
  });

  test('순서를 바꾸면 선택한 날짜의 방문 시각만 서로 바뀐다', () async {
    final other = savedRoute('other-day', DateTime(2026, 12, 25, 9));
    await box.put(
      'saved_routes',
      encodeSavedRoutes([
        other,
        savedRoute('late', day.add(const Duration(hours: 15))),
        savedRoute('early', day.add(const Duration(hours: 10))),
      ]),
    );
    final container = open();

    await container
        .read(savedRoutesProvider.notifier)
        .reorderVisitsOfDay(['late', 'early']);

    final stored = {
      for (final route in decodeSavedRoutes(box.get('saved_routes')).routes)
        route.id: route.savedAt
    };
    expect(stored['late'], day.add(const Duration(hours: 10)));
    expect(stored['early'], day.add(const Duration(hours: 15)));
    expect(stored['other-day'], other.savedAt);
  });
}
