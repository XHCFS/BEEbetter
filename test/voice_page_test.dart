import 'package:beebetter/app/prefs.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/features/capture/voice_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('correcting the words keeps every voice note', () {
    const body = '![Voice note](voice/1.wav)\n\nwalked home\n\n![Voice note](voice/2.wav)\n\nand slept';
    expect(transcriptOf(body), 'walked home\n\nand slept');
    expect(withTranscript(body, 'walked home slowly'),
        '![Voice note](voice/1.wav)\n\n![Voice note](voice/2.wav)\n\nwalked home slowly');
    expect(withTranscript('', 'just words'), 'just words');
  });

  testWidgets('a voice entry opens with its words, mood and recorder', (t) async {
    final store = PreviewStore();
    final id = await store.save((id: null, title: '', body: '![Voice note](voice/1.wav)\n\nwalked home', prompt: null, step: null));
    await store.setMood(id, text: 'calm');
    final entry = await store.load(id);
    await t.pumpWidget(MaterialApp(home: VoiceEntry(store: store, entry: entry, method: MoodMethod.quick)));
    await t.pump();
    expect(find.text('walked home'), findsOneWidget);
    expect(find.text('Calm'), findsOneWidget);
    expect(find.text('Add another recording'), findsOneWidget);
    expect(find.textContaining('not found'), findsNothing);
    await t.enterText(find.byType(TextField), 'walked home slowly');
    await t.pump(const Duration(seconds: 1));
    expect((await store.load(id)).body, '![Voice note](voice/1.wav)\n\nwalked home slowly');
  });
}
