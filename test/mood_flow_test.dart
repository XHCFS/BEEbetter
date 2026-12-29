import 'package:beebetter/app/preview.dart';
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
      if (pick != null) await t.tap(find.text(pick));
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
    expect(read, ['\nHeart racing about money.']);
  });
}
