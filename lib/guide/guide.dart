import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:path/path.dart' as p;

import '../app/packs.dart';
import '../app/ports.dart';
import '../core/emotions.dart';
import '../core/files.dart';

/// One prompt with what the daily set needs to place it.
class Prompt {
  const Prompt({
    required this.id,
    required this.text,
    this.role = 'main',
    this.difficulty = 2,
    this.mood = 'any',
    this.time = 'any',
    this.exercise = '',
    this.source = '',
  });
  final String id, text, role, mood, time, exercise, source;
  final int difficulty;
}

/// A pack as stored in a `.beepack` file: built-in packs carry full metadata, a user's pack may be a plain list of texts.
class Pack {
  const Pack(this.info, this.prompts, {this.goals = const {}});
  final PromptPack info;
  final List<Prompt> prompts;
  final Set<Goal> goals;

  static Pack decode(String json, {bool builtIn = false}) {
    final m = jsonDecode(json);
    if (m is! Map || m['format'] != 'beepack' || m['id'] is! String || m['prompts'] is! List) {
      throw const FormatException('not a .beepack file');
    }
    final id = m['id'] as String;
    final prompts = <Prompt>[
      for (final (i, raw) in (m['prompts'] as List).indexed)
        if (raw is String && raw.trim().isNotEmpty)
          Prompt(id: '$id-${i + 1}', text: raw.trim())
        else if (raw is Map && raw['text'] is String && (raw['text'] as String).trim().isNotEmpty)
          Prompt(
            id: raw['id'] as String? ?? '$id-${i + 1}',
            text: (raw['text'] as String).trim(),
            role: const {'warmup', 'main', 'close'}.contains(raw['role']) ? raw['role'] as String : 'main',
            difficulty: (raw['difficulty'] as num?)?.toInt().clamp(1, 5) ?? 2,
            mood: raw['mood'] as String? ?? 'any',
            time: raw['time'] as String? ?? 'any',
            exercise: raw['exercise'] as String? ?? '',
            source: raw['source'] as String? ?? '',
          ),
    ];
    if (prompts.isEmpty) throw const FormatException('the pack has no prompts');
    return Pack(
      PromptPack(
        id: id,
        name: m['name'] as String? ?? id,
        author: m['author'] as String? ?? '',
        description: m['description'] as String? ?? '',
        prompts: [for (final q in prompts) q.text],
        ordered: m['ordered'] == true,
        weekdays: {for (final d in m['weekdays'] as List? ?? const []) if (d is int && d >= 1 && d <= 7) d},
        builtIn: builtIn,
      ),
      prompts,
      goals: {for (final g in m['goals'] as List? ?? const []) ...Goal.values.where((v) => v.name == g)},
    );
  }

  /// A user-made pack keeps any metadata its prompts already had.
  static String encode(PromptPack info, [List<Prompt> rich = const []]) {
    final byText = {for (final q in rich) q.text: q};
    return const JsonEncoder.withIndent(' ').convert({
      'format': 'beepack',
      'version': 1,
      'id': info.id,
      'name': info.name,
      'author': info.author,
      'description': info.description,
      'ordered': info.ordered,
      'weekdays': info.weekdays.toList()..sort(),
      'prompts': [
        for (final t in info.prompts)
          if (byText[t] case final q? when q.exercise.isNotEmpty)
            {'id': q.id, 'text': t, 'role': q.role, 'difficulty': q.difficulty, 'mood': q.mood, 'time': q.time, 'exercise': q.exercise, 'source': q.source}
          else
            t,
      ],
    });
  }
}

const _heavyMoods = {
  'sad', 'grief', 'depressed', 'hurt', 'lonely', 'isolated', 'disappointed', 'hopeless',
  'angry', 'irritated', 'annoyed', 'furious', 'enraged', 'frustrated', 'disgusted',
  'anxious', 'scared', 'nervous', 'afraid', 'insecure', 'terrified', 'fear', 'stressed', 'overwhelmed',
};

