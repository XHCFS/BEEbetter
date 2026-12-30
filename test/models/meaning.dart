import 'dart:io';

import 'package:beebetter/ai/meaning.dart';
import 'package:beebetter/ai/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds entries by meaning, not shared words', () async {
    final m = Meaning(
      await openModel(File('assets/models/meaning/minilm.onnx').readAsBytes),
      File('assets/models/text/vocab.txt').readAsStringSync(),
    );
    const docs = {
      'money': 'I keep waking up at 4am with my heart racing about money.',
      'puppy': 'We adopted a puppy today and my heart is full.',
      'interview': 'I failed the interview and I feel like such a disappointment.',
      'doctor': 'Scared the doctor will find something wrong next week.',
      'breakup': 'The breakup still hurts more than I admit to anyone.',
      'tuesday': 'Groceries, laundry, emails. A normal Tuesday.',
    };
    final entries = [for (final e in docs.entries) (e.key, e.value)];
    expect((await m.related('worried about finances', entries)).first, 'money');
    expect((await m.related('my pet', entries)).first, 'puppy');
    expect((await m.related('relationship ended', entries)).first, 'breakup');
    expect((await m.related('health scare', entries)).first, 'doctor');
    // typing on gives up the search before it
    final old = m.related('my pet', [for (final (id, text) in entries) ('new $id', text)]);
    expect((await m.related('my pet', entries)).first, 'puppy');
    expect(await old, isEmpty);
  });
}
