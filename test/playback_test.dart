import 'dart:io';

import 'package:beebetter/features/capture/playback.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const second = Duration(seconds: 1);
  Playback playing(Duration at) => Playback(File('none.wav'), second * 60, at: at)..playing = true;

  test('uneven reports from the phone never move the position back', () async {
    final note = playing(second * 10);
    note.heard(second * 10);
    var last = note.at;
    for (final late in [0, 40, 40, 90, 20, 280, 600, 60]) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      note.heard(note.at - Duration(milliseconds: late));
      expect(note.at, greaterThanOrEqualTo(last));
      last = note.at;
    }
  });

  test('the thumb stays under the finger while the old place still plays', () {
    final note = playing(second * 10);
    note.drag(second * 40);
    note.heard(second * 10);
    expect(note.at, second * 40);
    note.drag(second * 99);
    expect(note.at, second * 60);
    note.drop();
    expect(note.at, second * 60);
  });

  test('a real jump in the sound is followed at once', () {
    final note = playing(second * 10);
    note.heard(second * 30);
    expect(note.at, second * 30);
  });
}
