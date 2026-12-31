import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:beebetter/app/packs.dart';
import 'package:beebetter/app/ports.dart';
import 'package:beebetter/core/files.dart';
import 'package:beebetter/guide/guide.dart';
import 'package:flutter_test/flutter_test.dart';

List<Pack> builtIn() => [
      for (final f in Directory('assets/packs').listSync().whereType<File>())
        Pack.decode(f.readAsStringSync(), builtIn: true),
    ];

EntrySummary entry(DateTime at, {String? mood, String? prompt}) =>
    EntrySummary(id: newId(at), createdAt: at, title: '', body: 'x', chosenMood: mood, prompt: prompt);

void main() {
  final now = DateTime(2026, 12, 29, 20);
  const calm = Signals(heavy: false, daysJournaled: 0, used: {});

  test('every built-in pack is valid, cited and has prompts for every role', () {
    final packs = builtIn();
    expect(packs, hasLength(8));
    expect({for (final p in packs) ...p.goals}, Goal.values.toSet());
    for (final p in packs) {
      for (final role in ['warmup', 'main', 'close']) {
        expect(p.prompts.where((q) => q.role == role), isNotEmpty, reason: '${p.info.id} $role');
      }
      expect(p.prompts.every((q) => q.source.isNotEmpty && q.exercise.isNotEmpty), isTrue);
    }
    final ids = [for (final p in packs) for (final q in p.prompts) q.id];
    expect(ids.toSet().length, ids.length);
  });

  test('set size follows the minutes chosen, and one prompt when daily sets are off', () {
    for (final (minutes, daily, size) in [(1, true, 1), (5, true, 3), (15, true, 5), (15, false, 1)]) {
      final set = chooseSet(packs: builtIn(), signals: calm, minutes: minutes, daily: daily, now: now, random: Random(1));
      expect(set, hasLength(size));
    }
    final set = chooseSet(packs: builtIn(), signals: calm, minutes: 5, daily: true, now: now, random: Random(1));
    expect([for (final (q, _) in set) q.role], ['warmup', 'main', 'close']);
  });

  test('heavy days get gentle, light prompts and say why', () {
    final heavy = Signals.from([entry(now.subtract(const Duration(hours: 3)), mood: 'sad')], now);
    expect(heavy.heavy, isTrue);
    for (var seed = 0; seed < 30; seed++) {
      final set = chooseSet(packs: builtIn(), signals: heavy, minutes: 15, daily: true, now: now, random: Random(seed));
      for (final (q, why) in set) {
        expect(q.difficulty, lessThanOrEqualTo(2));
        expect(q.mood, isNot('steady'));
        if (q.role == 'main') expect(why, contains('heavy'));
      }
    }
  });

  test('new journals start light, depth opens up with days journaled', () {
    int deepest(int days) {
      var top = 0;
      for (var seed = 0; seed < 60; seed++) {
        final s = Signals(heavy: false, daysJournaled: days, used: const {});
        for (final (q, _) in chooseSet(packs: builtIn(), signals: s, minutes: 15, daily: true, now: now, random: Random(seed))) {
          top = max(top, q.difficulty);
        }
      }
      return top;
    }

    expect(deepest(0), lessThanOrEqualTo(2));
    expect(deepest(30), greaterThan(2));
  });

  test('prompts lean towards the kind a writer keeps answering, never on heavy days', () {
    final packs = builtIn();
    final kind = [for (final pk in packs) for (final q in pk.prompts) if (q.role == 'main' && q.exercise == 'Gratitude journaling') q.text];
    int leaning(Signals s) {
      var n = 0;
      for (var seed = 0; seed < 60; seed++) {
        final set = chooseSet(packs: packs, signals: s, minutes: 1, daily: true, now: now, random: Random(seed));
        if (set.single.$2 == 'You often answer prompts like this') {
          expect(set.single.$1.exercise, 'Gratitude journaling');
          n++;
        }
      }
      return n;
    }

    final used = kind.take(3).toSet();
    expect(leaning(Signals(heavy: false, daysJournaled: 60, used: used, answered: used)), inInclusiveRange(10, 50));
    expect(leaning(Signals(heavy: false, daysJournaled: 60, used: used, answered: used.take(2).toSet())), 0);
    expect(leaning(Signals(heavy: true, daysJournaled: 60, used: used, answered: used)), 0);
  });

  test('the fit says how deep prompts go and which kinds rest', () {
    final packs = builtIn();
    final fresh = fitOf(packs, calm);
    expect([fresh.depth, fresh.deeperIn, fresh.favourite, fresh.resting], [2, 7, null, isEmpty]);
    final later = fitOf(packs, const Signals(heavy: false, daysJournaled: 24, used: {}));
    expect([later.depth, later.deeperIn], [5, null]);
    expect(fitOf(packs, const Signals(heavy: true, daysJournaled: 24, used: {})).depth, 2);

    const passed = {'Thought record': 3, 'Savouring': 2};
    expect(fitOf(packs, calm, passed).resting, {'Thought record'});
    for (var seed = 0; seed < 60; seed++) {
      final set = chooseSet(packs: packs, signals: const Signals(heavy: false, daysJournaled: 60, used: {}), minutes: 15, daily: true, now: now, random: Random(seed), passed: passed);
      expect([for (final (q, _) in set) q.exercise], isNot(contains('Thought record')));
    }
  });

  test('swapped kinds are remembered after a restart and can be brought back', () async {
    final root = await Directory.systemTemp.createTemp('bee-swaps');
    addTearDown(() => root.delete(recursive: true));
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me', answers: Examination(goals: {Goal.calm}, minutes: 5)));
    final state = File('${root.path}/journals/$id/guide.json');
    Map<String, Object> pass(String day) => {'day': day, 'exercise': 'Savouring'};
    final soon = DateTime.now().subtract(const Duration(days: 3)).toIso8601String().substring(0, 10);
    // a set from an earlier day, with one swap too old to matter
    state.writeAsStringSync(jsonEncode({'day': soon, 'set': [], 'skipped': [], 'passed': [pass('2020-01-01'), pass(soon), pass(soon), pass(soon)]}));
    final guide = LocalGuide(root, journals, builtIn());
    expect((await guide.fit(id)).resting, {'Savouring'});
    await guide.bringBack(id, 'Savouring');
    expect((await LocalGuide(root, journals, builtIn()).fit(id)).resting, isEmpty);

    final first = await guide.today(id);
    await guide.another(id, skipped: first[1].id);
    expect(jsonDecode(state.readAsStringSync())['passed'], hasLength(1));
    // warm-ups come with every set, so swapping one says nothing about taste
    await guide.another(id, skipped: first[0].id);
    expect(jsonDecode(state.readAsStringSync())['passed'], hasLength(1));
  });

  test('prompts answered in the last 30 days do not come back', () {
    final packs = builtIn();
    final all = [for (final p in packs) for (final q in p.prompts) q.text];
    final used = Signals(heavy: false, daysJournaled: 40, used: all.skip(5).toSet());
    final set = chooseSet(packs: packs, signals: used, minutes: 1, daily: true, now: now, random: Random(3));
    for (final (q, _) in set) {
      expect(all.take(5), contains(q.text));
    }
  });

  test('the day\'s set is stable, persists, and another prompt replaces only its slot', () async {
    final root = await Directory.systemTemp.createTemp('bee');
    addTearDown(() => root.delete(recursive: true));
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me', answers: Examination(goals: {Goal.calm}, minutes: 5)));
    final guide = LocalGuide(root, journals, builtIn());
    final first = await guide.today(id);
    expect(first, hasLength(3));
    expect(first.map((d) => d.step.slot), [1, 2, 3]);
    final again = await LocalGuide(root, journals, builtIn()).today(id);
    expect(again.map((d) => d.id), first.map((d) => d.id));
    final swapped = await guide.another(id, skipped: first[1].id);
    expect(swapped.id, isNot(first[1].id));
    final after = await guide.today(id);
    expect([after[0].id, after[2].id], [first[0].id, first[2].id]);
    expect(after[1].id, swapped.id);
  });

  test('the coming days begin with the prompt the home screen was given', () async {
    final root = await Directory.systemTemp.createTemp('bee');
    addTearDown(() => root.delete(recursive: true));
    final journals = FileJournals(root);
    final id = await journals.create(const JournalSettings('Me', answers: Examination(goals: {Goal.calm}, minutes: 5)));
    final guide = LocalGuide(root, journals, builtIn());
    final set = await guide.today(id), ahead = await guide.ahead(id);
    expect(ahead.values.first, set.first.content);
    expect(ahead.values.toSet(), hasLength(7));
    // the same plan after a restart, so leaving the app writes nothing new
    final state = File('${root.path}/journals/$id/guide.json'), plan = state.readAsStringSync();
    expect(await LocalGuide(root, journals, builtIn()).ahead(id), ahead);
    expect(state.readAsStringSync(), plan);

    // the plan was made yesterday, so its second day is today
    final days = ahead.keys.toList();
    state.writeAsStringSync(plan.replaceAll(days[0], '2020-01-01').replaceAll(days[1], days[0]));
    final next = await LocalGuide(root, journals, builtIn()).today(id);
    expect(next.first.content, ahead[days[1]]);
    expect(next.map((q) => q.id).toSet(), hasLength(3));

    // once every prompt is answered there is none left to show
    final store = journals.store(id), last = LocalGuide(root, journals, builtIn());
    for (final (i, q) in next.indexed) {
      expect((await last.ahead(id)).values.first, next[i].content);
      await store.save((id: null, title: '', body: 'x', prompt: q.content, step: q.step));
    }
    expect((await last.ahead(id)).values.first, isNull);
  });

  test('a pack in order promises its next prompt until it is answered', () async {
    final root = await Directory.systemTemp.createTemp('bee');
    addTearDown(() => root.delete(recursive: true));
    final journals = FileJournals(root);
    final guide = LocalGuide(root, journals, builtIn());
    await guide.savePack(const PromptPack(id: 'mine', name: 'Mine', author: '', description: '', prompts: ['One?', 'Two?', 'Three?'], ordered: true));
    final id = await journals.create(const JournalSettings('Me', packIds: {'mine'}, answers: Examination(goals: {}, minutes: 1)));
    expect((await guide.ahead(id)).values.skip(1).toSet(), {'One?'});
    await journals.store(id).save((id: null, title: '', body: 'x', prompt: 'One?', step: null));
    expect((await guide.ahead(id)).values.skip(1).toSet(), {'Two?'});
  });

  test('a user pack round-trips through a .beepack file and keeps metadata', () async {
    final root = await Directory.systemTemp.createTemp('bee');
    addTearDown(() => root.delete(recursive: true));
    final guide = LocalGuide(root, FileJournals(root), builtIn());
    const mine = PromptPack(id: 'mine', name: 'Mine', author: 'Saif', description: 'd', prompts: ['One?', 'Two?'], ordered: true, weekdays: {1, 3});
    await guide.savePack(mine);
    final file = await guide.exportPack('mine');
    final back = await guide.preview(file);
    expect([back.name, back.prompts, back.ordered, back.weekdays], [mine.name, mine.prompts, true, {1, 3}]);
    expect((await guide.packs().first).map((p) => p.id), contains('mine'));
    expect(() => guide.savePack(const PromptPack(id: 'calm', name: 'x', author: '', description: '', prompts: ['y'])), throwsStateError);
    final calmExport = Pack.decode((await guide.exportPack('calm')).readAsStringSync());
    expect(calmExport.prompts.first.source, isNotEmpty);
    expect(() => Pack.decode('{"format":"zip"}'), throwsFormatException);
  });

  test('session notes read oldest first, with a mood overview and only the period asked for', () {
    final since = DateTime(2026, 12, 20);
    final notes = formatSessionNotes([
      EntrySummary(id: 'c', createdAt: DateTime(2026, 12, 28, 9), title: 'Later', body: 'second', chosenMood: 'sad', prompt: 'What weighed on you?'),
      EntrySummary(id: 'b', createdAt: DateTime(2026, 12, 22, 9), title: '', body: 'first', chosenMood: 'calm'),
      EntrySummary(id: 'a', createdAt: DateTime(2026, 12, 1), title: 'Old', body: 'too early'),
    ], since, DateTime(2026, 12, 29));
    expect(notes, contains('2 entries on 2 days'));
    expect(notes, contains('Harder days: 1 of 2'));
    expect(notes.indexOf('first'), lessThan(notes.indexOf('second')));
    expect(notes, contains('Prompt: What weighed on you?'));
    expect(notes, isNot(contains('too early')));
    expect(formatSessionNotes([], since, DateTime(2026, 12, 29)), contains('No entries'));
  });
}
