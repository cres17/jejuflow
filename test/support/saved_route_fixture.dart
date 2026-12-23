import 'package:flutter/material.dart';
import 'package:jejuflow/core/models/saved_route.dart';

SavedRoute savedRoute(
  String id,
  DateTime at, {
  String? name,
  double? lat,
  double? lng,
}) =>
    SavedRoute(
      id: id,
      spotId: 'api-$id',
      spotName: name ?? id,
      spotEmoji: '',
      accent: const Color(0xFF123456),
      savedAt: at,
      totalMinutes: 20,
      fee: 0,
      steps: const [
        RouteStep(
          type: 'walk',
          icon: 'walk',
          main: 'Walk',
          detail: '5 min',
          durationMinutes: 5,
        ),
      ],
      lat: lat,
      lng: lng,
    );