/// Whether a mood is an unpleasant one, or at least half of it is when it holds several feelings.
/// An even mix counts, since the worst that can follow is a gentler day.
bool isHeavy(String? mood) {
  final all = feelingsOf(mood);
  final hard = all.where((f) => emotionOf(f)?.pleasant == false || _heavyMoods.contains(f.toLowerCase()));
  return hard.isNotEmpty && hard.length * 2 >= all.length;
}

/// What the daily set reads from a journal's history.
class Signals {
  const Signals({required this.heavy, required this.daysJournaled, required this.used, this.answered = const {}});
  final bool heavy;
  final int daysJournaled;
  final Set<String> used; // prompt texts answered in the last 30 days
  final Set<String> answered; // the same over six months, to learn what suits the writer

  factory Signals.from(List<EntrySummary> entries, DateTime now) {
    final sorted = [...entries]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final recent = [
      for (final e in sorted)
        if (now.difference(e.createdAt).inDays < 7)
          ?(e.chosenMood ?? e.textMood ?? e.voiceMood),
    ].take(3).toList();
    final heavy = recent.isNotEmpty && (isHeavy(recent.first) || recent.where(isHeavy).length >= 2);
    return Signals(
      heavy: heavy,
      daysJournaled: {for (final e in entries) DateTime(e.createdAt.year, e.createdAt.month, e.createdAt.day)}.length,
      used: {for (final e in entries) if (e.prompt != null && now.difference(e.createdAt).inDays < 30) e.prompt!},
      answered: {for (final e in entries) if (e.prompt != null && now.difference(e.createdAt).inDays < 180) e.prompt!},
    );
  }
}

/// The roles of a day's set for the minutes a person has: a warm-up, the main work, and a closing reflection.
List<String> rolesFor(int minutes, {required bool daily}) => !daily || minutes <= 1
    ? const ['main']
    : minutes <= 5
        ? const ['warmup', 'main', 'close']
        : const ['warmup', 'main', 'main', 'main', 'close'];

String _partOfDay(DateTime t) => t.hour < 12 ? 'morning' : (t.hour >= 17 ? 'evening' : 'any');

/// Works out how prompts should fit the writer, from six months of answers and swaps.
PromptFit fitOf(List<Pack> packs, Signals signals, [Map<String, int> passed = const {}]) {
  final answered = <String, int>{};
  // warm-ups and closings come with every set, so answering them says little about taste
  for (final q in {for (final pack in packs) for (final q in pack.prompts) q.text: q}.values) {
    if (q.role != 'warmup' && q.role != 'close' && q.exercise.isNotEmpty && signals.answered.contains(q.text)) {
      answered[q.exercise] = (answered[q.exercise] ?? 0) + 1;
    }
  }
  final top = answered.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  final leads = top.isNotEmpty && top.first.value >= 3 && (top.length == 1 || top[1].value < top.first.value);
  final open = min(5, 2 + signals.daysJournaled ~/ 7);
  return (
    depth: signals.heavy ? 2 : open,
    deeperIn: open == 5 ? null : 7 - signals.daysJournaled % 7,
    gentle: signals.heavy,
    answered: {for (final e in top) e.key: e.value},
    favourite: leads ? top.first.key : null,
    resting: {for (final e in passed.entries) if (e.value >= 3 && e.value > 2 * (answered[e.key] ?? 0)) e.key},
  );
}

