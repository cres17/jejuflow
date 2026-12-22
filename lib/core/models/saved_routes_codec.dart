import 'dart:convert';

import 'saved_route.dart';

/// 읽지 못한 항목은 버리지 않고 원문으로 돌려준다. 호출하는 쪽이 따로 보관한다.
typedef StoredRoutes = ({List<SavedRoute> routes, List<String> unreadable});

String encodeSavedRoutes(List<SavedRoute> routes) =>
    '[${routes.map((route) => route.toJson()).join(',')}]';

/// 저장된 일정을 읽는다. 이전 버전은 항목을 `||`로 이어 붙여 저장했으므로 그 형식도 읽는다.
/// 한 항목이 깨져 있어도 나머지 일정은 살린다.
StoredRoutes decodeSavedRoutes(String? raw) {
  final text = raw?.trim() ?? '';
  final routes = <SavedRoute>[];
  final unreadable = <String>[];
  if (text.isEmpty) return (routes: routes, unreadable: unreadable);

  List<String> entries;
  if (text.startsWith('[')) {
    try {
      entries = (jsonDecode(text) as List).map(jsonEncode).toList();
    } on FormatException {
      return (routes: routes, unreadable: [text]);
    }
  } else {
    // 장소 이름에 `||`가 들어 있을 수 있어 객체 경계에서만 나눈다.
    entries = text.split(RegExp(r'(?<=\})\|\|(?=\{)'));
  }
  for (final entry in entries) {
    try {
      routes.add(SavedRoute.fromJson(entry));
    } catch (_) {
      unreadable.add(entry);
    }
  }
  return (routes: routes, unreadable: unreadable);
}
