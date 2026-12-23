import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:jejuflow/core/models/place.dart';
import 'package:jejuflow/core/services/tour_service.dart';

/// 쪽 번호마다 정해 둔 응답을 돌려준다. null이면 요청 한도 초과 오류를 보낸다.
class _Pages implements HttpClientAdapter {
  _Pages(this.pages);

  final List<List<String>?> pages;
  final requested = <int>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final pageNo = int.parse(options.uri.queryParameters['pageNo']!);
    requested.add(pageNo);
    final titles = pageNo <= pages.length ? pages[pageNo - 1] : <String>[];
    final body = {
      'response': {
        'header': {'resultCode': titles == null ? '0022' : '0000'},
        'body': {
          'items': titles == null || titles.isEmpty
              ? ''
              : {
                  'item': [
                    for (final title in titles)
                      {
                        'contentid': '$pageNo-$title',
                        'title': title,
                        'mapx': '126.5',
                        'mapy': '33.4',
                      },
                  ],
                },
        },
      },
    };
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('jejuflow_tour');
    Hive.init(directory.path);
    await Hive.openBox<String>('cache');
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  Future<List<String>> titles(PlaceType type) async => [
        for (final place in await TourService.fetchAllPlaces(type, numOfRows: 3))
          place.title,
      ];

  test('카페가 섞인 쪽에서 멈추지 않고 음식점과 카페를 끝까지 받는다', () async {
    final pages = _Pages([
      ['고기국수', '바다 카페', '흑돼지'],
      ['해물라면', '돌담 커피'],
    ]);
    TourService.dio.httpClientAdapter = pages;

    final results = await Future.wait([
      titles(PlaceType.restaurant),
      titles(PlaceType.cafe),
    ]);
    expect(results, [
      ['고기국수', '흑돼지', '해물라면'],
      ['바다 카페', '돌담 커피'],
    ]);
    // 같은 목록을 두 번 받지 않는다
    expect(pages.requested, [1, 2]);
    expect(await titles(PlaceType.cafe), ['바다 카페', '돌담 커피']);
    expect(pages.requested, [1, 2]);
  });

  test('중간에 실패하면 받은 데까지만 쓰고 다음에 처음부터 다시 받는다', () async {
    TourService.dio.httpClientAdapter = _Pages([
      ['성산일출봉', '비자림', '만장굴'],
      null,
    ]);
    expect(await titles(PlaceType.tourist), ['성산일출봉', '비자림', '만장굴']);

    TourService.dio.httpClientAdapter = _Pages([
      ['성산일출봉', '비자림', '만장굴'],
      ['섭지코지'],
    ]);
    expect(await titles(PlaceType.tourist),
        ['성산일출봉', '비자림', '만장굴', '섭지코지']);
  });
}
