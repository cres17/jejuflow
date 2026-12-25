/// 장소의 종류. 같은 종류만 줄줄이 권하지 않고, 해가 진 뒤나 문 닫을 무렵에 갈 만한지 가리는 데 쓴다.
enum PlaceKind {
  beach,
  coast,
  forest,
  peak,
  water,
  garden,
  cave,
  museum,
  themePark,
  history,
  market,
  restaurant,
  cafe,
  other;

  bool get isMeal => this == restaurant || this == cafe;

  /// 어두워지면 볼 것이 없는 곳. 시장과 음식점은 밤에도 갈 만하다.
  bool get needsDaylight => switch (this) {
        market || restaurant || cafe => false,
        _ => true,
      };

  /// 바다 너머로 지는 해를 볼 만한 곳
  bool get seesSunset => this == beach || this == coast || this == peak;

  /// 운영 시간을 모를 때 보통 문을 여는 시각과 닫는 시각. 늘 열려 있는 곳은 null이다.
  (int, int)? get usualHours => switch (this) {
        garden || cave || museum || themePark => (9, 18),
        restaurant => (10, 21),
        cafe => (9, 21),
        _ => null,
      };

  /// TourAPI의 소분류 코드로 가린다. 모르는 코드면 null이다.
  static PlaceKind? fromTourCategory(String cat3) {
    for (final (prefix, kind) in _tourCategories) {
      if (cat3.startsWith(prefix)) return kind;
    }
    return null;
  }

  /// 태그와 이름으로 짐작한다.
  static PlaceKind guess(String name, {Iterable<String> tags = const []}) {
    final lowered = {for (final tag in tags) tag.toLowerCase()};
    if (lowered.contains('restaurant')) return restaurant;
    if (lowered.contains('cafe')) return cafe;
    final text = [name.toLowerCase(), ...lowered].join(' ');
    for (final (kind, pattern) in _patterns) {
      if (pattern.hasMatch(text)) return kind;
    }
    final korean = name.trim();
    if (RegExp(r'[봉악산]$').hasMatch(korean)) return peak;
    if (korean.endsWith('굴')) return cave;
    if (korean.endsWith('사') || korean.endsWith('암')) return history;
    return other;
  }
}

const _tourCategories = [
  ('A01010400', PlaceKind.peak),
  ('A01010500', PlaceKind.forest),
  ('A01010600', PlaceKind.forest),
  ('A01010700', PlaceKind.garden),
  ('A01010800', PlaceKind.water),
  ('A01010900', PlaceKind.water),
  ('A01011100', PlaceKind.coast),
  ('A01011200', PlaceKind.beach),
  ('A01011300', PlaceKind.coast),
  ('A01011400', PlaceKind.coast),
  ('A01011600', PlaceKind.coast),
  ('A01011700', PlaceKind.water),
  ('A01011900', PlaceKind.cave),
  ('A0201', PlaceKind.history),
  ('A02020600', PlaceKind.themePark),
  ('A02020700', PlaceKind.garden),
  ('A0203', PlaceKind.themePark),
  ('A0206', PlaceKind.museum),
  ('A0401', PlaceKind.market),
  ('A05020900', PlaceKind.cafe),
  ('A0502', PlaceKind.restaurant),
];

/// 영어는 낱말이 통째로 맞아야 한다. 'Island'의 'land'나 'Airport'의 'port'에 걸리지 않는다.
final _patterns = [
  for (final (kind, words) in _keywords)
    (
      kind,
      RegExp(words
          .map((word) =>
              RegExp(r'^[a-z ]+$').hasMatch(word) ? '\\b$word(?:s|es)?\\b' : word)
          .join('|')),
    ),
];

/// 앞에 있는 것이 이긴다. '해녀박물관'은 바다가 아니라 박물관이다.
const _keywords = [
  (PlaceKind.museum, [
    '박물관', '미술관', '전시', '기념관', '뮤지엄', '갤러리', 'museum', 'gallery', //
    'exhibition', 'memorial', '博物', '美術', '美术', '記念館', '纪念馆',
  ]),
  (PlaceKind.themePark, [
    '아쿠아', '테마파크', '랜드', '월드', '체험', 'aqua', 'aquarium', //
    'theme park', 'eco land', 'ecoland', 'train', '水族', 'テーマパーク', '主题公园',
  ]),
  (PlaceKind.market, ['시장', '오일장', 'market', '市場', '市场']),
  (PlaceKind.beach, [
    '해수욕장', '해변', 'beach', 'ビーチ', '海水浴', '海滩', '海边', //
  ]),
  (PlaceKind.water, [
    '폭포', '계곡', 'waterfall', 'falls', 'valley', '滝', '瀑布', '溪谷', //
  ]),
  (PlaceKind.forest, [
    '숲', '휴양림', '곶자왈', '올레', '둘레길', 'forest', 'trail', 'olle', '森', //
    '树林', '森林',
  ]),
  (PlaceKind.garden, [
    '수목원', '식물원', '정원', '공원', 'garden', 'arboretum', 'botanical', //
    '植物園', '植物园', '庭園', '花园',
  ]),
  (PlaceKind.cave, ['동굴', '만장굴', 'cave', 'lava tube', '洞窟', '洞穴']),
  (PlaceKind.peak, [
    '오름', '일출봉', '분화구', '산굼부리', '한라산', 'peak', 'crater', 'oreum', //
    'volcanic', '火口', '山峰', '岳',
  ]),
  (PlaceKind.history, [
    '향교', '읍성', '목관아', '유적', '민속', '사찰', 'temple', 'fortress', //
    'folk', 'village', '寺', '民俗',
  ]),
  (PlaceKind.coast, [
    '해안', '포구', '등대', '주상절리', '섭지코지', '용두암', 'coast', 'port', //
    'lighthouse', 'cliff', 'rock', '海岸', '灯台', '灯塔',
  ]),
];
