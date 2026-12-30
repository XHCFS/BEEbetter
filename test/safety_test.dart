import 'package:beebetter/guide/safety.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('notices crisis words without flagging ordinary hard days', () {
    for (final t in ['I want to die', 'I want to die from all this pain', 'Sometimes I think about suicide.', 'They’d be better off without me', 'I keep hurting myself', "I don't want to wake up tomorrow", 'I want to **die**', 'I want\nto die', 'I don’t want to live']) {
      expect(soundsLikeCrisis(t), isTrue, reason: t);
    }
    for (final t in ['This meeting is killing me', 'I want to end my day early', 'I died laughing', 'Awful day, so tired', 'I cut the onions', 'I want to die of embarrassment', 'I nearly killed myself laughing']) {
      expect(soundsLikeCrisis(t), isFalse, reason: t);
    }
  });
}
