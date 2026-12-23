import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _families = [
  'Inter',
  'Montserrat',
  'JetBrainsMono',
  'NotoSansKR',
  'NotoSansJP',
  'NotoSansSC',
  'Outfit',
];
const _weights = [
  'Thin',
  'ExtraLight',
  'Light',
  'Regular',
  'Medium',
  'SemiBold',
  'Bold',
  'ExtraBold',
  'Black',
];

/// google_fonts가 인터넷 대신 앱에 든 글꼴을 찾은 것처럼 만든다.
///
/// 테스트에서는 글꼴을 내려받을 수 없어 화면을 그리는 것만으로 실패한다. 글꼴 이름마다
/// 앱에 든 아이콘 글꼴 파일을 돌려주므로 글자 모양은 실제와 다르다.
void stubGoogleFonts() {
  final directory = Platform.environment['UNIT_TEST_ASSETS']!;
  ByteData read(String key) =>
      ByteData.sublistView(File('$directory/$key').readAsBytesSync());
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
    final key = Uri.decodeFull(utf8.decode(
        message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)));
    if (key.startsWith('google_fonts/')) {
      return read('fonts/MaterialIcons-Regular.otf');
    }
    if (key != 'AssetManifest.bin') return read(key);
    final manifest = Map<Object?, Object?>.from(
        const StandardMessageCodec().decodeMessage(read(key)) as Map);
    for (final family in _families) {
      for (final weight in _weights) {
        final asset = 'google_fonts/$family-$weight.ttf';
        manifest[asset] = [
          {'asset': asset}
        ];
      }
    }
    return const StandardMessageCodec().encodeMessage(manifest);
  });
}
