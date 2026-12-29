import 'package:beebetter/app/prefs.dart';
import 'package:beebetter/core/emotions.dart';
import 'package:beebetter/features/capture/mood_picker.dart';
import 'package:beebetter/guide/guide.dart' show isHeavy;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<String?> pick(
    WidgetTester t,
    MoodMethod method,
    List<Finder> taps,
  ) async {
    String? picked;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                picked = await pickMood(context, method, null),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    for (final f in taps) {
      await t.tap(f);
      await t.pumpAndSettle();
    }
    return picked;
  }

  testWidgets('the mood meter goes from a corner to a precise word', (t) async {
    // the second tile is pleasant with high energy
    expect(
      await pick(t, MoodMethod.meter, [
        find.text('High energy').at(1),
        find.text('Proud'),
      ]),
      'proud',
    );
  });

  testWidgets('the feelings wheel goes from a core feeling to a specific one', (
    t,
  ) async {
    expect(
      await pick(t, MoodMethod.wheel, [find.text('Sad'), find.text('Lonely')]),
      'lonely',
    );
  });

  test('every word sits in one corner and unpleasant words count as heavy', () {
    expect({for (final e in emotions) e.word}.length, emotions.length);
    for (final e in emotions) {
      expect(cores, contains(e.core));
      expect(isHeavy(e.word), !e.pleasant, reason: e.word);
    }
  });
}
