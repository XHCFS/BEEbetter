import 'dart:io';

import 'package:beebetter/ai/text_mood.dart';
import 'package:beebetter/ai/model.dart';
import 'package:flutter_test/flutter_test.dart';

// needs the ONNX Runtime library on the loader path, see the test command in tools/test_models.sh
void main() {
  test('reads clear moods from journal sentences', () async {
    final mood = TextMood(
      await openModel(File('assets/models/text/emotion.onnx').readAsBytesSync()),
      File('assets/models/text/vocab.txt').readAsStringSync(),
    );
    expect(await mood.read('I miss my grandmother. Her birthday would have been today.'), 'sad');
    expect(await mood.read('Why do they always take credit for my work? I am furious.'), 'angry');
    expect(await mood.read('We adopted a puppy today and my heart is full.'), 'happy');
    expect(await mood.read('ok'), isNull);
  });
}
