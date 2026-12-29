import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/database/tables.dart';

import '../services/emotion_inference/text_emotion_service.dart';
import '../services/emotion_inference/voice_emotion_service.dart';

Future<Mood?> suggestMood(String text, Uint8List? wav) async {
  final written = text.trim().isNotEmpty;
  const base = 'assets/models';
  final file = written
      ? 'mobile_text_model/emotion_model.onnx'
      : 'mobile_voice_model/emotion_model_quantized.onnx';
  final model = await rootBundle.load('$base/$file');
  final vocab = written
      ? await rootBundle.loadString('$base/mobile_text_model/vocab.txt')
      : null;
  return compute(_run, (
    model.buffer.asUint8List(),
    vocab,
    text,
    written ? null : wav,
  ));
}

Future<Mood?> _run((Uint8List, String?, String, Uint8List?) request) async {
  final (model, vocab, text, wav) = request;
  Mood? best(Map<int, double> scores, List<Mood> labels, double threshold) {
    final top = scores.entries.reduce((a, b) => a.value > b.value ? a : b);
    return top.value >= threshold ? labels[top.key] : null;
  }

  if (vocab != null) {
    final service = TextEmotionService();
    try {
      await service.initialize(bytes: model, vocab: vocab);
      return best(await service.predictEmotions(text), const [
        Mood.angry,
        Mood.disgusted,
        Mood.afraid,
        Mood.cheerful,
        Mood.neutral,
        Mood.sad,
        Mood.surprised,
      ], 0.65);
    } finally {
      service.dispose();
    }
  }
  final service = VoiceEmotionService();
  try {
    final pcm = readPcm(wav!);
    await service.initialize(bytes: model);
    return best(await service.predictEmotions(pcm), const [
      Mood.angry,
      Mood.cheerful,
      Mood.neutral,
      Mood.sad,
    ], 0.55);
  } finally {
    service.dispose();
  }
}

// Skip metadata chunks and bound the voice analysis working set to 30 seconds.
Uint8List readPcm(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  bool valid = false;
  for (int i = 12; i + 8 <= bytes.length;) {
    final name = String.fromCharCodes(bytes, i, i + 4);
    final length = data.getUint32(i + 4, Endian.little);
    i += 8;
    if (i + length > bytes.length) break;
    if (name == 'fmt ' && length >= 16) {
      valid =
          data.getUint16(i, Endian.little) == 1 &&
          data.getUint16(i + 2, Endian.little) == 1 &&
          data.getUint32(i + 4, Endian.little) == 16000 &&
          data.getUint16(i + 14, Endian.little) == 16;
    }
    if (valid && name == 'data' && length >= 2) {
      return Uint8List.sublistView(bytes, i, i + math.min(length, 30 * 32000));
    }
    i += length + length % 2;
  }
  throw const FormatException('Expected mono 16 kHz PCM');
}
