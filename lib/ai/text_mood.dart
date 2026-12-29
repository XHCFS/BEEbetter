import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

import 'wordpiece.dart';

/// Reads the mood of written words on the device with a DistilBERT emotion model.
/// Nothing leaves the phone: the model and its vocabulary ship in the app.
class TextMood {
  TextMood(Uint8List model, String vocab) : _words = WordPiece(vocab) {
    OrtEnv.instance.init();
    _session = OrtSession.fromBuffer(model, OrtSessionOptions());
  }

  static const _len = 128;
  // the model's outputs in order; fear and disgust are named the way the rest of the app names them
  static const labels = ['angry', 'disgusted', 'anxious', 'happy', 'neutral', 'sad', 'surprised'];

  final WordPiece _words;
  late final OrtSession _session;

  /// The likeliest mood, or null for text too short to judge.
  Future<String?> read(String text) async {
    if (text.trim().split(RegExp(r'\s+')).length < 3) return null;
    final ids = _words.encode(text, max: _len);
    final tokens = Int64List(_len)..setAll(0, ids);
    final mask = Int64List(_len)..fillRange(0, ids.length, 1);
    final inputs = {
      'input_ids': OrtValueTensor.createTensorWithDataList(tokens, [1, _len]),
      'attention_mask': OrtValueTensor.createTensorWithDataList(mask, [1, _len]),
    };
    final run = OrtRunOptions();
    final out = await _session.runAsync(run, inputs);
    final scores = (out!.first!.value as List).first as List;
    for (final v in [...inputs.values, ...out]) {
      v?.release();
    }
    run.release();
    var best = 0;
    for (var i = 1; i < scores.length; i++) {
      if ((scores[i] as double) > (scores[best] as double)) best = i;
    }
    return labels[best];
  }
}
