import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jejuflow/core/models/saved_route.dart';
import 'package:jejuflow/core/utils/route_utils.dart';
import 'package:jejuflow/providers/app_providers.dart';

/// 저장소 없이 일정만 들고 있는다.
class MemoryRoutes extends SavedRoutesNotifier {
  MemoryRoutes(this.routes);

  final List<SavedRoute> routes;

  @override
  Future<List<SavedRoute>> build() async => routes;

  void _set(Iterable<SavedRoute> next) => state = AsyncData(next.toList());

  @override
  Future<void> add(SavedRoute route) async =>
      _set([route, ...state.requireValue]);

  @override
  Future<void> remove(String id) async =>
      _set(state.requireValue.where((route) => route.id != id));

  @override
  Future<void> restore(List<SavedRoute> routes) async => _set(routes);

  @override
  Future<void> reorderVisitsOfDay(List<String> orderedIds) async =>
      _set(reorderVisits(state.requireValue, orderedIds));

  @override
  Future<void> setStay(String id, int minutes) async => _set([
        for (final route in state.requireValue)
          route.id == id ? route.copyWith(stayMinutes: minutes) : route,
      ]);

  @override
  Future<void> reschedule(String id, DateTime scheduledAt) async => _set([
        for (final route in state.requireValue)
          route.id == id ? route.copyWith(savedAt: scheduledAt) : route,
      ]);
}
