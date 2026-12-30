import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/core/emotions.dart';
import 'package:beebetter/features/browser/browser.dart';
import 'package:beebetter/features/capture/writing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('every word on Plutchik\'s wheel has a place on the mood axes', () {
    for (final p in plutchik) {
      expect(p.words, hasLength(3));
      for (final w in p.words) {
        expect(emotionOf(w), isNotNull, reason: w);
      }
    }
  });

  test('a mood logged on its own reads as that feeling', () {
    final now = DateTime(2026, 12, 30);
    final mood = EntrySummary(id: 'm', createdAt: now, title: '', body: '', chosenMood: 'calm');
    expect(mood.moodOnly, isTrue);
    expect(mood.heading, 'Feeling calm');
    expect(EntrySummary(id: 't', createdAt: now, title: '', body: 'words', chosenMood: 'calm').moodOnly, isFalse);
  });

  test('an entry without a title is named by its first line', () {
    final now = DateTime(2026, 12, 30);
    EntrySummary e(String body, {String type = 'Text'}) => EntrySummary(id: 'x', createdAt: now, title: '', body: body, type: type);
    expect(e('A **slow** walk\n\nThen dinner').heading, 'A slow walk');
    expect(e('A **slow** walk\n\nThen dinner').preview, 'Then dinner');
    expect(e('Just this').preview, '');
    expect(e('![Voice note](voice/1.wav)').heading, 'Voice note');
    expect(e('![Voice note](voice/1.wav)\n\nwalked home', type: 'Voice').preview, 'walked home');
  });

  testWidgets('the editor shows the mood it read and lets it be changed', (t) async {
    await t.pumpWidget(MaterialApp(home: Writing(store: PreviewStore(), readMood: (_) async => 'calm')));
    await t.enterText(find.byType(TextField).last, 'A slow walk by the river after work.');
    await t.pump(const Duration(seconds: 3));
    expect(find.text('Seems calm'), findsOneWidget);
    await t.tap(find.text('Seems calm'));
    await t.pumpAndSettle();
    expect(find.text('How do you feel?'), findsOneWidget);
  });
}
