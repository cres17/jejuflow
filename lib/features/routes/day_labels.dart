import '../../core/utils/journey.dart';
import '../../providers/app_providers.dart';
import '../../shared/trip_labels.dart';

/// 일정 화면에서 쓰는 글.

String _pick(AppLanguage lang, String ko, String en, String ja, String zh) =>
    switch (lang) {
      AppLanguage.ko => ko,
      AppLanguage.en => en,
      AppLanguage.ja => ja,
      AppLanguage.zh => zh,
    };

const _weekdays = {
  AppLanguage.ko: ['월', '화', '수', '목', '금', '토', '일'],
  AppLanguage.en: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
  AppLanguage.ja: ['月', '火', '水', '木', '金', '土', '日'],
  AppLanguage.zh: ['一', '二', '三', '四', '五', '六', '日'],
};

/// 예: '12/23 (수)'
String dateLabel(AppLanguage lang, DateTime day) =>
    '${day.month}/${day.day} (${_weekdays[lang]![day.weekday - 1]})';

/// 예: '오늘 4곳'
String dayCountLabel(AppLanguage lang, DateTime day, int count) {
  final now = DateTime.now();
  final days = DateTime(day.year, day.month, day.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inHours;
  final near = switch ((days / 24).round()) {
    0 => _pick(lang, '오늘 ', 'Today, ', '今日 ', '今天 '),
    1 => _pick(lang, '내일 ', 'Tomorrow, ', '明日 ', '明天 '),
    _ => '',
  };
  return '$near${placeCountLabel(lang, count)}';
}

String placeCountLabel(AppLanguage lang, int count) => _pick(lang, '$count곳',
    '$count stop${count == 1 ? '' : 's'}', '$countか所', '$count处');

/// 예: '4곳, 이동 6시간 12분'
String daySummaryLabel(AppLanguage lang, int count, int travelMinutes) {
  final time = durationLabel(lang, travelMinutes);
  final places = placeCountLabel(lang, count);
  return _pick(lang, '$places, 이동 $time', '$places, $time travel',
      '$places、移動$time', '$places，路程$time');
}

String addDayLabel(AppLanguage lang) =>
    _pick(lang, '날짜 추가', 'Add a day', '日付を追加', '添加日期');

String addPlaceLabel(AppLanguage lang) =>
    _pick(lang, '장소 추가', 'Add place', '場所を追加', '添加地点');

String mapLabel(AppLanguage lang) =>
    _pick(lang, '하루 동선 지도', 'Map of the day', '一日のルート地図', '一日路线图');

String fitMapLabel(AppLanguage lang) =>
    _pick(lang, '동선 전체 보기', 'Show the whole route', 'ルート全体を表示', '显示完整路线');

String zoomInLabel(AppLanguage lang) =>
    _pick(lang, '지도 확대', 'Zoom in', '地図を拡大', '放大地图');

String zoomOutLabel(AppLanguage lang) =>
    _pick(lang, '지도 축소', 'Zoom out', '地図を縮小', '缩小地图');

String closeLabel(AppLanguage lang) =>
    _pick(lang, '닫기', 'Close', '閉じる', '关闭');

String backLabel(AppLanguage lang) =>
    _pick(lang, '뒤로', 'Back', '戻る', '返回');

// ── 하루 보기 ──

String viewDayLabel(AppLanguage lang) =>
    _pick(lang, '하루 보기', 'Play day', '一日を見る', '看一天');

String playLabel(AppLanguage lang) =>
    _pick(lang, '하루 따라가 보기', 'Play the day', '一日をたどる', '播放一天的行程');

String pauseLabel(AppLanguage lang) =>
    _pick(lang, '멈추기', 'Pause', '止める', '暂停');

String dayTimeLabel(AppLanguage lang) =>
    _pick(lang, '시각', 'Time of day', '時刻', '时间');

String beforeFirstLabel(AppLanguage lang) => _pick(
    lang, '첫 일정 전', 'Before the first stop', '最初の予定の前', '第一站之前');

String movingLabel(AppLanguage lang, JourneyMove move, String? line) =>
    switch (move) {
      JourneyMove.walking =>
        _pick(lang, '걸어서 이동 중', 'Walking', '徒歩で移動中', '步行中'),
      JourneyMove.waiting => line == null
          ? _pick(lang, '버스 기다리는 중', 'Waiting for the bus', 'バスを待っています', '等公交中')
          : _pick(lang, '$line번 버스 기다리는 중', 'Waiting for bus $line',
              '$line番バスを待っています', '等$line路公交中'),
      JourneyMove.riding => line == null
          ? _pick(lang, '버스로 이동 중', 'On the bus', 'バスで移動中', '乘公交中')
          : _pick(lang, '$line번 버스로 이동 중', 'On bus $line', '$line番バスで移動中',
              '乘$line路公交中'),
    };

// ── 순서 변경 ──

String reorderLabel(AppLanguage lang) =>
    _pick(lang, '순서 변경', 'Better order', '順番を変更', '调整顺序');

String dismissReorderLabel(AppLanguage lang) => _pick(lang, '순서 변경 제안 닫기',
    'Dismiss the suggested order', '順番の提案を閉じる', '关闭顺序建议');

String keepOrderLabel(AppLanguage lang) =>
    _pick(lang, '그대로 두기', 'Keep as is', 'そのまま', '保持不变');

String applyOrderLabel(AppLanguage lang) =>
    _pick(lang, '이 순서로 바꾸기', 'Use this order', 'この順番にする', '使用此顺序');

String nowLabel(AppLanguage lang) =>
    _pick(lang, '지금', 'Now', '今', '现在');

String changedLabel(AppLanguage lang) =>
    _pick(lang, '바꾸면', 'Changed', '変更後', '调整后');

String travelTimeLabel(AppLanguage lang) =>
    _pick(lang, '이동 시간', 'Travel time', '移動時間', '路程时间');

String wetStopsLabel(AppLanguage lang) =>
    _pick(lang, '비 맞는 곳', 'Rainy outdoor stops', '雨に当たる場所', '会淋雨的地点');

String darkStopsLabel(AppLanguage lang) =>
    _pick(lang, '해 진 뒤 보는 야외', 'Outdoors after dark', '日没後の屋外', '天黑后的户外');

String darkThenLabel(AppLanguage lang) => _pick(lang, '해가 져서 어두워요',
    'Dark by then', '日が暮れて暗いです', '那时天已黑');

String closedStopsLabel(AppLanguage lang) => _pick(lang, '문 닫은 때 도착',
    'Closed on arrival', '営業時間外に到着', '到达时已关门');

String timesStayNote(AppLanguage lang) => _pick(
    lang,
    '방문 시각은 그대로 두고 장소만 자리를 바꿔요.',
    'Visit times stay the same. Only the places move.',
    '訪問時刻はそのままで、場所だけ入れ替えます。',
    '到访时间不变，只调换地点。');

// ── 시간표 ──

String reorderHandleLabel(AppLanguage lang, String name) => _pick(
    lang, '$name 순서 바꾸기', 'Move $name', '$nameの順番を変更', '调整$name的顺序');

String lateLabel(AppLanguage lang, String clock, int minutes) {
  final time = durationLabel(lang, minutes);
  return _pick(lang, '계획한 $clock보다 $time 늦게 도착해요',
      '$time later than the planned $clock', '予定の$clockより$time遅く着きます',
      '比计划的$clock晚到$time');
}

String closedOnArrivalLabel(AppLanguage lang, String hours) => _pick(
    lang,
    '도착할 때 문을 닫아요 ($hours)',
    'Closed on arrival ($hours)',
    '到着時は営業時間外です ($hours)',
    '到达时已关门 ($hours)');

String badWeatherLabel(AppLanguage lang, String weather) => _pick(
    lang,
    '도착할 때 $weather 예보가 있어요',
    '$weather forecast on arrival',
    '到着時は$weatherの予報です',
    '预计到达时$weather');

String spareTimeLabel(AppLanguage lang, int minutes) {
  final time = durationLabel(lang, minutes);
  return _pick(lang, '여유 $time', '$time free', '空き$time', '空闲$time');
}

String fillGapLabel(AppLanguage lang) =>
    _pick(lang, '들를 곳 넣기', 'Add a stop', '寄り道を追加', '添加一站');

String changeTimeLabel(AppLanguage lang) =>
    _pick(lang, '시각 바꾸기', 'Change time', '時刻を変更', '更改时间');

String stayLabel(AppLanguage lang) =>
    _pick(lang, '머무름', 'Stay', '滞在', '停留');

String shorterStayLabel(AppLanguage lang) => _pick(lang, '머무는 시간 10분 줄이기',
    'Stay 10 min less', '滞在を10分短く', '停留减少10分钟');

String longerStayLabel(AppLanguage lang) => _pick(lang, '머무는 시간 10분 늘리기',
    'Stay 10 min more', '滞在を10分長く', '停留增加10分钟');

String moveDayLabel(AppLanguage lang) =>
    _pick(lang, '다른 날로', 'Other day', '別の日へ', '改到别天');

String placeInfoLabel(AppLanguage lang) =>
    _pick(lang, '장소 정보', 'Details', '場所の情報', '地点信息');

String directionsLabel(AppLanguage lang) =>
    _pick(lang, '길찾기', 'Directions', '経路', '导航');

String removeLabel(AppLanguage lang) =>
    _pick(lang, '빼기', 'Remove', '外す', '移除');

// ── 이동 안내 ──

String openLegLabel(AppLanguage lang, String from, String to) => _pick(
    lang,
    '$from에서 $to까지 가는 방법',
    'How to get from $from to $to',
    '$fromから$toまでの行き方',
    '从$from到$to的走法');

String openInKakaoLabel(AppLanguage lang) => _pick(lang, '카카오맵에서 보기',
    'Open in Kakao Map', 'Kakao Mapで見る', '在 Kakao Map 中查看');

String kakaoUnavailableLabel(AppLanguage lang) => _pick(
    lang,
    '카카오맵을 열 수 없습니다.',
    'Kakao Map could not be opened.',
    'Kakao Mapを開けませんでした。',
    '无法打开 Kakao Map。');

// ── 장소 추가 ──

String emptyDayLabel(AppLanguage lang) =>
    _pick(lang, '비어 있는 날', 'Nothing planned', '予定のない日', '空闲的一天');

String emptyDayHint(AppLanguage lang) => _pick(
    lang,
    '가까운 곳부터 골라 하루를 채워 보세요',
    'Pick a place nearby to start the day',
    '近い場所から選んで一日を埋めましょう',
    '从附近的地点开始安排这一天');

String searchPlaceLabel(AppLanguage lang) =>
    _pick(lang, '장소 검색', 'Search places', '場所を検索', '搜索地点');

String nothingFoundLabel(AppLanguage lang) => _pick(
    lang, '찾는 곳이 없어요', 'No places found', '見つかりませんでした', '没有找到地点');

String loadingPlacesLabel(AppLanguage lang) => _pick(lang, '장소를 불러오고 있어요',
    'Loading places', '場所を読み込んでいます', '正在加载地点');

String allPlacesLabel(AppLanguage lang) =>
    _pick(lang, '전체', 'All', 'すべて', '全部');

String sightsLabel(AppLanguage lang) =>
    _pick(lang, '관광지', 'Sights', '観光地', '景点');

String foodLabel(AppLanguage lang) =>
    _pick(lang, '음식점', 'Food', '飲食店', '餐厅');

String cafeLabel(AppLanguage lang) =>
    _pick(lang, '카페', 'Cafés', 'カフェ', '咖啡厅');

/// 예: '1번 다음, 이동 21분 추가'
String detourLabel(AppLanguage lang, int order, int minutes) {
  final time = durationLabel(lang, minutes);
  return _pick(lang, '$order번 다음, 이동 $time 추가',
      'After stop $order, $time extra', '$order番の次、移動$time追加', '第$order站之后，路程增加$time');
}

String arriveAtLabel(AppLanguage lang, String clock) =>
    _pick(lang, '$clock 도착', 'Arrive $clock', '$clock 到着', '$clock到达');

String closedThenLabel(AppLanguage lang) => _pick(lang, '그 시각에는 문을 닫아요',
    'Closed at that time', 'その時刻は営業時間外です', '那时已关门');

String insertLabel(AppLanguage lang) =>
    _pick(lang, '넣기', 'Add', '入れる', '加入');

// ── 되돌리기 ──

String undoLabel(AppLanguage lang) =>
    _pick(lang, '되돌리기', 'Undo', '元に戻す', '撤销');

String reorderedLabel(AppLanguage lang) => _pick(
    lang, '순서를 바꿨어요', 'Order changed', '順番を変えました', '已调整顺序');

String addedLabel(AppLanguage lang, String name) => _pick(
    lang, '$name 추가했어요', 'Added $name', '$nameを追加しました', '已添加$name');

String removedLabel(AppLanguage lang, String name) =>
    _pick(lang, '$name 뺐어요', 'Removed $name', '$nameを外しました', '已移除$name');

String movedDayLabel(AppLanguage lang, DateTime day) {
  final date = dateLabel(lang, day);
  return _pick(lang, '$date 일정으로 옮겼어요', 'Moved to $date', '$dateに移しました',
      '已移到$date');
}
