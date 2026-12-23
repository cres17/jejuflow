import '../core/models/trip.dart';
import '../providers/app_providers.dart';

/// 예: '1시간 20분'
String durationLabel(AppLanguage lang, int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final (h, m) = switch (lang) {
    AppLanguage.ko => ('시간', '분'),
    AppLanguage.en => ('h', rest == minutes ? ' min' : 'm'),
    AppLanguage.ja => ('時間', '分'),
    AppLanguage.zh => ('小时', '分钟'),
  };
  return [
    if (hours > 0) '$hours$h',
    if (rest > 0 || hours == 0) '$rest$m',
  ].join(' ');
}

/// 예: '640m', '2.4km'
String distanceLabel(double km) => km < 0.95
    ? '${(km * 100).round().clamp(1, 95) * 10}m'
    : '${km.toStringAsFixed(1)}km';

/// 정류장 이름. 괄호 안의 덧붙인 이름과 두 번째 이름은 뺀다.
String stopLabel(AppLanguage lang, String name) {
  final korean = plainStopName(name);
  return lang == AppLanguage.ko
      ? korean
      : localizeKoreanTourText(korean, lang, titleCase: true);
}

/// 표지판과 맞춰 볼 수 있는 한글 이름
String plainStopName(String name) =>
    name.replaceAll(RegExp(r'\(.*?\)'), '').split(',').first.trim();

String busKindLabel(AppLanguage lang, BusKind kind) => switch ((lang, kind)) {
      (AppLanguage.ko, BusKind.express) => '급행버스',
      (AppLanguage.ko, BusKind.trunk) => '간선버스',
      (AppLanguage.ko, BusKind.branch) => '지선버스',
      (AppLanguage.en, BusKind.express) => 'Express bus',
      (AppLanguage.en, BusKind.trunk) => 'Trunk bus',
      (AppLanguage.en, BusKind.branch) => 'Branch bus',
      (AppLanguage.ja, BusKind.express) => '急行バス',
      (AppLanguage.ja, BusKind.trunk) => '幹線バス',
      (AppLanguage.ja, BusKind.branch) => '支線バス',
      (AppLanguage.zh, BusKind.express) => '急行公交',
      (AppLanguage.zh, BusKind.trunk) => '干线公交',
      (AppLanguage.zh, BusKind.branch) => '支线公交',
    };

String headsignLabel(AppLanguage lang, String headsign) {
  final name = stopLabel(lang, headsign);
  return switch (lang) {
    AppLanguage.ko => '$name 방면',
    AppLanguage.en => 'To $name',
    AppLanguage.ja => '$name方面',
    AppLanguage.zh => '开往$name',
  };
}

String boardAtLabel(AppLanguage lang, BusStop stop) {
  final name = stopLabel(lang, stop.name);
  return switch (lang) {
    AppLanguage.ko => '$name 정류장에서 타기',
    AppLanguage.en => 'Board at $name',
    AppLanguage.ja => '$nameで乗車',
    AppLanguage.zh => '在$name上车',
  };
}

String walkLabel(AppLanguage lang, WalkStep step) {
  final time = durationLabel(lang, step.minutes);
  final distance = distanceLabel(step.km);
  return switch (lang) {
    AppLanguage.ko => '걸어서 $time, $distance',
    AppLanguage.en => 'Walk $time, $distance',
    AppLanguage.ja => '徒歩$time、$distance',
    AppLanguage.zh => '步行$time，$distance',
  };
}

String waitLabel(AppLanguage lang, int minutes) => switch (lang) {
      AppLanguage.ko => '기다림 약 $minutes분',
      AppLanguage.en => 'Wait about $minutes min',
      AppLanguage.ja => '待ち時間 約$minutes分',
      AppLanguage.zh => '等车约$minutes分钟',
    };

