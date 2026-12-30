import 'package:beebetter/app/ports.dart';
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

  test('words that arrive late never replace what was typed', () {
    expect(mergeWords('my own note', '', 'spoken words'), 'spoken words\n\nmy own note');
    expect(mergeWords('typed more', 'typed', 'spoken\n\ntyped'), 'spoken\n\ntyped more');
    expect(mergeWords('first', 'first', 'first\n\nsecond'), 'first\n\nsecond');
    expect(mergeWords('', '', 'spoken'), 'spoken');
  });

  testWidgets('a voice entry opens with its words, mood and recorder', (t) async {
    final store = PreviewStore();
    final id = await store.save((id: null, title: '', body: '![Voice note](voice/1.wav)\n\nwalked home', prompt: null, step: null));
    await store.setMood(id, text: 'calm');
    final entry = await store.load(id);
    await t.pumpWidget(MaterialApp(home: VoiceEntry(
      store: store,
      entry: entry,
      method: MoodMethod.quick,
      writing: ValueNotifier(const []),
      writeOut: (_, _) async {},
    )));
    await t.pump();
    expect(find.text('walked home'), findsOneWidget);
    expect(find.text('Calm'), findsOneWidget);
    expect(find.text('Add another recording'), findsOneWidget);
    expect(find.textContaining('not found'), findsNothing);
    await t.enterText(find.byType(TextField), 'walked home slowly');
    await t.pump(const Duration(seconds: 1));
    expect((await store.load(id)).body, '![Voice note](voice/1.wav)\n\nwalked home slowly');
  });

  testWidgets('typing on while a save is running never doubles the text', (t) async {
    final store = _Slow();
    final id = await store.save((id: null, title: '', body: '![Voice note](voice/1.wav)', prompt: null, step: null));
    final entry = await store.load(id);
    store.wait = const Duration(milliseconds: 200);
    await t.pumpWidget(MaterialApp(home: VoiceEntry(
      store: store,
      entry: entry,
      method: MoodMethod.quick,
      writing: ValueNotifier(const []),
      writeOut: (_, _) async {},
    )));
    await t.pump();
    await t.enterText(find.byType(TextField), 'abc');
    await t.pump(const Duration(milliseconds: 550));
    await t.enterText(find.byType(TextField), 'abcd');
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('abcd'), findsOneWidget);
    expect(transcriptOf((await store.load(id)).body), 'abcd');
  });

  testWidgets('a failed save asks before leaving and never traps the writer', (t) async {
    final store = _Full();
    final id = await store.save((id: null, title: '', body: '![Voice note](voice/1.wav)', prompt: null, step: null));
    final entry = await store.load(id);
    store.full = true;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (context) => TextButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute<bool>(builder: (_) => VoiceEntry(
        store: store,
        entry: entry,
        method: MoodMethod.quick,
        writing: ValueNotifier(const []),
        writeOut: (_, _) async {},
      ))),
      child: const Text('open'),
    ))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'kept only here');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Stay'));
    await t.pumpAndSettle();
    expect(find.text('kept only here'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Leave'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });
}

class _Full extends PreviewStore {
  bool full = false;
  @override
  Future<String> save(EntryDraft draft) => full ? Future.error(StateError('no space')) : super.save(draft);
}

class _Slow extends PreviewStore {
  Duration wait = Duration.zero;
  @override
  Future<String> save(EntryDraft draft) async {
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    return super.save(draft);
  }
}
