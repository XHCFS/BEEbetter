import 'dart:math';
import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

/// Reads how a voice note sounds with a small HuBERT emotion model, on the device.
// shortcut: on acted speech from new speakers this model picks the right one of four moods 48% of the time
// and 63% when at least 60% sure, so only sure answers are kept; replace it once a stronger small model is found
class VoiceMood {
  VoiceMood(Uint8List model) {
    OrtEnv.instance.init();
    _session = OrtSession.fromBuffer(model, OrtSessionOptions());
  }

  static const labels = ['angry', 'happy', 'neutral', 'sad'];
  static const _rate = 16000, _window = 10 * _rate, _windows = 6;
  late final OrtSession _session;

  /// The mood of 16 kHz mono 16-bit PCM [wav] audio, or null when the model is unsure.
  Future<String?> read(Uint8List wav) async {
    final pcm = samples(wav);
    if (pcm.length < _rate) return null;
    final sum = List.filled(labels.length, 0.0);
    var n = 0;
    for (var at = 0; at < pcm.length && n < _windows; at += _window, n++) {
      final part = pcm.sublist(at, min(at + _window, pcm.length));
      if (part.length < _rate && n > 0) break;
      final input = OrtValueTensor.createTensorWithDataList(part, [1, part.length]);
      final run = OrtRunOptions();
      final out = await _session.runAsync(run, {'input_values': input});
      final logits = ((out!.first!.value as List).first as List).cast<double>();
      input.release();
      run.release();
      for (final v in out) {
        v?.release();
      }
      final top = logits.reduce(max);
      final exps = [for (final l in logits) exp(l - top)];
      final total = exps.reduce((a, b) => a + b);
      for (var i = 0; i < labels.length; i++) {
        sum[i] += exps[i] / total;
      }
    }
    final best = sum.indexOf(sum.reduce(max));
    return sum[best] / n >= 0.6 ? labels[best] : null;
  }

  /// The samples of a PCM WAV file scaled to -1 to 1, read from its data chunk.
  static Float32List samples(Uint8List wav) {
    final data = ByteData.sublistView(wav);
    var at = 12;
    while (at + 8 <= wav.length) {
      final id = String.fromCharCodes(wav.sublist(at, at + 4));
      final size = data.getUint32(at + 4, Endian.little);
      if (id == 'data') {
        final end = min(at + 8 + size, wav.length);
        final out = Float32List((end - at - 8) ~/ 2);
        for (var i = 0; i < out.length; i++) {
          out[i] = data.getInt16(at + 8 + 2 * i, Endian.little) / 32768;
        }
        return out;
      }
      at += 8 + size + (size & 1);
    }
    return Float32List(0);
  }
}
