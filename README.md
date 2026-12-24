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

> 나 지금 여기 있고, 날씨 이렇고, 다음 버스 언제야. 지금 당장 어디 가면 돼?

이 한 문장에 답하려고 만든 앱입니다. 렌터카 없이 제주를 다니는 사람에게 지금 나서면 갈 만한 곳과 버스로 가는 길을 함께 알려 줍니다. 한국어, 영어, 일본어, 중국어로 쓸 수 있습니다.

2026년 4월부터 한국관광공사 공모전을 보고 혼자 기획하고 만들고 있습니다.

[화면](#화면) · [아키텍처](#아키텍처) · [문제 해결](#문제-해결) · [실행](#실행) · [자세한 설명](docs/how-it-works.md)

## 화면

<p align="center">
  <img src="docs/readme/screens/plan.webp" width="100%" alt="하루 일정. 왼쪽 시간표의 번호와 색이 오른쪽 지도의 경로와 맞고, 구간마다 버스 번호가 나온다">
</p>

<p align="center">
  <img src="docs/readme/screens/sun.webp" width="49%" alt="해를 끌면 그 시각의 날씨로. 오후 1시는 맑은 10도, 오후 5시는 비 오는 7도">
  <img src="docs/readme/screens/indoor.webp" width="49%" alt="맑으면 야외, 비가 오면 실내. 맑을 때는 야외인 용두암을 비 오기 전에 다녀오라고, 비가 올 때는 실내인 아쿠아플라넷 제주를 권한다">
</p>
<p align="center">
  <img src="docs/readme/screens/bus.webp" width="49%" alt="몇 번 버스를 어디서 타는지. 한림고등학교에서 102번을 타고 제주버스터미널에서 내린다">
  <img src="docs/readme/screens/order.webp" width="49%" alt="순서를 바꿔 이동을 4시간 줄임. 8시간 40분이 4시간 38분이 되고, 비 맞는 곳과 해 진 뒤 보는 야외가 없어진다">
</p>
<p align="center">
  <img src="docs/readme/screens/late.webp" width="49%" alt="늦거나 비 맞을 곳을 미리 알림. 계획보다 2시간 늦게 도착하는 곳을 빨간 글씨로 표시한다">
  <img src="docs/readme/screens/player.webp" width="49%" alt="하루를 미리 따라가 보기. 귤이 지도 위를 따라 움직이고 아래에 시간 막대가 있다">
</p>

일정과 날씨는 예시이고, 도착 시각과 버스 번호는 앱이 계산한 값입니다. 장소 사진은 Wikimedia Commons의 공개 사진으로 채웠습니다([출처](docs/readme/PHOTOS.md)). 앱에서는 한국관광공사 API 키를 넣으면 관광공사 사진이 나옵니다.

## 아키텍처

<p align="center">
  <img src="docs/readme/architecture.png" width="1120" alt="JejuFlow 아키텍처. 기상청, TourAPI, TAGO에서 받은 자료를 Dio 서비스가 Hive에 보관한다. 휴대폰 안에서 지역 예보, RAPTOR 버스 길찾기, 장소 추천, 순서 비교를 차례로 계산해 Riverpod으로 화면에 전달한다. 버스 자료는 빌드 전에 build_data.py로 만들어 앱에 담는다. 번호 1은 날씨, 2는 길찾기, 3은 장소 추천, 4는 순서 제안, 5는 저장과 장애 대비.">
</p>

서버를 두지 않았습니다. 예보와 장소만 공공 API에서 받고, 추천과 길찾기, 순서 계산은 앱에 담아 둔 정류장과 노선으로 합니다. 일정 화면의 지도도 해안선과 도로를 `CustomPainter`로 직접 그려 지도 키가 없어도 보입니다.

<p align="center">
  <img src="docs/readme/flow.png" width="1120" alt="해를 끌면 갈 곳이 나오기까지. 언제 나설지 정하면 기상청 단기예보를 네 지역으로 받고, RAPTOR로 버스 길을 찾은 뒤 이동 시간에 비, 어둠, 영업 종료로 못 보는 시간을 더해 갈 곳을 고른다. 비용이 10분 넘게 줄 때만 순서를 제안한다.">
</p>

| 위치 | 내용 |
|---|---|
| [`lib/features/`](lib/features) | 지금, 탐색, 일정, 설정 화면 |
| [`lib/core/utils/`](lib/core/utils) | 추천, 버스 길찾기, 순서 비교, 날씨 계산 |
| [`lib/core/services/`](lib/core/services) | 공공 API 호출과 캐시 |
| [`tool/jeju_bus/`](tool/jeju_bus) | 정류장과 노선 자료를 만드는 도구 |

## 문제 해결

<p align="center">
  <img src="docs/readme/story.png" width="1120" alt="01 왜 생긴 문제인가: 지금 여기서 이 날씨에 어디로 가면 될까. 02 풀어야 했던 문제: 가까운 길을 두고 섬을 빙 돌아가는 일정. 03 어떻게 풀었나: 머무는 동안의 날씨와 해로 고름, RAPTOR 길찾기를 기기에 넣음, 하루 순서를 비용으로 비교, 끊겨도 쓰는 저장 구조. 04 예시로 확인: 이동 시간 8시간 40분에서 4시간 38분, 비와 어둠과 영업 종료로 제대로 못 보는 추천 29%에서 12%.">
</p>

### 1. '제주 날씨' 하나로는 틀립니다

한라산을 사이에 두고 한쪽은 비, 한쪽은 맑은 날이 있습니다. 제주, 성산, 서귀포, 고산 네 지점의 시간별 예보를 따로 받고, 장소마다 산을 돌아가는 도로 거리로 가장 가까운 지점의 예보를 씁니다.

지금 날씨가 아니라 가서 머무는 동안의 날씨로 고릅니다. 내내 비를 맞는 야외는 이동이 90분 더 걸리는 곳으로 칩니다. 그래서 여기에 비가 와도 산 너머가 맑으면 그쪽 야외가 먼저 나옵니다.

### 2. 가까운 길을 두고 섬을 돌고 있었습니다

처음 만든 길찾기는 가까운 길을 두고 섬을 빙 돌아갔습니다. 버스는 정해진 길로만 다니고 갈아타는 시간도 들기 때문에, 거리만으로는 풀 수 없는 문제였습니다.

정류장 1,538곳과 노선 21개를 앱에 담고 RAPTOR 알고리즘을 Dart로 옮겼습니다. 버스를 한 번 탈 때마다 모든 노선을 한 바퀴 훑어, 정류장마다 가장 편한 길 하나만 남깁니다. 세 번 타는 길까지 찾습니다.

```dart
for (var ride = 1; ride <= _maxRides; ride++) {
  _rounds.add(_ride(_rounds.last, best, isTransfer: ride > 1));
}
```

출발지 하나에서 모든 정류장까지 한 번에 구해 두기 때문에, 장소가 많아도 도착지마다 다시 찾지 않습니다. 걸리는 시간만 보면 1분 빠르자고 한 번 더 갈아타는 길이 나와서, 갈아타기 6분과 먼 걷기의 번거로움을 비용에 더했습니다. 코드는 [`trip_finder.dart`](lib/core/utils/trip_finder.dart)에 있습니다.

### 3. 가까운 곳만 권하고 있었습니다

처음 추천은 이동 시간과 비만 봤습니다. 그래서 해가 진 바닷가나 곧 문 닫는 박물관이 가깝다는 이유로 먼저 나왔습니다. 지금은 가서 제대로 보지 못하는 시간을 이동 시간과 같은 단위인 분으로 바꿔 더합니다.

```text
점수 = 이동 시간
     + 비 맞는 시간 비율 × 90분
     + 해 진 뒤 야외에 있는 비율 × 120분
     + 문 닫아 못 보는 비율 × 110분
     ± 끼니때, 노을, 자주 담은 종류
```

점수가 작은 곳부터 한 장씩 뽑되, 바로 앞 카드와 종류나 동네가 같으면 뒤로 미룹니다. 다음 일정이 있으면 가는 길에 있는 곳을 앞세웁니다. 권하는 까닭은 카드에 하나만 적습니다. 담고 넘긴 기록은 휴대폰에만 남고 설정에서 지울 수 있습니다.

이전 방식과 새 방식에 같은 조건 210가지(출발지, 시각, 날씨, 여름과 겨울)를 넣고 앞의 여섯 장을 견줬습니다. 장소는 실제 정류장 가까이에 꾸며 낸 1,200곳입니다.

| 앞의 여섯 장 | 이전 | 지금 |
|---|---:|---:|
| 비, 어둠, 영업 종료로 제대로 못 보는 곳 | 29.0% | 11.6% |
| 끼니때가 아닌데 나온 음식점 | 12.5% | 2.1% |
| 2.5km 넘게 떨어진 동네 수 | 1.8곳 | 3.7곳 |
| 평균 이동 시간 | 17분 | 24분 |

대신 평균 7분 더 멀리 갑니다. 저녁 8시에 나서면 볼 수 있는 곳 자체가 적어 거의 나아지지 않습니다(70% → 68%). 새 방식이 줄이려는 값을 그대로 잰 비교라, 여행자가 더 좋아하는지는 실제로 써 봐야 압니다. 코드는 [`recommender.dart`](lib/core/utils/recommender.dart)에 있습니다.

### 4. 순서를 바꾸면 얼마나 줄어드는지

하루에 가는 곳이 7곳 이하면 가능한 순서를 모두(최대 5,040가지) 비교합니다. 그보다 많으면 한 곳씩 다른 자리로 옮겨 보며 더 나아지지 않을 때까지 되풀이합니다. 장소 사이의 이동과 시각별 날씨는 한 번 구한 값을 다시 씁니다.

```text
비용 = 이동 시간 + 비 맞는 야외 × 90분 + 해 진 뒤 야외 × 90분 + 문 닫은 뒤 도착 × 120분
```

한림공원, 성산일출봉, 애월해안, 섭지코지를 도는 예시 하루는 이동이 8시간 40분에서 4시간 38분으로 줄고, 비를 맞는 곳과 해가 진 뒤에 보는 야외도 한 곳씩 없어졌습니다. 10분 넘게 줄 때만 제안하고, 바꿀지는 지금 순서와 나란히 보고 고르게 합니다. 코드는 [`flow_planner.dart`](lib/core/utils/flow_planner.dart)에 있습니다.

### 5. 공공 API가 응답하지 않을 때

응답을 저장 시각과 함께 Hive에 두고, 자료마다 유효 시간을 다르게 잡았습니다. 버스 도착은 1분, 날씨는 다음 예보 발표까지, 장소는 30일입니다. 호출이 실패하면 기한이 지난 값이라도 보여 줍니다. 다만 없는 예보를 그럴듯하게 채우지는 않고 '날씨 정보 없음'으로 표시합니다.

### 아직 남은 것

이동 시간은 버스 시간표가 아니라 거리와 배차 간격으로 어림한 값입니다. 첫차와 막차, 읍면을 도는 지선은 아직 들어 있지 않습니다. 영업시간도 관광공사 목록에는 없어 박물관은 오전 9시에서 오후 6시처럼 종류마다 어림합니다. 곧 탈 버스는 TAGO의 실시간 도착 정보를 함께 보여 줍니다.

## 실행

```bash
cp .env.example .env      # 기상청, TAGO, 관광공사, 카카오 키
flutter pub get
flutter run --dart-define-from-file=.env
```

키가 없어도 앱에 담긴 장소로 실행됩니다. 키를 받는 곳, 웹으로 띄우는 방법, 배포는 [자세한 설명](docs/how-it-works.md)에 있습니다.

```bash
flutter analyze
flutter test
```

## 자료 출처

정류장 위치는 국토교통부 전국 버스정류장 위치정보, 예보는 기상청 단기예보, 장소는 한국관광공사 TourAPI, 버스 도착은 국토교통부 TAGO를 씁니다.
