/// 기상청 단기예보의 발표 시각과 예보 시각은 모두 한국 시간이다.
/// 해외에서 여행을 준비하는 기기에서도 같은 값을 쓰도록 기기 시간대 대신 UTC+9로 계산한다.
DateTime kstNow([DateTime? now]) =>
    (now ?? DateTime.now()).toUtc().add(const Duration(hours: 9));

/// [kst]에 조회할 수 있는 가장 최근 발표 시각. 발표 자료는 정시에서 약 10분 뒤에 올라온다.
Map<String, String> kmaBaseDateTime(DateTime kst) {
  const baseHours = [23, 20, 17, 14, 11, 8, 5, 2];
  final ref = kst.subtract(const Duration(minutes: 10));
  for (final hour in baseHours) {
    if (ref.hour >= hour) return _slot(ref, hour);
  }
  return _slot(ref.subtract(const Duration(days: 1)), 23);
}

Map<String, String> _slot(DateTime day, int hour) => {
      'date': '${day.year}${_two(day.month)}${_two(day.day)}',
      'time': '${_two(hour)}00',
    };

/// [kst]에 해당하는 예보를 항목 코드(PTY·SKY·WSD·TMP…)별 값으로 돌려준다.
///
/// 발표에는 발표 시각 다음 정시부터 들어 있다. 14시 발표에는 14시 예보가 없으므로,
/// 현재 시각의 예보가 없으면 그 뒤의 가장 이른 예보를 쓴다. 현재 이후의 예보가 하나도
/// 없으면 기본값으로 채우지 않고 [FormatException]을 던진다.
Map<String, String> forecastAt(List<dynamic> items, DateTime kst) {
  final now =
      '${kst.year}${_two(kst.month)}${_two(kst.day)}${_two(kst.hour)}00';
  final slots = <String, Map<String, String>>{};
  for (final item in items.whereType<Map<dynamic, dynamic>>()) {
    final slot = '${item['fcstDate']}${item['fcstTime']}';
    if (slot.length != now.length || slot.compareTo(now) < 0) continue;
    (slots[slot] ??= {})['${item['category']}'] = '${item['fcstValue']}';
  }
  if (slots.isEmpty) {
    throw const FormatException('No forecast for the current hour');
  }
  return slots[slots.keys.reduce((a, b) => a.compareTo(b) <= 0 ? a : b)]!;
}

String _two(int value) => value.toString().padLeft(2, '0');
