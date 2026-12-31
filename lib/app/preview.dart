import 'dart:io';
import 'dart:async';

import 'package:local_auth/local_auth.dart';

import '../ai/speech.dart';
import '../core/backup.dart';
import 'ports.dart';
import 'packs.dart';

/// Session-only implementation for exercising the screens before integration.
/// The prompt examples are fixtures. Production selection belongs to Guide.
class Preview implements AppPorts, Journals, Guide {
  final _journals = <JournalId, JournalSettings>{};
  final _stores = <JournalId, PreviewStore>{};
  final _updates = StreamController<void>.broadcast();
  final _choices = <JournalId, List<int>>{};
  final _days = <JournalId, DateTime>{};
  final _setIds = <JournalId, String>{};
  int _revision = 0;
  int _next = 0;
  @override
  bool get temporary => true;
  @override
  Future<String?> readMood(String text) async => null;
  @override
  Future<String?> readVoiceMood(File wav) async => null;
  @override
  Speech? get speech => null;
  @override
  Backups? get backups => null;
  @override
  Future<List<EntryId>> related(String query, List<EntrySummary> among) async => const [];
  @override
  Journals get journals => this;
  @override
  Guide get guide => this;
  @override
  PreviewStore store(JournalId journal) =>
      _stores.putIfAbsent(journal, PreviewStore.new);
  @override
  Future<bool> authenticate() async {
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: 'Unlock this journal',
      );
    } catch (_) {
      return false;
    }
  }

  List<JournalInfo> get _list => [
    for (final row in _journals.entries) (id: row.key, settings: row.value),
  ];
  @override
  Stream<List<JournalInfo>> watch() async* {
    yield _list;
    yield* _updates.stream.map((_) => _list);
  }

  @override
  Future<JournalId> create(JournalSettings settings) async {
    final id = (++_next).toString();
    await update(id, settings);
    return id;
  }

  @override
  Future<void> update(JournalId id, JournalSettings settings) async {
    if (_journals[id]?.packIds != settings.packIds) _refresh(id);
    _journals[id] = settings;
    _updates.add(null);
  }

  @override
  Future<void> delete(JournalId id) async {
    _journals.remove(id);
    _choices.remove(id);
    _stores.remove(id)?.dispose();
    _updates.add(null);
  }

  @override
  Future<String> sessionNotes(JournalId journal, DateTime since) async {
    final entries = await store(journal).watch((text: '')).first;
    final notes = StringBuffer('Themes I want to discuss\n\n');
    for (final e in entries.where((e) => !e.createdAt.isBefore(since))) {
      notes.writeln(e.createdAt.toLocal().toString().split(' ').first);
      if (e.title.isNotEmpty) notes.writeln(e.title);
      if (e.chosenMood ?? e.textMood ?? e.voiceMood case final m?) notes.writeln(m);
      notes.writeln(e.body);
      notes.writeln();
    }
    return notes.toString();
  }

  @override
  Future<Routine> plan(JournalId journal, Examination answers) async {
    _refresh(journal);
    return (minutes: answers.minutes, goals: answers.goals);
  }

  static const examples = [
    'What is one small thing you noticed today?',
    'What would you like to remember about today?',
    'What took more energy than you expected?',
    'What would make tomorrow a little easier?',
    'What are you ready to leave here on the page?',
    'Which detail would you like to revisit?',
  ];
  final _packs = <String, PromptPack>{
    for (final g in Goal.values)
      g.name: PromptPack(
        id: g.name,
        name: g.label,
        author: 'BEEbetter',
        description: 'Sample pack for the design preview.',
        prompts: [examples[g.index % examples.length]],
        builtIn: true,
      ),
  };
  @override
  PackFiles? get files => null;
  @override
  Stream<List<PromptPack>> packs() async* {
    yield _packs.values.toList();
    yield* _updates.stream.map((_) => _packs.values.toList());
  }

  @override
  Future<void> savePack(PromptPack pack) async {
    if (_packs[pack.id]?.builtIn == true) throw StateError('Read only');
    _packs[pack.id] = pack;
    for (final j in _journals.keys.where(
      (id) => _journals[id]!.packIds.contains(pack.id),
    )) {
      _refresh(j);
    }
    _updates.add(null);
  }

  final _pool = <JournalId, List<({String text, String source})>>{};
  void _refresh(String id) {
    // Keep a started set stable until tomorrow.
    if (_stores[id]?._entries.values.any(
          (e) => e.step != null && e.step!.setId == _setIds[id],
        ) !=
        true) {
      _choices.remove(id);
    }
  }

  DailyPrompt _prompt(JournalId id, int offset) {
    final item = _pool[id]![offset];
    final i = offset;
    final picks = _choices[id]!;
    final minutes = _journals[id]!.answers.minutes;
    return (
      id: 'sample-$i',
      step: (
        setId: _setIds[id]!,
        slot: picks.indexOf(offset),
        total: picks.length,
      ),
      content: item.text,
      reason: 'Fits your $minutes-minute routine.',
      exercise: 'Free writing',
      source: item.source,
    );
  }

  @override
  Future<Map<String, String?>> ahead(JournalId journal) async => const {};
  @override
  Future<DailySet> today(JournalId journal) async {
    final settings = _journals[journal]!;
    if (!settings.enabled(Habit.daily)) return [];
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    if (_days[journal] != day) {
      _choices.remove(journal);
      _days[journal] = day;
    }
    if (!_choices.containsKey(journal)) {
      final active = [
        for (final id in settings.packIds)
          if (_packs.containsKey(id)) _packs[id]!,
      ].where((p) => p.weekdays.isEmpty || p.weekdays.contains(now.weekday));
      _pool[journal] = [
        for (var i = 0; i < 5; i++)
          for (final p in active)
            if (i < p.prompts.length) (text: p.prompts[i], source: p.name),
        for (final text in examples)
          if (!active.any((p) => p.prompts.contains(text)))
            (text: text, source: 'Preview prompt'),
      ];
      _setIds[journal] = '${day.toIso8601String()}-${++_revision}';
    }
    final count = switch (settings.answers.minutes) {
      1 => 1,
      15 => 5,
      10 => 3,
      _ => 2,
    };
    final picks = _choices.putIfAbsent(
      journal,
      () => List.generate(count, (i) => i),
    );
    return [for (final pick in picks) _prompt(journal, pick)];
  }

  @override
  Future<PromptFit> fit(JournalId journal) async =>
      (depth: 2, deeperIn: 7, gentle: false, answered: const <String, int>{}, favourite: null, resting: const <String>{});
  @override
  Future<void> bringBack(JournalId journal, String exercise) async {}
  @override
  Future<DailyPrompt> another(
    JournalId journal, {
    required PromptId skipped,
  }) async {
    final picks = _choices[journal]!;
    final position = picks.indexWhere((n) => _prompt(journal, n).id == skipped);
    if (position < 0) throw StateError('Unknown preview prompt');
    final replacement = List.generate(
      _pool[journal]!.length,
      (i) => i,
    ).firstWhere((i) => !picks.contains(i));
    picks[position] = replacement;
    return _prompt(journal, replacement);
  }

  void dispose() {
    _updates.close();
    for (final s in _stores.values) {
      s.dispose();
    }
  }
}