String rideLabel(AppLanguage lang, BusStep step) {
  final time = durationLabel(lang, step.minutes);
  final stops = step.stopCount;
  return switch (lang) {
    AppLanguage.ko => '$stops개 정류장, $time',
    AppLanguage.en => '$stops stop${stops > 1 ? 's' : ''}, $time',
    AppLanguage.ja => '$stops停留所、$time',
    AppLanguage.zh => '$stops站，$time',
  };
}

String boardLabel(AppLanguage lang, {required bool isTransfer}) =>
    switch (lang) {
      AppLanguage.ko => isTransfer ? '갈아타기' : '타기',
      AppLanguage.en => isTransfer ? 'Change' : 'Board',
      AppLanguage.ja => isTransfer ? '乗り換え' : '乗車',
      AppLanguage.zh => isTransfer ? '换乘' : '上车',
    };

String alightLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '내리기',
      AppLanguage.en => 'Get off',
      AppLanguage.ja => '降車',
      AppLanguage.zh => '下车',
    };

String departLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '출발',
      AppLanguage.en => 'Leave',
      AppLanguage.ja => '出発',
      AppLanguage.zh => '出发',
    };

String arriveLabel(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '도착',
      AppLanguage.en => 'Arrive',
      AppLanguage.ja => '到着',
      AppLanguage.zh => '到达',
    };

/// 여러 방법을 견줄 때 쓰는 한 줄. 예: '환승 1번, 걷기 12분'
String tripTraitLabel(AppLanguage lang, Trip trip) {
  if (trip.onFoot) {
    return switch (lang) {
      AppLanguage.ko => '걸어서',
      AppLanguage.en => 'On foot',
      AppLanguage.ja => '徒歩',
      AppLanguage.zh => '步行',
    };
  }
  final changes = trip.transfers;
  final walk = trip.walkMinutes;
  return switch (lang) {
    AppLanguage.ko => '${changes == 0 ? '환승 없음' : '환승 $changes번'}, 걷기 $walk분',
    AppLanguage.en =>
      '${changes == 0 ? 'Direct' : '$changes change${changes > 1 ? 's' : ''}'}, $walk min walk',
    AppLanguage.ja => '${changes == 0 ? '乗り換えなし' : '乗り換え$changes回'}、徒歩$walk分',
    AppLanguage.zh => '${changes == 0 ? '直达' : '换乘$changes次'}，步行$walk分钟',
  };
}

String tripEstimateNote(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '기다림과 이동 시간은 배차 간격으로 어림한 값이에요. 막차 시각은 카카오맵에서 확인해 주세요.',
      AppLanguage.en =>
        'Waiting and riding times are estimates. Check the last bus in Kakao Map.',
      AppLanguage.ja => '待ち時間と移動時間は目安です。最終バスはKakao Mapでご確認ください。',
      AppLanguage.zh => '等车和乘车时间为估算值。末班车请在 Kakao Map 中确认。',
    };

/// 섬처럼 어떤 버스를 타는지 안내하지 못할 때
String tripUnknownNote(AppLanguage lang) => switch (lang) {
      AppLanguage.ko => '이 구간은 버스 자료가 없어요. 배편과 버스를 카카오맵에서 확인해 주세요.',
      AppLanguage.en =>
        'No bus data for this leg. Check ferries and buses in Kakao Map.',
      AppLanguage.ja => 'この区間のバス情報はありません。船とバスはKakao Mapでご確認ください。',
      AppLanguage.zh => '此路段没有公交数据。船和公交请在 Kakao Map 中查询。',
    };

/// 정류장에 곧 오는 버스. 예: '260번 4분 뒤'
String nextBusLabel(AppLanguage lang, String line, int minutes) =>
    switch (lang) {
      AppLanguage.ko => minutes < 1 ? '$line번 곧 도착' : '$line번 $minutes분 뒤 도착',
      AppLanguage.en =>
        minutes < 1 ? 'Bus $line arriving' : 'Bus $line in $minutes min',
      AppLanguage.ja => minutes < 1 ? '$line番 まもなく到着' : '$line番 $minutes分後に到着',
      AppLanguage.zh => minutes < 1 ? '$line路 即将到站' : '$line路 $minutes分钟后到站',
    };
