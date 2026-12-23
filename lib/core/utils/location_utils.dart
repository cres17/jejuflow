import 'package:geolocator/geolocator.dart';

import '../models/spot.dart';
import 'jeju_travel.dart';

/// 지금 있는 곳. 권한이 없거나 제때 찾지 못했거나 제주 밖이면 null이다.
Future<GeoPoint?> detectPosition() async {
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.medium,
    ).timeout(const Duration(seconds: 10));

    final position = (lat: pos.latitude, lng: pos.longitude);
    return isOnJeju(position) ? position : null;
  } catch (_) {
    return null;
  }
}

/// 위치를 모르면 제주시에서 시작한다.
SpotRegion regionOf(GeoPoint? position) =>
    position != null && position.lat < 33.38
        ? SpotRegion.seogwipo
        : SpotRegion.jejuCity;
