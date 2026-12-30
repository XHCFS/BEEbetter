import 'dart:convert';
import 'dart:io';

import 'package:beebetter/ai/voice_mood.dart';
import 'package:beebetter/ai/model.dart';
import 'package:flutter_test/flutter_test.dart';

// VOICE_CLIPS names a folder of 16 kHz clips with expected.json from the Python reference run
void main() {
  test('matches the reference answers on real clips', () async {
    final dir = Platform.environment['VOICE_CLIPS'];
    if (dir == null) return markTestSkipped('VOICE_CLIPS not set');
    final mood = VoiceMood(await openModel(File('assets/models/voice/emotion.onnx').readAsBytesSync()));
    for (final c in jsonDecode(File('$dir/expected.json').readAsStringSync()) as List) {
      final name = (c[0] as String).split('/').last;
      expect(await mood.read(File('$dir/$name').readAsBytesSync()), c[1], reason: name);
    }
  });
}
