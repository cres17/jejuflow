import 'package:flutter/material.dart';

import 'place_kind.dart';

enum SpotCategory { outdoor, indoor, both }
enum SpotRegion { jejuCity, seogwipo }

class Spot {
  final String id;
  final String nameEn;
  final String emoji;
  final String sub;
  final SpotCategory category;
  final SpotRegion region;
  final String nearestStop;
  final String stopId;
  final List<String> busRoutes;

  /// 정류장에서 걷는 시간과 버스를 기다리는 시간. 확인하지 못한 장소는 null이다.
  final int? walkMinutes;
  final int? busWaitMinutes;
  final Color bgColor;
  final Color accentColor;
  final int fee;
  final String hours;
  final List<String> tags;
  final String? altSpotId;
  final String contentId;
  final double lat;
  final double lng;
  final PlaceKind? _kind;

  // Populated from API
  String? photoUrl;
  String? descriptionEn;

  Spot({
    required this.id,
    required this.nameEn,
    required this.emoji,
    required this.sub,
    required this.category,
    required this.region,
    required this.nearestStop,
    required this.stopId,
    required this.busRoutes,
    this.walkMinutes,
    this.busWaitMinutes,
    required this.bgColor,
    required this.accentColor,
    required this.fee,
    required this.hours,
    required this.tags,
    required this.altSpotId,
    required this.contentId,
    required this.lat,
    required this.lng,
    PlaceKind? kind,
  }) : _kind = kind;

  factory Spot.fromMap(Map<String, dynamic> m) => Spot(
    id:             m['id'],
    nameEn:         m['name_en'],
    emoji:          m['emoji'],
    sub:            m['sub'],
    category:       SpotCategory.values.firstWhere((e) => e.name == (m['category'] as String).replaceAll('-', '')),
    region:         m['region'] == 'jeju-city' ? SpotRegion.jejuCity : SpotRegion.seogwipo,
    nearestStop:    m['nearestStop'],
    stopId:         m['stopId'],
    busRoutes:      List<String>.from(m['busRoutes']),
    walkMinutes:    m['walkMinutes'],
    busWaitMinutes: m['busWaitMinutes'],
    bgColor:        Color(m['bgColor']),
    accentColor:    Color(m['accentColor']),
    fee:            m['fee'],
    hours:          m['hours'],
    tags:           List<String>.from(m['tags']),
    altSpotId:      m['altSpotId'],
    contentId:      m['contentId'],
    lat:            (m['lat'] as num).toDouble(),
    lng:            (m['lng'] as num).toDouble(),
  );

  bool get isOutdoor => category == SpotCategory.outdoor;
  bool get isIndoor  => category == SpotCategory.indoor || category == SpotCategory.both;
  bool get isInJejuCity => region == SpotRegion.jejuCity;
  /// 어떤 곳인지. 받은 분류가 없으면 태그와 이름으로 짐작한다.
  late final PlaceKind kind = _kind ?? PlaceKind.guess(nameEn, tags: tags);

  bool get isMeal => tags.contains('restaurant') || tags.contains('cafe');
}
