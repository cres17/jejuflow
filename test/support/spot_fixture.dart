import 'package:flutter/material.dart';
import 'package:jejuflow/core/models/spot.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';

Spot testSpot(
  String name,
  GeoPoint point, {
  SpotCategory category = SpotCategory.outdoor,
  String hours = '',
  List<String> tags = const ['api'],
}) =>
    Spot(
      id: 'api-$name',
      nameEn: name,
      emoji: '',
      sub: '',
      category: category,
      region: SpotRegion.jejuCity,
      nearestStop: '',
      stopId: '',
      busRoutes: const ['KakaoMap'],
      bgColor: Colors.white,
      accentColor: Colors.black,
      fee: 0,
      hours: hours,
      tags: tags,
      altSpotId: null,
      contentId: '',
      lat: point.lat,
      lng: point.lng,
    );
