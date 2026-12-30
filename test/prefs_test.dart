import 'dart:io';

import 'package:beebetter/app/prefs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('choices survive a restart', () async {
    final root = Directory.systemTemp.createTempSync('bee-prefs');
    addTearDown(() => root.deleteSync(recursive: true));
    await (await Prefs.open(root)).write('theme', 'dark');
    expect((await Prefs.open(root)).read('theme'), 'dark');
    final prefs = await Prefs.open(root);
    await Future.wait([
      prefs.write('theme', 'light'),
      prefs.write('mood', 'wheel'),
    ]);
    expect((await Prefs.open(root)).read('mood'), 'wheel');
    File('${root.path}/prefs.json').writeAsStringSync('{"theme": 1}');
    expect((await Prefs.open(root)).read('theme'), isNull);
    File('${root.path}/prefs.json').writeAsStringSync('{broken');
    expect((await Prefs.open(root)).read('theme'), isNull);
  });
}
