import 'dart:convert';
import 'dart:io';

import 'package:beebetter/ai/wordpiece.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matches the Python BERT tokenizer on awkward text', () {
    final wp = WordPiece(File('assets/models/text/vocab.txt').readAsStringSync());
    for (final c in jsonDecode(File('test/wordpiece_cases.json').readAsStringSync()) as List) {
      expect(wp.encode(c[0] as String), c[1], reason: c[0] as String);
    }
  });
}
