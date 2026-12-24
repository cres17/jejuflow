import 'package:flutter/material.dart' show IconData, Icons;

import '../core/models/forecast.dart';
import '../core/models/weather.dart';
import '../core/utils/flow_planner.dart';
import '../core/utils/jeju_travel.dart';
import '../core/utils/recommender.dart';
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

/// 이 카드를 권하는 까닭.
String reasonLabel(AppLanguage lang, SpotReason reason) =>
    switch ((lang, reason)) {
      (AppLanguage.ko, SpotReason.sunset) => '노을 질 때 도착해요',
      (AppLanguage.ko, SpotReason.clearThere) => '거기는 날씨가 괜찮아요',
      (AppLanguage.ko, SpotReason.beforeRain) => '비 오기 전에 다녀와요',
      (AppLanguage.ko, SpotReason.dryInside) => '비가 와도 실내예요',
      (AppLanguage.ko, SpotReason.onTheWay) => '다음 일정 가는 길이에요',
      (AppLanguage.ko, SpotReason.lunch) => '점심때에 도착해요',
      (AppLanguage.ko, SpotReason.dinner) => '저녁때에 도착해요',
      (AppLanguage.ko, SpotReason.beforeDark) => '해 지기 전에 볼 수 있어요',
      (AppLanguage.ko, SpotReason.liked) => '자주 담은 종류예요',
      (AppLanguage.ko, SpotReason.nearby) => '가까워요',
      (AppLanguage.en, SpotReason.sunset) => 'There in time for sunset',
      (AppLanguage.en, SpotReason.clearThere) => 'Better weather there',
      (AppLanguage.en, SpotReason.beforeRain) => 'Go before the rain',
      (AppLanguage.en, SpotReason.dryInside) => 'Dry inside, rain or not',
      (AppLanguage.en, SpotReason.onTheWay) => 'On the way to your next stop',
      (AppLanguage.en, SpotReason.lunch) => 'There for lunch',
      (AppLanguage.en, SpotReason.dinner) => 'There for dinner',
      (AppLanguage.en, SpotReason.beforeDark) => 'Still light when you get there',
      (AppLanguage.en, SpotReason.liked) => 'Like places you add',
      (AppLanguage.en, SpotReason.nearby) => 'Close by',
      (AppLanguage.ja, SpotReason.sunset) => '夕日の時間に着きます',
      (AppLanguage.ja, SpotReason.clearThere) => 'あちらは天気が大丈夫',
      (AppLanguage.ja, SpotReason.beforeRain) => '雨が降る前に行けます',
      (AppLanguage.ja, SpotReason.dryInside) => '雨でも屋内で安心',
      (AppLanguage.ja, SpotReason.onTheWay) => '次の予定への途中です',
      (AppLanguage.ja, SpotReason.lunch) => '昼食の時間に着きます',
      (AppLanguage.ja, SpotReason.dinner) => '夕食の時間に着きます',
      (AppLanguage.ja, SpotReason.beforeDark) => '日没前に見られます',
      (AppLanguage.ja, SpotReason.liked) => 'よく追加する種類です',
      (AppLanguage.ja, SpotReason.nearby) => '近くです',
      (AppLanguage.zh, SpotReason.sunset) => '正好赶上日落',
      (AppLanguage.zh, SpotReason.clearThere) => '那边天气不错',
      (AppLanguage.zh, SpotReason.beforeRain) => '下雨前可以去',
      (AppLanguage.zh, SpotReason.dryInside) => '下雨也不怕的室内',
      (AppLanguage.zh, SpotReason.onTheWay) => '在去下一站的路上',
      (AppLanguage.zh, SpotReason.lunch) => '正好赶上午餐',
      (AppLanguage.zh, SpotReason.dinner) => '正好赶上晚餐',
      (AppLanguage.zh, SpotReason.beforeDark) => '天黑前能看到',
      (AppLanguage.zh, SpotReason.liked) => '您常添加的类型',
      (AppLanguage.zh, SpotReason.nearby) => '离得很近',
    };

IconData reasonIcon(SpotReason reason) => switch (reason) {
      SpotReason.sunset => Icons.wb_twilight_rounded,
      SpotReason.clearThere => Icons.wb_sunny_rounded,
      SpotReason.beforeRain => Icons.umbrella_rounded,
      SpotReason.dryInside => Icons.roofing_rounded,
      SpotReason.onTheWay => Icons.alt_route_rounded,
      SpotReason.lunch || SpotReason.dinner => Icons.restaurant_rounded,
      SpotReason.beforeDark => Icons.schedule_rounded,
      SpotReason.liked => Icons.favorite_rounded,
      SpotReason.nearby => Icons.near_me_rounded,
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
  final dark = suggestion.avoidedDarkStops;
  final closed = suggestion.avoidedClosedStops;
  final parts = switch (lang) {
    AppLanguage.ko => [
        if (wet > 0) '비를 맞는 야외 $wet곳을 피해요',
        if (dark > 0) '해가 진 뒤에 보는 야외 $dark곳을 피해요',
        if (closed > 0) '문 닫은 뒤 도착하는 $closed곳을 피해요',
        if (minutes > 0) '이동이 약 $minutes분 줄어요',
        if (minutes < 0) '이동은 약 ${-minutes}분 늘어요',
      ],
    AppLanguage.en => [
        if (wet > 0) 'Keeps $wet outdoor stop${wet > 1 ? 's' : ''} dry',
        if (dark > 0) 'Sees $dark outdoor stop${dark > 1 ? 's' : ''} in daylight',
        if (closed > 0) 'Reaches $closed stop${closed > 1 ? 's' : ''} before closing',
        if (minutes > 0) 'About $minutes min less travel',
        if (minutes < 0) 'About ${-minutes} min more travel',
      ],
    AppLanguage.ja => [
        if (wet > 0) '雨に当たる屋外$wetか所を避けられます',
        if (dark > 0) '日没後の屋外$darkか所を避けられます',
        if (closed > 0) '閉店後に着く$closedか所を避けられます',
        if (minutes > 0) '移動が約$minutes分短くなります',
        if (minutes < 0) '移動は約${-minutes}分長くなります',
      ],
    AppLanguage.zh => [
        if (wet > 0) '避开$wet处会淋雨的户外景点',
        if (dark > 0) '避开$dark处天黑后的户外景点',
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
