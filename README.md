<p align="center">
  <img src="assets/branding/jejuflow-logo.png" alt="JEJUFLOW 로고" width="140">
</p>

<h1 align="center">JEJUFLOW</h1>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?style=flat&amp;logoColor=white&amp;logo=flutter" alt="Flutter" height="20">
  <img src="https://img.shields.io/badge/Riverpod-0553B1?style=flat&amp;logoColor=white" alt="Riverpod" height="20">
  <img src="https://img.shields.io/badge/Dio-0175C2?style=flat&amp;logoColor=white" alt="Dio" height="20">
  <br>
  <img src="https://img.shields.io/badge/Hive-C27C0E?style=flat&amp;logoColor=white" alt="Hive" height="20">
  <img src="https://img.shields.io/badge/Kakao%20Maps-FFCD00?style=flat&amp;logoColor=black&amp;logo=kakao" alt="Kakao Maps" height="20">
  <img src="https://img.shields.io/badge/%EA%B8%B0%EC%83%81%EC%B2%AD%20API-2B6CB0?style=flat&amp;logoColor=white" alt="기상청 API" height="20">
  <br>
  <img src="https://img.shields.io/badge/TAGO-1F7A5C?style=flat&amp;logoColor=white" alt="TAGO" height="20">
  <img src="https://img.shields.io/badge/TourAPI-1F6F8B?style=flat&amp;logoColor=white" alt="TourAPI" height="20">
  <img src="https://img.shields.io/badge/Android-3DDC84?style=flat&amp;logoColor=black&amp;logo=android" alt="Android" height="20">
</p>

제주의 날씨와 현재 위치를 바탕으로 갈 곳을 고르고, 날짜별 여행 일정에 담는 Flutter 앱입니다. 도착할 때의 날씨와 한라산을 돌아가는 거리까지 보고 하루 동선을 제안합니다. 관광지·음식점·카페를 탐색하면서 버스 도착 정보를 확인하고 카카오맵 길찾기로 이동할 수 있습니다. 한국어, 영어, 일본어, 중국어를 지원합니다.

## 화면

<div align="center">

| Now | Move | Routes | Settings |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home.png" alt="장소 추천" width="190"> | <img src="docs/screenshots/explore.png" alt="장소 탐색" width="190"> | <img src="docs/screenshots/itinerary.png" alt="여행 일정" width="190"> | <img src="docs/screenshots/settings.png" alt="설정" width="190"> |

</div>

API 키 없이 실행한 웹 빌드입니다. 장소는 앱에 내장된 기본값이며, 일정에는 탐색 화면에서 선택한 세 장소를 담았습니다.

## 구조

<p align="center">
  <img src="docs/assets/readme/architecture.svg" alt="JEJUFLOW 구성" width="1120">
</p>

화면은 Riverpod Provider를 구독하고, Service가 공공 API와 Hive 캐시를 다룹니다. 모바일은 공공 API에 직접 요청합니다. Web에서는 CORS 처리를 위해 `JEJUFLOW_API_PROXY`로 지정한 프록시를 사용합니다.

`lib/features/`에 네 탭의 화면이 있고, `lib/providers/app_providers.dart`에 상태와 비동기 조회를 모았습니다. 통신·캐시·알림은 `lib/core/services/`, 날씨·거리·시간 계산은 `lib/core/utils/`에 있습니다.

## 장소 추천


앱을 열면 위치 권한과 좌표를 확인합니다. 권한을 받지 못하거나, 10초 안에 좌표가 오지 않거나, 아직 제주 밖이면 제주버스터미널에서 출발하는 것으로 보고 화면에 그렇게 적습니다.

갈 곳은 이동 시간이 짧은 순서로 고르되, 도착할 때 비나 강풍을 만나는 야외는 이동 90분만큼 뒤로 미룹니다. 그래서 지금 있는 곳에 비가 와도 산 너머가 맑으면 그쪽 야외가 먼저 나옵니다. 도착할 때 문을 닫는 곳은 빼고, 관광지 둘에 음식점이나 카페 하나를 섞습니다. 새로 고치면 비슷한 곳의 순서가 바뀝니다.

날씨는 기상청 제주·성산·서귀포·고산 관측 지점의 시간별 단기예보로 나눠 봅니다. 장소마다 한라산을 돌아가는 거리로 가장 가까운 지점의 예보를 씁니다. 발표·예보 시각은 기기 시간대가 아니라 한국 시간으로 계산하고, 예보가 없는 날은 날씨를 반영하지 않습니다.

<div align="center">

| 예보 | 분류 | 야외 장소 |
|:---:|:---:|:---:|
| 강수 있음 + 풍속 14m/s 이상 | `storm` | 뒤로 미룸 |
| 강수 있음 | `rain` | 뒤로 미룸 |
| 강수 없음 + 풍속 14m/s 이상 | `windy` | 뒤로 미룸 |
| 강수 없음 + 흐림 | `cloudy` | 그대로 |
| 나머지 | `clear` | 그대로 |

</div>

