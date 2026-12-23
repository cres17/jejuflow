import 'package:flutter/material.dart' show IconData, Icons;

import '../core/models/forecast.dart';
import '../core/models/weather.dart';
import '../core/utils/flow_planner.dart';
import '../core/utils/jeju_travel.dart';
import '../providers/app_providers.dart';

IconData travelIcon(Travel travel) => travel.onFoot
    ? Icons.directions_walk_rounded
    : Icons.directions_bus_rounded;

/// 앞 장소에서 오는 길. 예: '버스로 약 42분, 11km'
String travelLabel(AppLanguage lang, Travel travel) {
  final minutes = travel.minutes;
  final km = travel.km < 10
      ? travel.km.toStringAsFixed(1)
      : travel.km.round().toString();
  return switch (lang) {
    AppLanguage.ko => '${travel.onFoot ? '걸어서' : '버스로'} 약 $minutes분, ${km}km',
    AppLanguage.en =>
      'About $minutes min ${travel.onFoot ? 'on foot' : 'by bus'}, $km km',
    AppLanguage.ja => '${travel.onFoot ? '徒歩' : 'バス'}で約$minutes分、${km}km',
    AppLanguage.zh => '${travel.onFoot ? '步行' : '乘公交'}约$minutes分钟，$km公里',
  };
}

/// 지금 있는 곳에서 가는 시간. 위치를 모르면 제주버스터미널에서 잰 값이라고 밝힌다.
String travelFromLabel(AppLanguage lang, Travel travel,
    {required bool isHere}) {
  final minutes = travel.minutes;
  return switch (lang) {
    AppLanguage.ko =>
      '${isHere ? '여기서' : '제주터미널에서'} ${travel.onFoot ? '걸어서' : '버스로'} 약 $minutes분',
    AppLanguage.en =>
      '~$minutes min ${travel.onFoot ? 'walk' : 'by bus'} from ${isHere ? 'here' : 'Jeju terminal'}',
    AppLanguage.ja =>
      '${isHere ? 'ここから' : '済州ターミナルから'}${travel.onFoot ? '徒歩' : 'バスで'}約$minutes分',
    AppLanguage.zh =>
      '${isHere ? '从这里' : '从济州客运站'}${travel.onFoot ? '步行' : '乘公交'}约$minutes分钟',
  };
}

IconData weatherIcon(WeatherCondition condition) => switch (condition) {
      WeatherCondition.clear => Icons.wb_sunny_rounded,
      WeatherCondition.cloudy => Icons.cloud_rounded,
      WeatherCondition.rain => Icons.umbrella_rounded,
      WeatherCondition.windy => Icons.air_rounded,
      WeatherCondition.storm => Icons.thunderstorm_rounded,
    };

String arrivalWeatherLabel(AppLanguage lang, WeatherCondition condition) {
  final weather = weatherLabelFor(lang, condition);
  return switch (lang) {
    AppLanguage.ko => '도착 때 $weather',
    AppLanguage.en => '$weather on arrival',
    AppLanguage.ja => '到着時 $weather',
    AppLanguage.zh => '到达时$weather',
  };
}

String zoneLabel(AppLanguage lang, WeatherZone zone) => switch ((lang, zone)) {
      (AppLanguage.ko, WeatherZone.north) => '제주시',
      (AppLanguage.ko, WeatherZone.east) => '성산',
      (AppLanguage.ko, WeatherZone.south) => '서귀포',
      (AppLanguage.ko, WeatherZone.west) => '고산',
      (AppLanguage.en, WeatherZone.north) => 'Jeju City',
      (AppLanguage.en, WeatherZone.east) => 'Seongsan',
      (AppLanguage.en, WeatherZone.south) => 'Seogwipo',
      (AppLanguage.en, WeatherZone.west) => 'Gosan',
      (AppLanguage.ja, WeatherZone.north) => '済州市',
      (AppLanguage.ja, WeatherZone.east) => '城山',
      (AppLanguage.ja, WeatherZone.south) => '西帰浦',
      (AppLanguage.ja, WeatherZone.west) => '高山',
      (AppLanguage.zh, WeatherZone.north) => '济州市',
      (AppLanguage.zh, WeatherZone.east) => '城山',
      (AppLanguage.zh, WeatherZone.south) => '西归浦',
      (AppLanguage.zh, WeatherZone.west) => '高山',
    };

/// 여기는 날씨가 나쁘지만 [zone]은 괜찮을 때의 안내.
String clearElsewhereLabel(AppLanguage lang, WeatherZone zone) {
  final name = zoneLabel(lang, zone);
  return switch (lang) {
    AppLanguage.ko => '여기는 날씨가 거칠지만 $name 쪽은 괜찮아요.',
    AppLanguage.en => 'Rough weather here, but $name looks fine.',
    AppLanguage.ja => 'ここは荒れていますが、$name方面は大丈夫そうです。',
    AppLanguage.zh => '这里天气不好，但$name一带还不错。',
  };
}

/// 순서를 바꾸면 무엇이 나아지는지.
String suggestionLabel(AppLanguage lang, FlowSuggestion suggestion) {
  final minutes = suggestion.savedMinutes;
  final wet = suggestion.avoidedWetStops;
  final closed = suggestion.avoidedClosedStops;
  final parts = switch (lang) {
    AppLanguage.ko => [
        if (wet > 0) '비를 맞는 야외 $wet곳을 피해요',
        if (closed > 0) '문 닫은 뒤 도착하는 $closed곳을 피해요',
        if (minutes > 0) '이동이 약 $minutes분 줄어요',
        if (minutes < 0) '이동은 약 ${-minutes}분 늘어요',
      ],
    AppLanguage.en => [
        if (wet > 0) 'Keeps $wet outdoor stop${wet > 1 ? 's' : ''} dry',
        if (closed > 0) 'Reaches $closed stop${closed > 1 ? 's' : ''} before closing',
        if (minutes > 0) 'About $minutes min less travel',
        if (minutes < 0) 'About ${-minutes} min more travel',
      ],
    AppLanguage.ja => [
        if (wet > 0) '雨に当たる屋外$wetか所を避けられます',
        if (closed > 0) '閉店後に着く$closedか所を避けられます',
        if (minutes > 0) '移動が約$minutes分短くなります',
        if (minutes < 0) '移動は約${-minutes}分長くなります',
      ],
    AppLanguage.zh => [
        if (wet > 0) '避开$wet处会淋雨的户外景点',
        if (closed > 0) '避开$closed处到达时已关门的地点',
        if (minutes > 0) '路程约减少$minutes分钟',
        if (minutes < 0) '路程约增加${-minutes}分钟',
      ],
  };
  return parts.join(lang == AppLanguage.en ? '. ' : '\n');
}

String savedToTripsLabel(AppLanguage lang, DateTime date) {
  final m = date.month;
  final d = date.day;
  return switch (lang) {
    AppLanguage.ko => '$m월 $d일 일정에 추가했어요 ✓',
    AppLanguage.en => 'Added to $m/$d route ✓',
    AppLanguage.ja => '$m/$dの旅程に追加しました ✓',
    AppLanguage.zh => '已添加到$m月$d日行程 ✓',
  };
}
