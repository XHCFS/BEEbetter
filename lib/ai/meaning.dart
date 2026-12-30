import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

import 'model.dart';
import 'wordpiece.dart';

/// Finds entries close in meaning to a search, with the all-MiniLM-L6-v2 sentence model on the device.
class Meaning {
  /// Takes the address from [openModel].
  Meaning(this._model, String vocab) : _words = WordPiece(vocab);

  final WordPiece _words;
  final int _model;
  // shortcut: vectors live in memory and are rebuilt after a restart; store them beside entries if journals grow large
  final _cache = <String, (int, Float32List)>{};

  /// A unit-length vector for [text]: the mean of the model's token vectors.
  Future<Float32List> embed(String text) async {
    final ids = _words.encode(text, max: 256);
    final model = _model;
    return Isolate.run(() => _vector(model, ids));
  }

  static Float32List _vector(int model, List<int> ids) {
    final n = ids.length;
    final tokens = (runModel(model, {
      'input_ids': OrtValueTensor.createTensorWithDataList(Int64List.fromList(ids), [1, n]),
      'attention_mask': OrtValueTensor.createTensorWithDataList(Int64List(n)..fillRange(0, n, 1), [1, n]),
      'token_type_ids': OrtValueTensor.createTensorWithDataList(Int64List(n), [1, n]),
    }).first as List).cast<List>();
    final v = Float32List(tokens.first.length);
    for (final t in tokens) {
      for (var i = 0; i < v.length; i++) {
        v[i] += (t[i] as double) / n;
      }
    }
    final norm = sqrt(v.fold(0.0, (s, x) => s + x * x));
    for (var i = 0; i < v.length; i++) {
      v[i] /= norm;
    }
    return v;
  }

  /// Ids of [entries] whose words are close in meaning to [query], closest first.
  // searches run one after another, so a newer one reuses the vectors an older one stored
  Future<void> _queue = Future.value();

  Future<List<String>> related(String query, Iterable<(String id, String text)> entries, {int limit = 10}) {
    final run = _queue.then((_) => _related(query, entries, limit));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<List<String>> _related(String query, Iterable<(String id, String text)> entries, int limit) async {
    final q = await embed(query);
    final scored = <(String, double)>[];
    for (final (id, text) in entries) {
      final hit = _cache[id];
      final vector = hit != null && hit.$1 == text.hashCode ? hit.$2 : await embed(text);
      _cache[id] = (text.hashCode, vector);
      var score = 0.0;
      for (var i = 0; i < q.length; i++) {
        score += q[i] * vector[i];
      }
      // below this the model's matches on journal sentences were mostly noise
      if (score >= 0.3) scored.add((id, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final (id, _) in scored.take(limit)) id];
  }
}