class PreviewStore implements JournalStore {
  final _entries = <EntryId, EntrySummary>{};
  final _updates = StreamController<void>.broadcast();
  @override
  Stream<List<EntrySummary>> watch(EntryQuery query) async* {
    List<EntrySummary> snapshot() => _entries.values.toList().reversed.toList();
    yield snapshot();
    yield* _updates.stream.map((_) => snapshot());
  }

  @override
  Future<EntrySummary> load(EntryId id) async => _entries[id]!;
  @override
  Future<EntryId> save(EntryDraft draft) async {
    final id = draft.id ?? _entries.length.toString();
    final old = _entries[id];
    _entries[id] = EntrySummary(
      id: id,
      createdAt: old?.createdAt ?? DateTime.now(),
      title: draft.title,
      body: draft.body,
      prompt: draft.prompt,
      step: draft.step,
      chosenMood: old?.chosenMood,
      textMood: old?.textMood,
      voiceMood: old?.voiceMood,
      type: old?.type ?? 'Text',
    );
    _updates.add(null);
    return id;
  }

  final _voices = <EntryId, List<File>>{};
  @override
  Future<String> attachVoice(EntryId id, File recording, {bool alone = false}) async {
    (_voices[id] ??= []).add(recording);
    if (alone) _entries[id] = _entries[id]!.withMood(type: 'Voice');
    _updates.add(null);
    return recording.path;
  }

  @override
  Future<List<File>> voicesOf(EntryId id) async => [...?_voices[id]];
  @override
  Future<void> remove(EntryId id) async {
    _entries.remove(id);
    _voices.remove(id);
    _updates.add(null);
  }

  @override
  Future<String> attachImage(EntryId id, File picture) async => throw UnsupportedError('Preview entries are not saved');
  @override
  Future<Directory?> folderOf(EntryId id) async => null;

  @override
  Future<void> setMood(EntryId id, {String? chosen, String? text, String? voice}) async {
    _entries[id] = _entries[id]!.withMood(chosen: chosen, text: text, voice: voice);
    _updates.add(null);
  }

  void dispose() => _updates.close();
}
