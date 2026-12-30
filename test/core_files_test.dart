import 'dart:io';

import 'package:archive/archive.dart';
import 'package:beebetter/ai/speech.dart';
import 'package:beebetter/app/ports.dart';
import 'package:beebetter/core/files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper_ggml/whisper_ggml.dart' show WhisperModel;

void main() {
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('bee');
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => root.path,
    );
  });
  tearDown(() => root.delete(recursive: true));

  test('awkward titles, prompts and bodies survive a round trip', () {
    for (final title in ['', 'plain', 'a: colon', '"quoted" and \'single\'', 'emoji 🐝 ünïcode', 'two\nlines', '---', '- dash']) {
      final e = EntrySummary(
        id: newId(),
        createdAt: DateTime(2026, 12, 29, 21, 14, 3),
        title: title,
        body: '---\nbody with a fence\n\nand # heading',
        prompt: 'What surprised you: today?',
        step: (setId: 's1', slot: 2, total: 3),
        chosenMood: 'calm',
        type: 'Voice',
      );
      final back = parseEntry(formatEntry(e, edited: DateTime(2026, 12, 29, 22)));
      expect([back.id, back.createdAt, back.title, back.body, back.prompt, back.step, back.chosenMood, back.type],
          [e.id, e.createdAt, e.title, e.body, e.prompt, e.step, e.chosenMood, e.type]);
    }
  });

  test('entries persist across restarts, edits keep their file, search filters', () async {
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me'));
    final store = journals.store(id);
    final a = await store.save((id: null, title: 'A long walk', body: 'Met Omar by the river', prompt: null, step: null));
    await store.save((id: null, title: '', body: 'Bad meeting at work', prompt: 'What weighed on you?', step: null));
    await store.save((id: a, title: 'A long walk', body: 'Met Omar by the river, then rain', prompt: null, step: null));

    final files = root.listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('entry.md')).toList();
    expect(files, hasLength(2));
    expect(root.listSync(recursive: true).where((f) => f.path.endsWith('.tmp')), isEmpty);

    final reopened = FileJournals(root).store(id);
    final all = await reopened.watch((text: '')).first;
    expect(all.map((e) => e.body), ['Bad meeting at work', 'Met Omar by the river, then rain']);
    expect((await reopened.watch((text: 'omar RAIN')).first).single.id, a);
    expect((await reopened.watch((text: 'weighed')).first).single.prompt, 'What weighed on you?');
  });

  test('a journal is read once and shared, and a damaged file hides only itself', () async {
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me'));
    expect(journals.store(id), same(journals.store(id)));
    await journals.store(id).save((id: null, title: '', body: 'kept', prompt: null, step: null));
    final folder = '${root.path}/journals/$id/2026/12/30';
    for (final (i, text) in ['no fence', '---\nid: [1]\ncreated: 7\n---\nwrong kinds', '---\n: : :\n---\n'].indexed) {
      File('$folder/$i/entry.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }
    File('${root.path}/journals/other/journal.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{"name": 7, "habits": 3}');
    final again = FileJournals(root);
    expect((await again.watch().first).map((j) => j.id), [id]);
    expect((await again.store(id).watch((text: '')).first).single.body, 'kept');
  });

  test('voice notes move into their entry in order and survive a restart with its moods', () async {
    final store = FileJournalStore(Directory('${root.path}/j'));
    final id = await store.save((id: null, title: '', body: '', prompt: null, step: null));
    final rec = File('${root.path}/rec.wav')..writeAsBytesSync([1, 2, 3]);
    final name = await store.attachVoice(id, rec, alone: true);
    expect(name, matches(RegExp(r'^voice/\d+\.wav$')));
    final rec2 = File('${root.path}/rec2.wav')..writeAsBytesSync([4]);
    asHeard(rec2, root).writeAsBytesSync([44]);
    await store.attachVoice(id, rec2);
    await store.setMood(id, voice: 'sad');
    expect([rec, rec2, asHeard(rec2, root)].any((f) => f.existsSync()), isFalse);
    final again = FileJournalStore(Directory('${root.path}/j'));
    final e = await again.load(id);
    expect([e.type, e.voiceMood], ['Voice', 'sad']);
    final voices = await again.voicesOf(id);
    expect([for (final f in voices) f.readAsBytesSync()], [[1, 2, 3], [4]]);
    // the untouched sound stays out of the journal, and goes once there was a chance to write out the words
    final heard = asHeard(voices.last, root);
    expect(heard.readAsBytesSync(), [44]);
    expect(voices.last.parent.listSync(), hasLength(2));
    expect(await Speech(root).transcribe(voices.last), isNull);
    expect((heard.existsSync(), voices.last.existsSync()), (false, true));
    // a note added to an entry that already has words keeps it a text entry
    final t = await store.save((id: null, title: 'Walk', body: 'Cold air', prompt: null, step: null));
    await store.attachVoice(t, File('${root.path}/rec3.wav')..writeAsBytesSync([5]));
    expect((await store.load(t)).type, 'Text');
  });

  test('the untouched sound of a note outlives a failed try at its words', () async {
    final speech = Speech(root), note = File('${root.path}/a.wav')..writeAsBytesSync([1]);
    asHeard(note, root).writeAsBytesSync([2]);
    // as large as a model, but empty
    File('${root.path}/ggml-tiny.bin').openSync(mode: FileMode.write)
      ..truncateSync(WhisperModel.tiny.sizeBytes)
      ..closeSync();
    await speech.choose(WhisperModel.tiny, 'en');
    expect(await speech.ready(), isTrue);
    await expectLater(speech.transcribe(note), throwsStateError);
    expect(asHeard(note, root).existsSync(), isTrue);
  });

  test('export zips the journal folder as plain files', () async {
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me'));
    final store = journals.store(id);
    final e = await store.save((id: null, title: 'Lake', body: 'Still water', prompt: null, step: null));
    await store.attachVoice(e, File('${root.path}/r.wav')..writeAsBytesSync([7]));
    File('${root.path}/journals/$id/stray.tmp').writeAsStringSync('half written');
    final zip = ZipDecoder().decodeBytes(await journals.export(id));
    final names = zip.files.map((f) => f.name).toList();
    expect(names, contains('journal.json'));
    expect(names.where((n) => n.endsWith('entry.md')), hasLength(1));
    expect(names.where((n) => n.contains('voice/') && n.endsWith('.wav')), hasLength(1));
    expect(names.where((n) => n.endsWith('.tmp')), isEmpty);
    final md = zip.files.firstWhere((f) => f.name.endsWith('entry.md'));
    expect(String.fromCharCodes(md.content), contains('Still water'));
  });

  test('pictures are copied into the entry folder', () async {
    final journals = FileJournals(root);
    final store = journals.store(await journals.create(const JournalSettings('Me')));
    final e = await store.save((id: null, title: 'Lake', body: '', prompt: null, step: null));
    final photo = File('${root.path}/IMG_1.JPG')..writeAsBytesSync([1, 2]);
    final name = await store.attachImage(e, photo);
    final folder = (await store.folderOf(e))!;
    expect(name, startsWith('images/'));
    expect(name, endsWith('.jpg'));
    expect(File('${folder.path}/$name').readAsBytesSync(), [1, 2]);
    expect(photo.existsSync(), isTrue);
    expect(() => store.attachImage(e, File('${root.path}/notes.txt')..writeAsStringSync('x')), throwsArgumentError);
  });

  test('a damaged entry is skipped and left untouched', () async {
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me'));
    final store = journals.store(id);
    await store.save((id: null, title: 'fine', body: 'ok', prompt: null, step: null));
    final bad = File('${root.path}/journals/$id/2026/01/01/x/entry.md')..createSync(recursive: true);
    bad.writeAsStringSync('---\nid: [unclosed\n---\nbody');
    final list = await FileJournals(root).store(id).watch((text: '')).first;
    expect(list.single.title, 'fine');
    expect(bad.readAsStringSync(), contains('[unclosed'));
  });

  test('journal settings survive a round trip and a damaged one hides only itself', () async {
    final journals = FileJournals(root);
    const s = JournalSettings('Work',
        plain: true,
        locked: true,
        reminder: 480,
        evening: 1260,
        habits: {Habit.journal, Habit.reminders},
        packIds: {'gratitude'},
        answers: Examination(goals: {Goal.calm, Goal.clarity}, baseline: [3, 4, 2, 5, 1], minutes: 15, time: 'evening', mode: 'voice'));
    final id = await journals.create(s);
    await journals.create(const JournalSettings('Me'));
    File('${root.path}/journals/zzz/journal.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{not json');
    final list = await journals.list();
    expect(list.map((j) => j.settings.name), unorderedEquals(['Work', 'Me']));
    final back = list.firstWhere((j) => j.id == id).settings;
    expect([back.reminder, back.evening, back.plain, back.locked, back.habits, back.packIds, back.answers.goals, back.answers.baseline, back.answers.minutes, back.answers.time, back.answers.mode],
        [s.reminder, s.evening, s.plain, s.locked, s.habits, s.packIds, s.answers.goals, s.answers.baseline, s.answers.minutes, s.answers.time, s.answers.mode]);
    await journals.delete(id);
    expect((await journals.list()).map((j) => j.settings.name), ['Me']);
  });

  test('deleting an entry takes its files and leaves anything else', () async {
    final root = await Directory.systemTemp.createTemp('bee-remove');
    addTearDown(() => root.delete(recursive: true));
    final store = FileJournalStore(Directory('${root.path}/j')..createSync());
    Future<String> entry() => store.save((id: null, title: '', body: 'x', prompt: null, step: null));
    final id = await entry();
    await store.attachVoice(id, File('${root.path}/r.wav')..writeAsBytesSync([1]));
    final folder = (await store.folderOf(id))!;
    await store.remove(id);
    expect(folder.existsSync(), isFalse);
    expect(await store.watch((text: '')).first, isEmpty);

    // an entry placed by hand at the journal's root must not take the journal with it
    File('${root.path}/k/entry.md')..createSync(recursive: true)..writeAsStringSync('---\nid: a\ncreated: 2026-01-01T00:00:00\n---\nhi');
    File('${root.path}/k/keep.txt').writeAsStringSync('mine');
    final other = FileJournalStore(Directory('${root.path}/k'));
    await other.remove('a');
    expect(File('${root.path}/k/entry.md').existsSync(), isFalse);
    expect(File('${root.path}/k/keep.txt').existsSync(), isTrue);
  });

  test('several feelings survive the trip through the file', () async {
    final root = await Directory.systemTemp.createTemp('bee-moods');
    addTearDown(() => root.delete(recursive: true));
    final id = await FileJournalStore(root).save((id: null, title: '', body: '', prompt: null, step: null));
    await FileJournalStore(root).setMood(id, chosen: 'joyful, trusting');
    expect((await FileJournalStore(root).load(id)).chosenMood, 'joyful, trusting');
  });
}
