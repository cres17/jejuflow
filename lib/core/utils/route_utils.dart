import '../models/bus_arrival.dart';
import '../models/saved_route.dart';
import '../models/spot.dart';
import 'jeju_travel.dart';
import 'time_utils.dart';

class DayPlanItem {
  const DayPlanItem({
    required this.route,
    required this.spot,
    required this.arrival,
    required this.departure,
    required this.stayMinutes,
    required this.point,
    required this.travel,
    required this.order,
  });

  final SavedRoute route;
  final Spot? spot;
  final DateTime arrival;
  final DateTime departure;
  final int stayMinutes;

  /// 위치를 모르는 일정은 null이다.
  final GeoPoint? point;

  /// 앞 장소에서 오는 길. 첫 장소이거나 위치를 모르면 null이다.
  final Travel? travel;
  final int order;

  /// 비를 맞는 곳인지. 확인하지 못했으면 null이다.
  bool? get isOutdoor => switch (spot?.category ?? route.category) {
        null => null,
        final category => category == SpotCategory.outdoor,
      };
}

List<RouteStep> buildRouteSteps(Spot spot, BusArrival? busArrival) {
  final waitMin = busArrival?.arrivalMinutes ?? spot.busWaitMinutes;
  final walkMinutes = spot.walkMinutes;
  // 정류장을 확인하지 못한 장소에는 지어낸 시간을 적지 않는다
  if (waitMin == null || walkMinutes == null) return const [];
  return [
    const RouteStep(
      type: 'start',
      icon: 'start',
      main: 'Your location',
      detail: 'Walk to nearest bus stop',
      durationMinutes: 0,
    ),
    RouteStep(
      type: 'walk',
      icon: 'walk',
      main: 'Walk to ${spot.nearestStop}',
      detail: '~3 min walk',
      durationMinutes: 3,
    ),
    RouteStep(
      type: 'bus',
      icon: 'bus',
      main: 'Bus ${spot.busRoutes[0]}',
      detail: 'Wait ~$waitMin min',
      durationMinutes: waitMin,
    ),
    RouteStep(
      type: 'walk',
      icon: 'walk',
      main: 'Walk to ${spot.nameEn}',
      detail: '$walkMinutes min from stop',
      durationMinutes: walkMinutes,
    ),
    RouteStep(
      type: 'arrive',
      icon: 'arrive',
      main: spot.nameEn,
      detail: 'Open ${spot.hours} · ${formatWon(spot.fee)}',
      durationMinutes: 0,
    ),
  ];
}

SavedRoute buildSavedRoute(Spot spot, BusArrival? busArrival,
    {DateTime? scheduledAt}) {
  final steps = buildRouteSteps(spot, busArrival);
  final date = scheduledAt ?? DateTime.now();
  return SavedRoute(
    id: '${spot.id}-${date.millisecondsSinceEpoch}',
    spotId: spot.id,
    spotName: spot.nameEn,
    spotEmoji: spot.emoji,
    accent: spot.accentColor,
    savedAt: date,
    totalMinutes: steps.fold(0, (sum, step) => sum + step.durationMinutes),
    fee: spot.fee,
    steps: steps,
    lat: spot.lat,
    lng: spot.lng,
    koreanName: spot.nameEn,
    contentId: spot.contentId,
    photoUrl: spot.photoUrl,
    category: spot.category,
    isMeal: spot.isMeal,
  );
}

({int minutes, int minKrw, int maxKrw}) estimateTaxi(int totalMinutes) => (
      minutes: (totalMinutes * 0.5).round(),
      minKrw: (totalMinutes * 600).round(),
      maxKrw: (totalMinutes * 900).round(),
    );

