import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:beebetter/ai/clean_voice.dart';
import 'package:beebetter/ai/model.dart';
import 'package:beebetter/features/capture/draft.dart' show joinWav;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hiss is turned down, in pieces, without losing a sample', () async {
    final dir = Directory.systemTemp.createTempSync('bee-clean');
    addTearDown(() => dir.deleteSync(recursive: true));
    final model = openModel(File('assets/models/clean/voice.onnx').readAsBytesSync());
    final random = math.Random(1);
    const piece = VoiceCleaner.piece;
    // two pieces and a bit that is not a whole step
    final pcm = Int16List.fromList([for (var i = 0; i < 2 * piece + 30077; i++) ((random.nextDouble() - .5) * 2000).round()]);
    final take = await joinWav([], File('${dir.path}/take.wav')), out = await joinWav([], File('${dir.path}/clean.wav'));
    final cleaner = VoiceCleaner(take, out, model: () => model);
    void record(int from, int to) => take.writeAsBytesSync(pcm.buffer.asUint8List(2 * from, 2 * (to - from)), mode: FileMode.append);

    record(0, piece);
    await cleaner.advance();
    expect(out.lengthSync(), 44, reason: 'it waits for what comes right after the piece');
    record(piece, piece + 9000);
    await cleaner.advance();
    expect(out.lengthSync(), 44 + 2 * piece);
    record(piece + 9000, pcm.length);
    await cleaner.advance(last: true);
    expect(out.lengthSync(), take.lengthSync());

    double loud(Int16List s) => math.sqrt(s.fold(0.0, (a, v) => a + v * v) / s.length);
    final clean = Int16List.sublistView(out.readAsBytesSync(), 44);
    expect(loud(clean), lessThan(loud(pcm) / 4));
    // no click where two pieces meet
    for (final at in [piece, 2 * piece]) {
      expect(loud(Int16List.sublistView(clean, at - 40, at + 40)), lessThan(loud(pcm) / 3));
    }
  });
}