TourAPI 후보를 우선 사용하고 응답이 비어 있으면 내장 장소로 채웁니다. 음식점과 카페는 실내, 관광지는 박물관·미술관·동굴처럼 이름으로 알 수 있는 곳만 실내로 분류합니다. 이미 일정에 넣었거나 넘긴 장소는 빼고 최대 20장의 카드를 구성합니다.

카드를 위로 80px 이상 밀면 일정 추가 대화상자가 열리고, 추가하면 여정에 저장됩니다. 아래로 밀면 해당 장소를 넘깁니다. 기준에 못 미친 드래그는 원래 자리로 돌아갑니다.

## 조회와 캐시


API를 호출하기 전에 Hive에서 유효한 캐시를 찾습니다. 새 응답에는 데이터와 저장 시각을 함께 기록합니다. 호출이 실패하면 만료 캐시를 사용하고, 그것도 없으면 장소는 내장값을 반환합니다. 날씨는 내장값을 실제 예보처럼 보여 주지 않고 "날씨 정보 없음"으로 표시합니다.

<div align="center">

| 데이터 | 캐시 유효 시간 |
|:---:|:---:|
| 버스 도착 | 1분 |
| 날씨 | 다음 단기예보 발표까지 (3시간마다) |
| 버스 노선 | 1일 |
| 장소 목록·상세 | 30일 |

</div>

버스 정보는 TAGO, 장소 정보는 TourAPI에서 가져옵니다. Tour DataLab은 관련 장소와 혼잡도 보조 지표에 사용합니다. 지도 표시는 Kakao Maps JS SDK를 쓰고, 길찾기는 카카오맵 앱 또는 웹으로 연결합니다.

## 일정과 알림


일정은 Hive의 `routes` 박스에 JSON 배열로 저장하며, 이전 버전의 `||` 구분 형식도 읽습니다. 읽지 못한 항목은 `saved_routes_unreadable`에 원문을 남깁니다. 편집 모드에서 순서를 바꾸면 그날의 방문 시각은 두고 장소만 자리를 바꿉니다. 체류 시간은 장소 태그에 따라 55~110분을 배정합니다. 시각을 정하지 않은 일정은 아침 9시부터 차례로 도는 것으로 봅니다.

### 이동 시간과 동선

도로 거리는 한라산 정상에서 11km 안쪽을 돌아가는 가장 짧은 길에 굽은 길 비율 1.14를 곱해 어림합니다. 두 값은 터미널·공항에서 협재, 서귀포, 오설록 등 일곱 구간의 실제 도로 거리에 맞췄습니다. 이 구간에서 평균 오차는 4%이고, 직선거리로 재면 21%입니다.

이동 시간은 걷기(시속 4.5km)와 버스(시속 30km에 걷고 기다리는 20분) 중 빠른 쪽입니다. 실제 배차와 환승은 반영하지 않습니다.

#### 맑은 길

여정 화면 위쪽의 제주 지도에서 귤이 그날의 동선을 따라 걷습니다. 해를 끌면 그 시각에 있을 자리와 네 지역의 날씨가 함께 바뀌고, 재생하면 하루를 이어 봅니다. 해가 지나는 길은 그 시각에 있을 곳의 날씨로 칠합니다. 맑거나 흐리면 주황, 비나 강풍이면 파랑, 예보가 없으면 회색입니다. 길은 한라산을 돌아가며, 추천에 쓰는 거리와 같은 식으로 그립니다. 기기에서 움직임을 줄이도록 설정했으면 그림이 멈춰 있고 재생 버튼은 다음 장소로 건너뜁니다.

여정 화면은 하루 일정의 순서만 바꿔 보고 더 나은 순서를 제안합니다. 이동 시간에, 비를 맞는 야외 한 곳마다 90분과 문 닫은 뒤 도착하는 곳마다 120분을 더해 비교합니다. 10분 넘게 나아질 때만 제안하고, 방문 시각은 바꾸지 않습니다. 이미 지난 일정과 시각을 정해 둔 음식점·카페는 옮기지 않습니다. 일곱 곳까지는 모든 순서를 비교하고, 그보다 많으면 한 곳씩 옮겨 보며 찾습니다. 두 장소 사이에 이동을 30분 넘게 늘리지 않고 들를 만한 곳도 함께 보여 줍니다.

알림을 켜면 `Asia/Seoul` 기준으로 일정 출발 30분 전 알림을 예약합니다. 시간을 바꾸거나 일정을 삭제하면 기존 알림을 취소하고 다시 예약합니다.

## 기술별 역할

<div align="center">