/// Picks a day's set. Pure, so the rules can be tested and checked against the research they cite.
List<(Prompt, String)> chooseSet({
  required List<Pack> packs,
  required Signals signals,
  required int minutes,
  required bool daily,
  required DateTime now,
  required Random random,
  Set<String> skipped = const {},
  Set<String> taken = const {},
  Map<String, int> passed = const {},
  List<String>? roles,
}) {
  final part = _partOfDay(now);
  final fit = fitOf(packs, signals, passed);
  final chosen = <(Prompt, String)>[];
  final picked = <String>{...taken};
  for (final role in roles ?? rolesFor(minutes, daily: daily)) {
    bool fits(Prompt q, {bool strict = true}) =>
        !picked.contains(q.id) &&
        !skipped.contains(q.id) &&
        !signals.used.contains(q.text) &&
        (q.role == role || (role == 'main' && q.role != 'warmup' && q.role != 'close') || !strict) &&
        q.difficulty <= fit.depth &&
        (q.time == 'any' || q.time == part || !strict) &&
        !(signals.heavy && q.mood == 'steady');
    final pool = [
      for (final pack in packs)
        if (pack.info.weekdays.isEmpty || pack.info.weekdays.contains(now.weekday))
          for (final q in pack.prompts) if (fits(q)) (q, pack),
    ];
    final loose = pool.isNotEmpty
        ? pool
        : [for (final pack in packs) for (final q in pack.prompts) if (fits(q, strict: false)) (q, pack)];
    if (loose.isEmpty) continue;
    // ordered packs offer only their next unanswered prompt
    final ordered = [for (final pack in packs) if (pack.info.ordered) pack];
    final next = [
      for (final pack in ordered)
        if (pack.prompts.where((q) => !signals.used.contains(q.text)).firstOrNull case final q?)
          if (loose.any((c) => c.$1.id == q.id)) (q, pack),
    ];
    // kinds the writer keeps swapping away rest, unless nothing else is left
    final awake = [for (final c in loose) if (!fit.resting.contains(c.$1.exercise)) c];
    final candidates = next.isNotEmpty ? next : awake.isNotEmpty ? awake : loose;
    // on heavy days gentle prompts come first, otherwise prompts suited to the day
    final gentle = signals.heavy ? [for (final c in candidates) if (c.$1.mood == 'heavy') c] : const <(Prompt, Pack)>[];
    // about half the time the main work is a kind the writer keeps answering, so the rest still brings something new
    final liked = role == 'main' && !signals.heavy && next.isEmpty && fit.favourite != null && random.nextBool()
        ? [for (final c in candidates) if (c.$1.exercise == fit.favourite) c]
        : const <(Prompt, Pack)>[];
    final from = gentle.isNotEmpty ? gentle : liked.isNotEmpty ? liked : candidates;
    final (q, pack) = from[random.nextInt(from.length)];
    picked.add(q.id);
    chosen.add((q, liked.isNotEmpty ? 'You often answer prompts like this' : _reason(role, q, pack, signals)));
  }
  return chosen;
}

String _reason(String role, Prompt q, Pack pack, Signals s) {
  if (s.heavy && (q.mood == 'heavy' || role == 'main')) return 'Gentler today, since the last few days looked heavy';
  if (role == 'warmup') return 'A warm-up to start';
  if (role == 'close') return 'A closing reflection';
  if (pack.info.builtIn) return 'For your goal: ${pack.info.name.toLowerCase()}';
  return 'From your pack ${pack.info.name}';
}

