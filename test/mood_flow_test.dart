import 'dart:async';
import 'dart:io';

import 'package:beebetter/app/preview.dart';
import 'package:beebetter/features/capture/voice.dart';
import 'package:beebetter/features/capture/writing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Done reads the mood of the words, a picked feeling wins', (t) async {
    final store = PreviewStore();
    final read = <String>[];
    Future<void> write(String words, {String? pick}) async {
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.push(c, MaterialPageRoute<bool>(
              builder: (_) => Writing(
                store: store,
                readMood: (text) async {
                  read.add(text);
                  return 'anxious';
                },
              ),
            )),
            child: const Text('open'),
          ),
        ),
      ));
      await t.tap(find.text('open'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      await t.enterText(find.byType(TextField).last, words);
      if (pick != null) {
        await t.tap(find.text('How do you feel?'));
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.tap(find.text(pick));
      }
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Done'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await write('Heart racing about money.');
    await write('Laughed with my sister.', pick: 'Calm');
    final all = await store.watch((text: '')).first;
    final byBody = {for (final e in all) e.body: e};
    expect(byBody['Heart racing about money.']!.textMood, 'anxious');
    expect(byBody['Laughed with my sister.']!.chosenMood, 'calm');
    expect(byBody['Laughed with my sister.']!.textMood, isNull);
    expect(read, ['Heart racing about money.']);
    await write('Long call with mum :sad 8: then :relieved 3:');
    final tagged = (await store.watch((text: '')).first).firstWhere((e) => e.body.startsWith('Long call'));
    expect(tagged.textMood, 'sad');
    expect(read, hasLength(1));
  });

  testWidgets('a transcript lands in the entry, even after Done', (t) async {
    final store = PreviewStore();
    final words = <Completer<String?>>[];
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.push(c, MaterialPageRoute<bool>(
            builder: (_) => Writing(
              store: store,
              readMood: (_) async => 'calm',
              transcribe: (_) => (words..add(Completer())).last.future,
            ),
          )),
          child: const Text('open'),
        ),
      ),
    ));
    Future<void> frames() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> record() async {
      await t.tap(find.text('open'));
      await frames();
      await t.runAsync(() => t.widget<RecordBar>(find.byType(RecordBar)).done(File('${Directory.systemTemp.path}/bee-rec.wav')..writeAsBytesSync(List.filled(32044, 0))));
      await frames();
    }

    await record();
    await t.runAsync(() async => words.last.complete('Walked by the river'));
    await frames();
    expect(find.textContaining('Walked by the river'), findsOneWidget);
    await t.tap(find.text('Done'));
    await frames();

    await record();
    await t.tap(find.text('Done'));
    await frames();
    await t.runAsync(() async {
      words.last.complete('Thinking about tomorrow');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await frames();
    // each body is the voice note line followed by its words
    final bodies = {for (final e in await store.watch((text: '')).first) e.body.split('\n\n').last.trim(): e};
    expect(bodies.values.every((e) => e.body.startsWith('![Voice note](')), isTrue);
    expect(bodies.keys, containsAll(['Walked by the river', 'Thinking about tomorrow']));
    expect(bodies['Walked by the river']!.textMood, 'calm');
    expect(bodies['Thinking about tomorrow']!.textMood, 'calm');
    // a note recorded in the editor stays a written entry, so its title and tools remain
    expect(bodies['Thinking about tomorrow']!.type, 'Text');
  });
}
