import 'place_kind.dart';

class TourPlace {
  final String contentId;
  final String contentTypeId;
  final String title;
  final String addr;
  final String tel;
  final String imageUrl;
  final String thumbUrl;
  final double? lat;
  final double? lng;
  final String cat1;
  final String cat2;
  final String cat3;

  const TourPlace({
    required this.contentId,
    required this.contentTypeId,
    required this.title,
    required this.addr,
    required this.tel,
    required this.imageUrl,
    required this.thumbUrl,
    this.lat,
    this.lng,
    this.cat1 = '',
    this.cat2 = '',
    this.cat3 = '',
  });

  bool get hasImage => imageUrl.isNotEmpty;
  String get displayImage => thumbUrl.isNotEmpty ? thumbUrl : imageUrl;

  /// TourAPI does not expose cafes as a separate content type. Korean data
  /// provides a cafe category code, while translated services can require a
  /// small title/category heuristic instead.
  bool get looksLikeCafe {
    if (cat3 == 'A05020900') return true;

    final searchable = [title, addr, cat1, cat2, cat3].join(' ').toLowerCase();
    return const [
      'cafe',
      'café',
      'coffee',
      'tea house',
      'bakery',
      'dessert',
      'brunch',
      'roaster',
      'cake',
      '카페',
      '커피',
      '베이커리',
      '디저트',
      '다방',
      '찻집',
      'カフェ',
      'コーヒー',
      '咖啡',
      '甜品',
    ].any(searchable.contains);
  }

  /// 장소의 종류. 분류 코드를 먼저 보고, 없으면 이름으로 짐작한다.
  PlaceKind get kind =>
      PlaceKind.fromTourCategory(cat3) ?? PlaceKind.guess(title);

  /// 비가 와도 둘러볼 수 있는 관광지인지. TourAPI에는 실내 여부가 없어 이름으로 가린다.
  bool get looksIndoor {
    final name = title.toLowerCase();
    return const [
      '박물관',
      '미술관',
      '전시',
      '기념관',
      '뮤지엄',
      '갤러리',
      '아쿠아',
      '동굴',
      '실내',
      'museum',
      'gallery',
      'aquarium',
      'aqua',
      'cave',
      'lava tube',
      'exhibition',
      '博物館',
      '美術館',
      '水族館',
      '洞窟',
      '博物馆',
      '美术馆',
      '水族馆',
      '洞穴',
    ].any(name.contains);
  }

  factory TourPlace.fromApi(Map<String, dynamic> m) {
    final thumb = _httpsImageUrl(m['firstimage2']?.toString() ?? '');
    final orig = _httpsImageUrl(m['firstimage']?.toString() ?? '');
    return TourPlace(
      contentId: m['contentid']?.toString() ?? '',
      contentTypeId: m['contenttypeid']?.toString() ?? '',
      title: m['title']?.toString() ?? '',
      addr: m['addr1']?.toString() ?? '',
      tel: m['tel']?.toString() ?? '',
      imageUrl: orig,
      thumbUrl: thumb.isNotEmpty ? thumb : orig,
      lat: double.tryParse(m['mapy']?.toString() ?? ''),
      lng: double.tryParse(m['mapx']?.toString() ?? ''),
      cat1: m['cat1']?.toString() ?? '',
      cat2: m['cat2']?.toString() ?? '',
      cat3: m['cat3']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'contentId': contentId,
        'contentTypeId': contentTypeId,
        'title': title,
        'addr': addr,
        'tel': tel,
        'imageUrl': imageUrl,
        'thumbUrl': thumbUrl,
        'lat': lat,
        'lng': lng,
        'cat1': cat1,
        'cat2': cat2,
        'cat3': cat3,
      };

  factory TourPlace.fromCached(Map<String, dynamic> m) => TourPlace(
        contentId: m['contentId'],
        contentTypeId: m['contentTypeId'],
        title: m['title'],
        addr: m['addr'],
        tel: m['tel'],
        imageUrl: _httpsImageUrl(m['imageUrl']?.toString() ?? ''),
        thumbUrl: _httpsImageUrl(m['thumbUrl']?.toString() ?? ''),
        lat: m['lat'] != null ? (m['lat'] as num).toDouble() : null,
        lng: m['lng'] != null ? (m['lng'] as num).toDouble() : null,
        cat1: m['cat1']?.toString() ?? '',
        cat2: m['cat2']?.toString() ?? '',
        cat3: m['cat3']?.toString() ?? '',
      );
}

enum PlaceType { tourist, restaurant, cafe }

String _httpsImageUrl(String url) {
  if (url.startsWith('http://tong.visitkorea.or.kr/')) {
    return url.replaceFirst('http://', 'https://');
  }
  return url;
}
