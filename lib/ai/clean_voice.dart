import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:onnxruntime/onnxruntime.dart';

import 'model.dart';

/// Turns down the background of one take, on the device, with a small speech model.
/// It works while the take is still being recorded, so even a long one is ready soon after it stops.
class VoiceCleaner {
  /// [take] is a 16 kHz mono 16-bit WAV. Its cleaned sound is added to [out], which starts as a WAV without any.
  VoiceCleaner(this.take, this.out, {Future<int> Function()? model}) : _model = model ?? _shared;
  final File take, out;
  final Future<int> Function() _model;

  // shortcut: Android's recorder writes a plain 44-byte header, look for the data chunk before this runs on an iPhone
  static const _header = 44;

  // samples cleaned at once
  // the model also hears some before them to know the room, and some after them so pieces join without a click
  static const piece = 80000, _before = 32000, _after = 512;

  static Future<int>? _open;
  static Future<int> _shared() => _open ??= rootBundle
      .load('assets/models/clean/voice.onnx')
      .then((m) => openModel(m.buffer.asUint8List(), cores: 1))
      .onError<Object>((e, s) {
        _open = null;
        Error.throwWithStackTrace(e, s);
      });

  int _done = 0;
  Future<void> _work = Future.value();

  /// Cleans the whole pieces recorded so far, or with [last] everything that is left.
  Future<void> advance({bool last = false}) => _work = _work.then((_) async {
    if (!last && await take.length() - _header < 2 * (_done + piece + _after)) return;
    _done = await _away(await _model(), take.path, out.path, _done, last);
  });

  /// Throws away what was cleaned.
  Future<void> drop() async {
    await _work.catchError((_) {});
    await out.delete();
  }

  // static, as only plain values can be sent to another isolate and not this object
  static Future<int> _away(int model, String path, String to, int at, bool last) =>
      Isolate.run(() => _clean(model, path, to, at, last));

  static int _clean(int model, String path, String to, int at, bool last) {
    final source = File(path).openSync(), sink = File(to).openSync(mode: FileMode.append);
    try {
      final total = (source.lengthSync() - _header) ~/ 2;
      while (at < total) {
        final end = math.min(at + piece, total);
        if (!last && end + _after > total) break;
        final first = math.max(0, at - _before), heard = math.min(total, end + _after);
        source.setPositionSync(_header + 2 * first);
        final pcm = ByteData.sublistView(source.readSync(2 * (heard - first)));
        // the model takes whole steps of 256 samples
        final sound = Float32List(((heard - first) / 256).ceil() * 256);
        for (var i = 0; i < heard - first; i++) {
          sound[i] = pcm.getInt16(2 * i, Endian.little) / 32768;
        }
        final input = OrtValueTensor.createTensorWithDataList(sound, [1, sound.length]);
        final voice = (runModel(model, {'sound': input}).first as List).cast<double>();
        final clean = ByteData(2 * (end - at));
        for (var i = 0; i < end - at; i++) {
          clean.setInt16(2 * i, (voice[at - first + i] * 32768).round().clamp(-32768, 32767), Endian.little);
        }
        sink.writeFromSync(clean.buffer.asUint8List());
        at = end;
      }
      return at;
    } finally {
      source.closeSync();
      sink.closeSync();
    }
  }
}
