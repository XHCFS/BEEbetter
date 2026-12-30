import 'dart:io';
import 'dart:typed_data';

import 'package:beebetter/features/capture/recorder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('takes join into one playable wav', () async {
    final dir = Directory.systemTemp.createTempSync('bee-join');
    addTearDown(() => dir.deleteSync(recursive: true));
    Future<File> take(String name, int value, int samples) async {
      final out = File('${dir.path}/$name.wav');
      await joinWav([], out);
      final head = await out.readAsBytes();
      return out..writeAsBytesSync([...head, ...List.filled(samples * 2, value)]);
    }

    final joined = await joinWav([await take('a', 1, 16000), await take('b', 2, 8000)], File('${dir.path}/all.wav'));
    final b = ByteData.sublistView(await joined.readAsBytes());
    expect(b.lengthInBytes, 44 + 48000);
    expect(b.getUint32(40, Endian.little), 48000);
    expect(b.getUint32(4, Endian.little), 36 + 48000);
    expect(b.getUint8(44), 1);
    expect(b.getUint8(44 + 32000), 2);
  });
}
