import '../models/bus_arrival.dart';
import '../models/saved_route.dart';
import '../models/spot.dart';
import '../models/trip.dart';
import 'jeju_travel.dart';
import 'time_utils.dart';
import 'trip_finder.dart';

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
  final Trip? travel;
  final int order;

  /// 앞 장소를 나서는 시각. 방문 시각까지 여유가 있으면 앞 장소에서 더 머물다 나선다.
  DateTime? get setOff => switch (travel) {
        null => null,
        final travel => arrival.subtract(Duration(minutes: travel.minutes)),
      };

  /// 정해 둔 시각보다 늦게 도착하는 시간(분)
  int get lateMinutes => hasVisitTime(route)
      ? arrival.difference(route.savedAt).inMinutes
      : 0;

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

/// 하루 일정을 시각 순서로 놓고 도착할 시각을 셈한다. [choices]는 이동마다 고른 방법이다.
List<DayPlanItem> buildDayPlan(
  List<SavedRoute> routes,
  Map<String, Spot> spots, {
  TripChoices choices = const {},
}) {
  final sorted = _byVisitTime(routes);
  final items = <DayPlanItem>[];
  DateTime? previousDeparture;
  GeoPoint? previousPoint;

  for (final route in sorted) {
    final spot = spots[route.spotId];
    final point = _pointOf(route, spot);
    final travel = previousPoint != null && point != null
        ? chosenTrip(previousPoint, point, choices)
        : null;
    final visitTime = visitTimeOf(route);
    final earliestArrival =
        previousDeparture?.add(Duration(minutes: travel?.minutes ?? 0));
    final arrival =
        earliestArrival != null && earliestArrival.isAfter(visitTime)
            ? earliestArrival
            : visitTime;
    final stayMinutes = route.stayMinutes ??
        (spot == null ? _defaultStayMinutes : estimateVisitMinutes(spot));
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

/// 어떤 곳인지 자세히 모르는 장소에 머무는 시간
const _defaultStayMinutes = 70;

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

/// [before]에서 [after]로 고친 것만 [current]에서 되돌린다. 그 뒤에 따로 넣거나 고치거나 뺀
/// 일정은 그대로 둔다.
List<SavedRoute> undoEdit(List<SavedRoute> before, List<SavedRoute> after,
    List<SavedRoute> current) {
  final was = {for (final route in before) route.id};
  final became = {for (final route in after) route.id: route};
  final now = {for (final route in current) route.id: route};
  return [
    for (final route in current)
      if (!was.contains(route.id) && !became.containsKey(route.id)) route,
    for (final route in before)
      if (now[route.id] case final latest?)
        identical(latest, became[route.id]) ? route : latest
      else if (!became.containsKey(route.id))
        route,
  ];
}

/// [route]를 [after]번째 장소 바로 다음에 넣은 하루. 뒤 일정은 그 시각까지 닿지 못할 때만
/// 닿는 시각으로 밀리며, 자정을 넘기지는 않는다.
List<SavedRoute> insertVisit(
  List<DayPlanItem> plan,
  SavedRoute route,
  int after, {
  TripChoices choices = const {},
}) {
  final visits = [for (final item in plan) item.route]
    ..insert(after + 1, route);
  var point = plan[after].point;
  var leaving = plan[after].departure;
  for (var i = after + 1; i < visits.length; i++) {
    final visit = visits[i];
    final spot = i > after + 1 ? plan[i - 1].spot : null;
    final next = _pointOf(visit, spot);
    final travel = point == null || next == null
        ? 0
        : chosenTrip(point, next, choices).minutes;
    final earliest = leaving.add(Duration(minutes: travel));
    final at = visit.savedAt;
    final endOfDay = DateTime(at.year, at.month, at.day, 23, 59);
    // 다음 날로 넘기면 이 날의 일정에서 사라진다
    final arrival = !earliest.isAfter(at)
        ? at
        : earliest.isAfter(endOfDay)
            ? endOfDay
            : earliest;
    visits[i] = visit.copyWith(savedAt: arrival);
    final stay = i > after + 1
        ? plan[i - 1].stayMinutes
        : visit.stayMinutes ?? _defaultStayMinutes;
    leaving = arrival.add(Duration(minutes: stay));
    point = next ?? point;
  }
  return visits;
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
