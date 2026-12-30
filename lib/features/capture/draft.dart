import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Samples a second, and samples behind one loudness bar.
const rate = 16000, beat = 1120;

/// One stretch of recording, twice: with its background turned down, and just as it was heard.
class Take {
  const Take(this.clean, this.raw, this.samples, this.bars);
  final File clean, raw;
  final int samples;

  /// How loud it was at every [beat], from 0 to 1.
  final List<double> bars;

  double loudAt(int sample) => bars.isEmpty ? 0 : bars[math.min(sample ~/ beat, bars.length - 1)];
}

/// Part of a take, in samples.
typedef Part = ({Take take, int from, int to});

/// A voice note in the making: a row of parts of takes, so recording over something never destroys it.
class Draft {
  Draft([this.parts = const []]);
  final List<Part> parts;

  late final int samples = parts.fold(0, (n, p) => n + p.to - p.from);

  /// How loud it is at every [beat].
  late final List<double> bars = () {
    final bars = <double>[];
    var start = 0;
    for (final p in parts) {
      final end = start + p.to - p.from;
      while (bars.length * beat < end) {
        bars.add(p.take.loudAt(p.from + bars.length * beat - start));
      }
      start = end;
    }
    return bars;
  }();

  /// The draft with [take] recorded over it from sample [at]. Like on a tape, what the take did not reach is still there.
  Draft over(int at, Take take) =>
      Draft([..._keep(0, at), (take: take, from: 0, to: take.samples), ..._keep(at + take.samples, samples)]);

  /// The draft without what comes after sample [at].
  Draft upTo(int at) => Draft(_keep(0, at));

  List<Part> _keep(int from, int to) {
    final kept = <Part>[];
    var start = 0;
    for (final p in parts) {
      final end = start + p.to - p.from, a = math.max(from, start), b = math.min(to, end);
      if (a < b) kept.add((take: p.take, from: p.from + a - start, to: p.from + b - start));
      start = end;
    }
    return kept;
  }
}

/// Joins stretches of 16 kHz mono 16-bit WAV files, given in samples, into one WAV, the format the on-device models read.
/// Audio is copied straight from file to file, so a long note never sits in memory.
Future<File> joinWav(List<({File file, int from, int to})> cuts, File out) async {
  final size = cuts.fold(0, (sum, c) => sum + 2 * (c.to - c.from));
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + size, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, 2 * rate, Endian.little) // bytes a second
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, size, Endian.little);
  final sink = out.openWrite()..add(header.buffer.asUint8List());
  try {
    for (final c in cuts) {
      final start = await dataStart(c.file);
      Stream<List<int>> sound(int from, int to) => c.file.openRead(start + 2 * from, start + 2 * to);
      // five milliseconds in and out, so two stretches meet without a click
      final edge = math.min(80, (c.to - c.from) ~/ 2);
      sink.add(await _faded(sound(c.from, c.from + edge), (i) => i / edge));
      await sink.addStream(sound(c.from + edge, c.to - edge));
      sink.add(await _faded(sound(c.to - edge, c.to), (i) => 1 - (i + 1) / edge));
    }
  } finally {
    await sink.close();
  }
  return out;
}

Future<Uint8List> _faded(Stream<List<int>> sound, double Function(int) loud) async {
  final bytes = Uint8List.fromList([for (final part in await sound.toList()) ...part]), data = ByteData.sublistView(bytes);
  for (var i = 0; i < bytes.length ~/ 2; i++) {
    data.setInt16(2 * i, (data.getInt16(2 * i, Endian.little) * loud(i)).round(), Endian.little);
  }
  return bytes;
}

/// Where the samples of a WAV start: after the "data" chunk header, which is byte 44 in a plain one.
Future<int> dataStart(File wav) async {
  final b = [for (final part in await wav.openRead(0, 512).toList()) ...part];
  for (var i = 12; i + 8 <= b.length; i++) {
    if (b[i] == 0x64 && b[i + 1] == 0x61 && b[i + 2] == 0x74 && b[i + 3] == 0x61) return i + 8;
  }
  return math.min(44, b.length);
}