/// A page to read before a therapy session: the mood overview first, then the entries in the order they were written.
String formatSessionNotes(List<EntrySummary> entries, DateTime since, DateTime now) {
  String date(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  final rows = [for (final e in entries) if (!e.createdAt.isBefore(since)) e]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final b = StringBuffer('Since my last session (${date(since)} to ${date(now)})\n\n');
  if (rows.isEmpty) return '${b}No entries in this period.\n';
  final moods = <String, int>{};
  for (final e in rows) {
    for (final f in feelingsOf(e.chosenMood ?? e.textMood ?? e.voiceMood)) {
      moods[f] = (moods[f] ?? 0) + 1;
    }
  }
  final days = {for (final e in rows) date(e.createdAt)};
  final heavyDays = {for (final e in rows) if (isHeavy(e.chosenMood ?? e.textMood ?? e.voiceMood)) date(e.createdAt)};
  b.writeln('${rows.length} ${rows.length == 1 ? 'entry' : 'entries'} on ${days.length} ${days.length == 1 ? 'day' : 'days'}.');
  if (moods.isNotEmpty) {
    final sorted = moods.entries.toList()..sort((a, c) => c.value.compareTo(a.value));
    b.writeln('Moods: ${[for (final m in sorted) '${m.key} ${m.value}'].join(', ')}.');
    b.writeln('Harder days: ${heavyDays.length} of ${days.length}.');
  }
  b.writeln('\nThemes I want to discuss\n\n\n');
  for (final e in rows) {
    final mood = e.chosenMood ?? e.textMood ?? e.voiceMood;
    b.writeln('${date(e.createdAt)}${e.title.isEmpty ? '' : ' · ${e.title}'}${mood == null ? '' : ' · $mood'}');
    if (e.prompt != null) b.writeln('Prompt: ${e.prompt}');
    b
      ..writeln(e.body.trim())
      ..writeln();
  }
  return b.toString();
}

/// Daily sets and prompt packs, backed by the journal folders.
class LocalGuide implements Guide, PackFiles {
  LocalGuide(this.root, this.journals, this.builtIn);
  final Directory root;
  final FileJournals journals;
  final List<Pack> builtIn;
  final _changes = StreamController<void>.broadcast();
  final _days = <JournalId, Future<_Day>>{};

  Directory get _packDir => Directory(p.join(root.path, 'packs'));

  Future<List<Pack>> _userPacks() async {
    if (!await _packDir.exists()) return [];
    final out = <Pack>[];
    await for (final f in _packDir.list()) {
      if (f is! File || !f.path.endsWith('.beepack')) continue;
      try {
        out.add(Pack.decode(await f.readAsString()));
      } on FormatException {
        // a damaged pack is skipped
      }
    }
    return out;
  }

  Future<List<Pack>> _all() async => [...builtIn, ...await _userPacks()];

  @override
  PackFiles get files => this;

  @override
  Stream<List<PromptPack>> packs() async* {
    Future<List<PromptPack>> list() async => [for (final pk in await _all()) pk.info];
    yield await list();
    yield* _changes.stream.asyncMap((_) => list());
  }

  @override
  Future<void> savePack(PromptPack pack) async {
    if (builtIn.any((b) => b.info.id == pack.id)) throw StateError('Built-in packs cannot be changed');
    final old = (await _userPacks()).where((u) => u.info.id == pack.id).firstOrNull;
    await writeAtomic(File(p.join(_packDir.path, '${slug(pack.id)}.beepack')), Pack.encode(pack, old?.prompts ?? const []));
    _changes.add(null);
  }

  @override
  Future<PromptPack> preview(File file) async => Pack.decode(await file.readAsString()).info;

  @override
  Future<File> exportPack(String id) async {
    final pack = (await _all()).firstWhere((pk) => pk.info.id == id);
    final out = File(p.join((await Directory.systemTemp.createTemp('beepack')).path, '${slug(pack.info.name)}.beepack'));
    await out.writeAsString(Pack.encode(pack.info, pack.prompts));
    return out;
  }

  @override
  Future<String> sessionNotes(JournalId journal, DateTime since) async =>
      formatSessionNotes(await journals.store(journal).watch((text: '')).first, since, DateTime.now());

  @override
  Future<Routine> plan(JournalId journal, Examination answers) async =>
      (minutes: answers.minutes, goals: answers.goals);

  Future<(JournalSettings, List<Pack>)> _context(JournalId journal) async {
    final settings = (await journals.list()).firstWhere((j) => j.id == journal).settings;
    final all = await _all();
    final goals = settings.answers.goals;
    final active = [
      for (final pk in all)
        if (settings.packIds.contains(pk.info.id) ||
            (pk.info.builtIn && (goals.isEmpty ? pk.goals.intersection({Goal.feelings, Goal.gratitude}).isNotEmpty : pk.goals.intersection(goals).isNotEmpty)))
          pk,
    ];
    return (settings, active.isEmpty ? builtIn : active);
  }

  /// Reads the days and packs from disk again, after a restore put files there.
  void reload() {
    _days.clear();
    _changes.add(null);
  }

  File _state(JournalId journal) => File(p.join(root.path, 'journals', journal, 'guide.json'));

  Future<_Day> _load(JournalId journal, DateTime now) async {
    final day = _dayKey(now);
    final f = _state(journal);
    var passed = <(String, String)>[];
    final ahead = <String, (String, String)>{};
    if (await f.exists()) {
      try {
        final m = jsonDecode(await f.readAsString()) as Map;
        // swaps are remembered across days, for the same six months as answers
        final since = _dayKey(DateTime(now.year, now.month, now.day - 180));
        passed = [
          for (final r in m['passed'] as List? ?? const [])
            if ((r['day'] as String).compareTo(since) >= 0) (r['day'] as String, r['exercise'] as String),
        ];
        for (final r in m['ahead'] as List? ?? const []) {
          ahead[r['day'] as String] = (r['prompt'] as String, r['reason'] as String);
        }
        if (m['day'] == day) {
          return _Day(day, [for (final r in m['set'] as List) (r['prompt'] as String, r['reason'] as String)],
              {for (final s in m['skipped'] as List) '$s'}, passed, ahead);
        }
      } on Object {
        // a damaged state file just means today's set is chosen again
      }
    }
    final (settings, packs) = await _context(journal);
    final signals = Signals.from(await journals.store(journal).watch((text: '')).first, now);
    // the prompt the home screen has shown since midnight comes first, unless its pack is gone
    final promised = ahead.remove(day);
    final kept = packs.any((pack) => pack.prompts.any((q) => q.id == promised?.$1)) ? promised : null;
    final set = chooseSet(
      packs: packs,
      signals: signals,
      minutes: settings.answers.minutes,
      daily: settings.enabled(Habit.daily),
      now: now,
      random: Random(Object.hash(journal, day)),
      taken: {?kept?.$1},
      passed: _count(passed),
    );
    final d = _Day(day, [for (final (i, (q, why)) in set.indexed) i == 0 && kept != null ? kept : (q.id, why)], {}, passed, ahead);
    await _save(journal, d);
    return d;
  }

  Future<void> _save(JournalId journal, _Day d) => writeAtomic(
      _state(journal),
      jsonEncode({
        'day': d.day,
        'set': [for (final (id, why) in d.set) {'prompt': id, 'reason': why}],
        'skipped': d.skipped.toList(),
        'passed': [for (final (day, exercise) in d.passed) {'day': day, 'exercise': exercise}],
        'ahead': [for (final MapEntry(key: day, value: (id, why)) in d.ahead.entries) {'day': day, 'prompt': id, 'reason': why}],
      }));

  Future<DailySet> _render(_Day d) async {
    final byId = {for (final pk in await _all()) for (final q in pk.prompts) q.id: q};
    final rows = [for (final (id, why) in d.set) if (byId[id] case final q?) (q, why)];
    return [
      for (final (i, (q, why)) in rows.indexed)
        (
          step: (setId: d.day, slot: i + 1, total: rows.length),
          id: q.id,
          content: q.text,
          reason: why,
          exercise: q.exercise,
          source: q.source,
        ),
    ];
  }

  @override
  Future<DailySet> today(JournalId journal) async {
    final now = DateTime.now();
    var d = await (_days[journal] ??= _load(journal, now));
    if (d.day != _dayKey(now)) d = await (_days[journal] = _load(journal, now));
    return _render(d);
  }

  @override
  Future<DailyPrompt> another(JournalId journal, {required PromptId skipped}) async {
    final now = DateTime.now();
    final d = await (_days[journal] ??= _load(journal, now));
    final slot = d.set.indexWhere((r) => r.$1 == skipped);
    final byId = {for (final pk in await _all()) for (final q in pk.prompts) q.id: q};
    final role = byId[skipped]?.role ?? 'main';
    final kind = byId[skipped]?.exercise ?? '';
    // the same prompt swapped twice in a day counts once, and only main prompts say something about taste
    if (d.skipped.add(skipped) && kind.isNotEmpty && role != 'warmup' && role != 'close') d.passed.add((d.day, kind));
    final (settings, packs) = await _context(journal);
    final signals = Signals.from(await journals.store(journal).watch((text: '')).first, now);
    final replacement = chooseSet(
      packs: packs,
      signals: signals,
      minutes: 1,
      daily: false,
      now: now,
      random: Random(Object.hash(journal, d.day, d.skipped.length)),
      skipped: d.skipped,
      taken: {for (final (id, _) in d.set) id},
      roles: [role],
      passed: _count(d.passed),
    ).firstOrNull;
    if (replacement != null) {
      final why = settings.enabled(Habit.daily) ? replacement.$2 : 'Another prompt';
      if (slot >= 0) {
        d.set[slot] = (replacement.$1.id, why);
      } else {
        d.set.add((replacement.$1.id, why));
      }
    }
    await _save(journal, d);
    final set = await _render(d);
    return set[slot >= 0 ? slot : set.length - 1];
  }

  @override
  Future<PromptFit> fit(JournalId journal) async {
    final now = DateTime.now();
    final d = await (_days[journal] ??= _load(journal, now));
    final (_, packs) = await _context(journal);
    return fitOf(packs, Signals.from(await journals.store(journal).watch((text: '')).first, now), _count(d.passed));
  }

  @override
  Future<Map<String, String?>> ahead(JournalId journal) async {
    final now = DateTime.now();
    final set = await today(journal), d = await _days[journal]!;
    final rows = await journals.store(journal).watch((text: '')).first;
    final (settings, packs) = await _context(journal);
    final done = {for (final e in rows) ?e.step};
    final out = {d.day: set.where((q) => !done.contains(q.step)).firstOrNull?.content};
    final plan = <String, (String, String)>{};
    // a pack in order waits until its next prompt is answered, so that one may come up day after day
    final inOrder = {for (final pack in packs) if (pack.info.ordered) for (final q in pack.prompts) q.id};
    final taken = {for (final (id, _) in d.set) id}..removeAll(inOrder);
    for (var i = 1; i < 7; i++) {
      // at noon no prompt for the morning or the evening comes up, as nobody knows when that day's will be read
      final day = DateTime(now.year, now.month, now.day + i, 12);
      final first = chooseSet(
        packs: packs,
        signals: Signals.from(rows, day),
        minutes: settings.answers.minutes,
        daily: true,
        now: day,
        // the same every time it is asked, so the plan only changes when the writer does
        random: Random(journal.codeUnits.fold<int>(day.month * 100 + day.day, (sum, unit) => (sum * 31 + unit) & 0xffffff)),
        taken: taken,
        passed: _count(d.passed),
        roles: rolesFor(settings.answers.minutes, daily: true).take(1).toList(),
      ).firstOrNull;
      if (first == null) break;
      final (q, why) = first;
      if (!inOrder.contains(q.id)) taken.add(q.id);
      plan[_dayKey(day)] = (q.id, why);
      out[_dayKey(day)] = q.text;
    }
    if (!mapEquals(plan, d.ahead)) {
      d.ahead = plan;
      await _save(journal, d);
    }
    return out;
  }

  @override
  Future<void> bringBack(JournalId journal, String exercise) async {
    final d = await (_days[journal] ??= _load(journal, DateTime.now()));
    d.passed.removeWhere((r) => r.$2 == exercise);
    await _save(journal, d);
  }
}

Map<String, int> _count(List<(String, String)> passed) {
  final out = <String, int>{};
  for (final (_, exercise) in passed) {
    out[exercise] = (out[exercise] ?? 0) + 1;
  }
  return out;
}

String _dayKey(DateTime t) => '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

class _Day {
  _Day(this.day, this.set, this.skipped, this.passed, this.ahead);
  final String day;
  final List<(String, String)> set;
  final Set<String> skipped;
  // the day and kind of every prompt swapped away
  final List<(String, String)> passed;
  // the first prompt and its reason for days to come
  Map<String, (String, String)> ahead;
}
