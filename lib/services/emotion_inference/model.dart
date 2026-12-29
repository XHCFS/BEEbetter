import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

/// Own the native handles for a single inference request in a worker isolate.
class Model {
  late final OrtSession session;
  Model(Uint8List bytes) {
    OrtEnv.instance.init();
    final options = OrtSessionOptions();
    try {
      session = OrtSession.fromBuffer(bytes, options);
    } finally {
      options.release();
    }
  }

  List<double> logits(Map<String, OrtValueTensor> inputs) {
    final options = OrtRunOptions();
    List<OrtValue?> outputs = [];
    try {
      outputs = session.run(options, inputs);
      final batch = outputs.first!.value as List;
      return List<double>.from(batch.first as List);
    } finally {
      options.release();
      for (final tensor in inputs.values) {
        tensor.release();
      }
      for (final tensor in outputs) {
        tensor?.release();
      }
    }
  }

  void dispose() {
    session.release();
    OrtEnv.instance.release();
  }
}
