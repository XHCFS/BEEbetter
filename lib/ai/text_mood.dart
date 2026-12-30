import 'dart:isolate';
import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

import 'model.dart';
import 'wordpiece.dart';

/// Reads the mood of written words on the device with a DistilBERT emotion model.
/// Nothing leaves the phone: the model and its vocabulary ship in the app.
class TextMood {
  /// Takes the address from [openModel].
  TextMood(this._model, String vocab) : _words = WordPiece(vocab);

  static const _len = 128;
  // the model's outputs in order; fear and disgust are named the way the rest of the app names them
  static const labels = ['angry', 'disgusted', 'anxious', 'happy', 'neutral', 'sad', 'surprised'];

  final WordPiece _words;
  final int _model;

  /// The likeliest mood, or null for text too short to judge.
  Future<String?> read(String text) async {
    if (text.trim().split(RegExp(r'\s+')).length < 3) return null;
    final ids = _words.encode(text, max: _len);
    final model = _model;
    return Isolate.run(() => _best(model, ids));
  }

  static String _best(int model, List<int> ids) {
    final tokens = Int64List(_len)..setAll(0, ids);
    final mask = Int64List(_len)..fillRange(0, ids.length, 1);
    final scores = runModel(model, {
      'input_ids': OrtValueTensor.createTensorWithDataList(tokens, [1, _len]),
      'attention_mask': OrtValueTensor.createTensorWithDataList(mask, [1, _len]),
    }).first as List;
    var best = 0;
    for (var i = 1; i < scores.length; i++) {
      if ((scores[i] as double) > (scores[best] as double)) best = i;
    }
    return labels[best];
  }
}
