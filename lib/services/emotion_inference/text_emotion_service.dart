import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import 'model.dart';

class TextEmotionService {
  static const labels = [
    'angry',
    'disgust',
    'fear',
    'happy',
    'neutral',
    'sad',
    'surprise',
  ];
  static String getLabelName(int index) =>
      index >= 0 && index < labels.length ? labels[index] : 'LABEL_$index';
  static List<String> getLabelNames() => labels;
  Model? _model;
  final _words = <String, int>{};

  Future<void> initialize({Uint8List? bytes, String? vocab}) async {
    if (_model != null) return;
    const base = 'assets/models/mobile_text_model';
    final lines = const LineSplitter().convert(
      vocab ?? await rootBundle.loadString('$base/vocab.txt'),
    );
    for (int i = 0; i < lines.length; i++) {
      _words[lines[i]] = i;
    }
    _model = Model(
      bytes ??
          (await rootBundle.load('$base/emotion_model.onnx')).buffer
              .asUint8List(),
    );
  }

  // Greedy WordPiece matching against the shipped uncased English vocabulary.
  Iterable<int> tokens(String text) sync* {
    final parts = RegExp(r"[a-z0-9]+|[^a-z0-9\s]", unicode: true);
    for (final match in parts.allMatches(text.toLowerCase())) {
      final word = match.group(0)!;
      if (word.length > 100) {
        yield 100;
        continue;
      }
      final pieces = <int>[];
      int start = 0;
      while (start < word.length) {
        int end = word.length;
        int? id;
        while (end > start) {
          id = _words[(start == 0 ? '' : '##') + word.substring(start, end)];
          if (id != null) break;
          end--;
        }
        if (id == null) {
          pieces
            ..clear()
            ..add(100);
          break;
        }
        pieces.add(id);
        start = end;
      }
      yield* pieces;
    }
  }

  Future<Map<int, double>> predictEmotions(String text) async {
    if (text.trim().isEmpty) throw ArgumentError('Empty text');
    await initialize();
    final ids = tokens(text).toList();
    final sum = List<double>.filled(labels.length, 0);
    int count = 0;
    for (int i = 0; i < ids.length; i += 126) {
      final chunk = [101, ...ids.skip(i).take(126), 102];
      final input = Int64List(128)..setAll(0, chunk);
      final mask = Int64List(128)..fillRange(0, chunk.length, 1);
      final scores = _model!.logits({
        'input_ids': OrtValueTensor.createTensorWithDataList(input, [1, 128]),
        'attention_mask': OrtValueTensor.createTensorWithDataList(mask, [
          1,
          128,
        ]),
      });
      for (int j = 0; j < scores.length; j++) {
        sum[j] += 1 / (1 + math.exp(-scores[j]));
      }
      count++;
    }
    return {for (int i = 0; i < sum.length; i++) i: sum[i] / count};
  }

  Future<List<MapEntry<int, double>>> getTopEmotions(
    String text, {
    int topN = 3,
    double threshold = 0.3,
  }) async {
    final predictions = await predictEmotions(text);
    final sorted =
        predictions.entries.where((e) => e.value >= threshold).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(topN).toList();
  }

  void dispose() {
    _model?.dispose();
    _model = null;
  }
}