List<DayPlanItem> buildDayPlan(
    List<SavedRoute> routes, Map<String, Spot> spots) {
  final sorted = _byVisitTime(routes);
  final items = <DayPlanItem>[];
  DateTime? previousDeparture;
  GeoPoint? previousPoint;

  for (final route in sorted) {
    final spot = spots[route.spotId];
    final point = _pointOf(route, spot);
    final travel = previousPoint != null && point != null
        ? estimateTravel(previousPoint, point)
        : null;
    final visitTime = visitTimeOf(route);
    final earliestArrival =
        previousDeparture?.add(Duration(minutes: travel?.minutes ?? 0));
    final arrival =
        earliestArrival != null && earliestArrival.isAfter(visitTime)
            ? earliestArrival
            : visitTime;
    final stayMinutes = spot == null ? 70 : estimateVisitMinutes(spot);
    final departure = arrival.add(Duration(minutes: stayMinutes));

    items.add(DayPlanItem(
      route: route,
      spot: spot,
      arrival: arrival,
      departure: departure,
      stayMinutes: stayMinutes,
      point: point,
      travel: travel,
      order: items.length + 1,
    ));

    previousDeparture = departure;
    previousPoint = point ?? previousPoint;
  }

  return items;
}

/// 시각을 정하지 않은 일정이 시작하는 시각
const dayStartHour = 9;

/// 날짜만 고른 일정은 자정으로 저장된다. 이때는 아침에 나서는 것으로 본다.
bool hasVisitTime(SavedRoute route) =>
    route.savedAt.hour != 0 || route.savedAt.minute != 0;

DateTime visitTimeOf(SavedRoute route) => hasVisitTime(route)
    ? route.savedAt
    : DateTime(route.savedAt.year, route.savedAt.month, route.savedAt.day,
        dayStartHour);

/// 방문 시각 순서. 시각이 같으면 저장된 순서를 지킨다(List.sort는 순서를 보장하지 않는다).
List<SavedRoute> _byVisitTime(List<SavedRoute> routes) {
  final indexed = routes.indexed.toList()
    ..sort((a, b) {
      final byTime = visitTimeOf(a.$2).compareTo(visitTimeOf(b.$2));
      return byTime != 0 ? byTime : a.$1.compareTo(b.$1);
    });
  return [for (final (_, route) in indexed) route];
}

// 내장 장소가 아닌 TourAPI 장소는 일정에 저장된 좌표를 쓴다.
GeoPoint? _pointOf(SavedRoute route, Spot? spot) {
  if (spot != null) return (lat: spot.lat, lng: spot.lng);
  final (lat, lng) = (route.lat, route.lng);
  return lat == null || lng == null ? null : (lat: lat, lng: lng);
}

/// 하루 일정을 [orderedIds] 순서로 바꾼다. 방문 시각은 그대로 두고 장소만 자리를 바꾸며,
/// 목록에 없는 다른 날짜의 일정은 건드리지 않는다.
List<SavedRoute> reorderVisits(
    List<SavedRoute> routes, List<String> orderedIds) {
  final byId = {for (final route in routes) route.id: route};
  final ordered = [
    for (final id in orderedIds)
      if (byId[id] case final route?) route
  ];
  final times = _byVisitTime(ordered).map((route) => route.savedAt).toList();
  final next = [
    for (final (i, route) in ordered.indexed) route.copyWith(savedAt: times[i])
  ].iterator;
  final moved = ordered.map((route) => route.id).toSet();
  return [
    for (final route in routes)
      if (moved.contains(route.id) && next.moveNext()) next.current else route
  ];
}

int estimateVisitMinutes(Spot spot) {
  final tags = spot.tags.map((tag) => tag.toLowerCase()).toSet();
  final name = spot.nameEn.toLowerCase();
  if (tags.contains('beach')) return 90;
  if (tags.contains('family') || tags.contains('garden')) return 110;
  if (tags.contains('crater') ||
      tags.contains('volcanic') ||
      name.contains('peak')) {
    return 85;
  }
  if (tags.contains('walking') || tags.contains('forest')) return 80;
  if (spot.category == SpotCategory.indoor) return 70;
  if (name.contains('waterfall') || tags.contains('photo')) return 55;
  return 75;
}