| 기술 | 용도 | 위치 |
|:---:|:---:|:---:|
| Flutter · Dart | Android와 Web을 한 코드로 빌드. 하단 탭은 `PageView`로 구성해 스와이프로 이동하고 `tabIndexProvider`와 동기화. 언어를 바꾸면 문구 · 글꼴 · TourAPI 요청 언어가 함께 바뀌고, 장소 사진에서 `palette_generator`로 대표 색을 뽑아 상세 카드에 사용 | `lib/features/` |
| Riverpod | 탭 · 필터 · 언어는 `StateProvider`, 날씨 · 장소 · 버스 조회는 `FutureProvider`, 저장 일정은 `AsyncNotifierProvider`(`SavedRoutesNotifier`) | `lib/providers/app_providers.dart` |
| Dio · Service 계층 | `WeatherService`, `TransitService`, `TourService`가 공공 API를 호출 | `lib/core/services/` |
| Hive | 응답 캐시(`cache` 박스)와 저장 일정(`routes` 박스), 언어 · 알림 설정을 기기 로컬에 저장 | `core/services/cache_service.dart` |
| 기상청 단기예보 API | 권역 좌표의 하늘 상태 · 강수 형태 · 풍속 · 기온 | `WeatherService` |
| TAGO 버스 API | 정류장별 도착 예정(`ArvlInfoInqireService`)과 노선(`BusRouteInfoInqireService`). 정류장 ID가 있는 장소의 상세 화면에 표시 | `TransitService` |
| TourAPI · Tour DataLab | `KorService2`로 관광지 · 음식점 · 카페 목록, 이미지(`detailImage2`), 소개 · 운영시간(`detailIntro2`). `DataLabService1`로 관련 장소와 혼잡도 보조 지표. 음식점과 카페가 같은 콘텐츠 타입이라 카테고리 코드 `A05020900`으로 카페를 구분 | `TourService` |
| Geolocator | 현재 위치로 권역 판정 | `lib/core/utils/location_utils.dart` |
| Kakao Maps · WebView · url_launcher | 지도는 Kakao Maps JS SDK(모바일 `webview_flutter`, Web `web/kakao_map.js`), 길찾기는 `kakaomap://` 딥링크나 웹으로 연결 | `shared/widgets/kakao_map_view_*.dart` |

</div>

### 화면 표현과 알림

장소 사진은 cached_network_image로 표시하고 palette_generator가 뽑은 대표색을 상세 카드에 사용합니다. google_fonts와 Flutter 다국어 설정은 언어별 표시를 담당합니다. flutter_local_notifications와 timezone은 일정 알림에 사용합니다. 일정 저장과 API 캐시를 모두 Hive에 두지만 서로 다른 박스로 관리합니다.

## 실행

`.env.example`을 복사하고 키를 입력합니다.

<div align="center">

| 키 | 발급 서비스 |
|:---:|:---:|
| `JEJUFLOW_WEATHER_API_KEY` | 기상청 단기예보 |
| `JEJUFLOW_TAGO_API_KEY` | 국토교통부 TAGO |
| `JEJUFLOW_TOUR_API_KEY` | 한국관광공사 TourAPI |
| `JEJUFLOW_KAKAOMAP_KEY` | Kakao Developers JavaScript |

</div>

```bash
cp .env.example .env
flutter pub get
flutter run --dart-define-from-file=.env
```

웹 실행에는 별도 프록시가 필요합니다.

```bash
flutter run -d chrome --dart-define-from-file=.env \
  --dart-define=JEJUFLOW_API_PROXY=http://127.0.0.1:8787/
```

```bash
flutter analyze
flutter test
```

기존 `WEATHER_API_KEY`, `TAGO_API_KEY`, `TOUR_API_KEY`, `KAKAO_MAP_KEY`와 Expo 시절 키 이름도 계속 지원합니다. `JEJUFLOW_` 이름이 우선하며 `.env`를 런타임에 읽지 않고 `--dart-define-from-file`로 전달합니다.

## CI/CD

Flutter 3.44.6과 JDK 17을 사용합니다. PR 및 main 푸시의 **App CI**는 잠금 파일 기반 의존성 설치, 정적 분석, 테스트, 새/기존 API 키 호환성, Web release·Android debug APK·서명 없는 release AAB 빌드를 검사합니다. CI 산출물은 Actions에서 7일 동안 내려받을 수 있습니다. API 키 없는 빌드는 기본 데이터로 실행되며, 서명 없는 AAB는 배포용이 아닙니다.

**Signed Android release**는 main에서 수동 실행하며, 기존에 배포한 값보다 큰 `build_number`를 입력합니다. `release` Environment에 다음 Secrets를 등록해야 합니다.

- `ANDROID_KEYSTORE_BASE64`: 기존 앱 배포 키스토어의 Base64 값
- `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`
- `JEJUFLOW_WEATHER_API_KEY`, `JEJUFLOW_TAGO_API_KEY`, `JEJUFLOW_TOUR_API_KEY`, `JEJUFLOW_KAKAOMAP_KEY`

필수 설정이 없으면 릴리스 빌드는 실패하며 임의의 debug 서명으로 대체하지 않습니다. 서명된 APK/AAB는 Actions 산출물로 제공하고, Google Play 업로드는 별도 진행합니다. 앱에 포함되는 API 키는 추출할 수 있으므로 발급처에서 앱·도메인 제한과 사용량 제한을 설정해야 합니다. CI에는 실제 키를 전달하지 않습니다.
