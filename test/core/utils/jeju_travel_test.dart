import 'package:flutter_test/flutter_test.dart';
import 'package:jejuflow/core/models/forecast.dart';
import 'package:jejuflow/core/utils/jeju_travel.dart';

const terminal = (lat: 33.4996, lng: 126.5147);
const airport = (lat: 33.5070, lng: 126.4929);
const seogwipo = (lat: 33.2530, lng: 126.5600);
const hallim = (lat: 33.3977, lng: 126.2497);
const hyeopjae = (lat: 33.3939, lng: 126.2393);

void main() {
  test('실제 도로 거리와 10% 넘게 다르지 않다', () {
    // 도로 거리는 rome2rio에서 확인한 값(km)
    for (final (from, to, km) in [
      (terminal, hyeopjae, 30.6),
      (terminal, seogwipo, 39.7),
      (terminal, (lat: 33.3059, lng: 126.2895), 34.1),
      (terminal, (lat: 33.2317, lng: 126.3147), 38.8),
      (terminal, (lat: 33.2397, lng: 126.5453), 42.1),
      (airport, seogwipo, 43.9),
      (terminal, (lat: 33.4310, lng: 126.6740), 21.0),
    ]) {
      expect(roadKm(from, to), closeTo(km, km * 0.1), reason: '$to');
      expect(roadKm(to, from), closeTo(roadKm(from, to), 0.001));
    }
  });

  test('같은 곳이거나 산 가까이 있어도 계산이 깨지지 않는다', () {
    const eorimok = (lat: 33.3925, lng: 126.4950);
    const summit = (lat: 33.3617, lng: 126.5292);
    expect(roadKm(terminal, terminal), 0);
    expect(estimateTravel(terminal, terminal).minutes, 0);
    for (final point in [eorimok, summit]) {
      expect(roadKm(point, seogwipo), inInclusiveRange(12, 30));
    }
  });

  test('가까우면 걷고, 멀면 기다리는 시간까지 넣어 버스로 잰다', () {
    final near = estimateTravel(hallim, hyeopjae);
    expect(near.onFoot, isTrue);
    expect(near.minutes, inInclusiveRange(12, 20));

    final far = estimateTravel(terminal, seogwipo);
    expect(far.onFoot, isFalse);
    // 181번은 이 구간을 66분에 달린다. 걷고 기다리는 시간을 더하면 그보다 길다
    expect(far.minutes, inInclusiveRange(86, 110));
  });

  test('육지에서 연 위치는 제주로 보지 않는다', () {
    expect(isOnJeju(terminal), isTrue);
    expect(isOnJeju((lat: 33.12, lng: 126.27)), isTrue); // 마라도
    expect(isOnJeju((lat: 37.5665, lng: 126.9780)), isFalse);
    expect(isOnJeju((lat: 34.79, lng: 126.38)), isFalse); // 목포
  });

  test('날씨 지역은 산을 넘지 않고 가까운 곳으로 정한다', () {
    expect(WeatherZone.of(terminal), WeatherZone.north);
    expect(WeatherZone.of(seogwipo), WeatherZone.south);
    expect(WeatherZone.of((lat: 33.4580, lng: 126.9425)), WeatherZone.east);
    expect(WeatherZone.of(hyeopjae), WeatherZone.west);
  });
}
