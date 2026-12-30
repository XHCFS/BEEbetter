import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

import 'model.dart';
import 'wordpiece.dart';

/// Finds entries close in meaning to a search, with the all-MiniLM-L6-v2 sentence model on the device.
class Meaning {
  /// Takes the address from [openModel].
  Meaning(this._model, this._vocab);

  final int _model;
  final String _vocab;
  // shortcut: vectors live in memory and are rebuilt after a restart; store them beside entries if journals grow large
  final _cache = <String, (int, Float32List)>{};

  /// A unit-length vector for each of [texts]: the mean of the model's token vectors.
  Future<List<Float32List>> embed(List<String> texts) {
    final (model, vocab) = (_model, _vocab);
    return Isolate.run(() {
      final words = WordPiece(vocab);
      return [for (final t in texts) _vector(model, words.encode(t, max: 256))];
    });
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
  int _asked = 0;

  Future<List<String>> related(String query, Iterable<(String id, String text)> entries, {int limit = 10}) {
    final turn = ++_asked;
    final run = _queue.then((_) => _related(query, entries.toList(), limit, turn));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<List<String>> _related(String query, List<(String id, String text)> entries, int limit, int turn) async {
    final fresh = [for (final e in entries) if (_cache[e.$1]?.$1 != e.$2.hashCode) e];
    for (var i = 0; i < fresh.length; i += 32) {
      // a newer search is waiting and nobody wants this one anymore
      if (turn != _asked) return const [];
      final some = fresh.skip(i).take(32).toList();
      for (final (k, vector) in (await embed([for (final (_, text) in some) text])).indexed) {
        _cache[some[k].$1] = (some[k].$2.hashCode, vector);
      }
    }
    final q = (await embed([query])).first;
    final scored = <(String, double)>[];
    for (final (id, _) in entries) {
      final vector = _cache[id]!.$2;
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
