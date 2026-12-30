import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../app/ports.dart';

/// Writes through a temporary file and a rename, so a crash leaves the old file or the new one, never half of one.
Future<void> writeAtomic(File file, String content) async {
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(content, flush: true);
  await tmp.rename(file.path);
}

/// Picture types an entry can hold.
const imageTypes = {'.jpg', '.jpeg', '.png', '.gif', '.webp', '.heic'};

/// Sortable ids: the creation time in base 36 plus a random tail, like `mj8z3k6q-4f2a`.
String newId([DateTime? at]) =>
    '${(at ?? DateTime.now()).microsecondsSinceEpoch.toRadixString(36)}-'
    '${Random.secure().nextInt(1 << 20).toRadixString(16).padLeft(5, '0')}';

String slug(String title) {
  final s = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return s.length > 40 ? s.substring(0, 40).replaceAll(RegExp(r'-+$'), '') : s;
}

/// The journals of one person, one folder each under `root/journals`.
class FileJournals implements Journals {
  FileJournals(this.root);
  final Directory root;
  final _changes = StreamController<void>.broadcast();
  Directory get _dir => Directory(p.join(root.path, 'journals'));
  File _settings(JournalId id) => File(p.join(_dir.path, id, 'journal.json'));

  Future<List<JournalInfo>> list() async {
    if (!await _dir.exists()) return [];
    final out = <JournalInfo>[];
    await for (final d in _dir.list()) {
      final f = File(p.join(d.path, 'journal.json'));
      if (d is! Directory || !await f.exists()) continue;
      try {
        out.add((id: p.basename(d.path), settings: settingsFromJson(jsonDecode(await f.readAsString()))));
      } catch (_) {
        // a damaged settings file hides that journal rather than every journal
      }
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  @override
  Stream<List<JournalInfo>> watch() async* {
    yield await list();
    yield* _changes.stream.asyncMap((_) => list());
  }

  @override
  Future<JournalId> create(JournalSettings settings) async {
    final id = newId();
    await update(id, settings);
    return id;
  }

  @override
  Future<void> update(JournalId id, JournalSettings settings) async {
    await writeAtomic(_settings(id), const JsonEncoder.withIndent('  ').convert(settingsToJson(settings)));
    _changes.add(null);
  }

  @override
  Future<void> delete(JournalId id) async {
    _stores.remove(id);
    final d = Directory(p.join(_dir.path, id));
    if (await d.exists()) await d.delete(recursive: true);
    _changes.add(null);
  }

  final _stores = <JournalId, FileJournalStore>{};

  /// The one store of a journal, shared by everything that asks, so its files are read once.
  FileJournalStore store(JournalId id) => _stores.putIfAbsent(id, () => FileJournalStore(Directory(p.join(_dir.path, id))));

  // shortcut: the whole zip is built in memory, fine for years of text; stream it once voice notes get large
  @override
  Future<List<int>> export(JournalId id) async {
    final dir = Directory(p.join(_dir.path, id));
    final zip = Archive();
    await for (final f in dir.list(recursive: true)) {
      if (f is File && !p.basename(f.path).endsWith('.tmp')) {
        zip.addFile(ArchiveFile.bytes(p.relative(f.path, from: dir.path), await f.readAsBytes()));
      }
    }
    return ZipEncoder().encode(zip);
  }
}

Map<String, Object?> settingsToJson(JournalSettings s) => {
  'name': s.name,
  'plain': s.plain,
  'locked': s.locked,
  'reminder': s.reminder,
  'evening': s.evening,
  'habits': [for (final h in s.habits) h.name],
  'packs': s.packIds.toList(),
  'examination': {
    'goals': [for (final g in s.answers.goals) g.name],
    'baseline': s.answers.baseline,
    'minutes': s.answers.minutes,
    'time': s.answers.time,
    'mode': s.answers.mode,
  },
};

JournalSettings settingsFromJson(Object? json) {
  if (json is! Map) throw const FormatException('journal.json is not an object');
  final e = json['examination'] is Map ? json['examination'] as Map : const {};
  T? pick<T extends Enum>(List<T> values, Object? name) => values.where((v) => v.name == name).firstOrNull;
  return JournalSettings(
    json['name'] as String? ?? 'Journal',
    plain: json['plain'] == true,
    locked: json['locked'] == true,
    reminder: json['reminder'] as int? ?? 540,
    evening: json['evening'] as int?,
    habits: {for (final n in json['habits'] as List? ?? const []) ?pick(Habit.values, n)},
    packIds: {for (final n in json['packs'] as List? ?? const []) '$n'},
    answers: Examination(
      goals: {for (final n in e['goals'] as List? ?? const []) ?pick(Goal.values, n)},
      baseline: (e['baseline'] as List?)?.cast<int>(),
      minutes: e['minutes'] as int? ?? 5,
      time: e['time'] as String?,
      mode: e['mode'] as String?,
    ),
  );
}

/// The sound of [note] before its background was turned down, kept only until its words are written out.
/// Cleaned speech is nicer to hear, but whisper makes more mistakes on it when the room was loud.
/// It never enters a journal: it stays in the phone's folder for temporary files, [temp], which is cleared at the next start.
File asHeard(File note, Directory temp) => File(p.join(temp.path, 'bee-heard-${p.basename(note.path)}'));

/// Every entry under [folder] with its path, read in the background as a long journal would freeze the screen.
Future<List<(String, EntrySummary)>> readEntries(String folder) => Isolate.run(() {
  final dir = Directory(folder);
  final out = <(String, EntrySummary)>[];
  if (!dir.existsSync()) return out;
  for (final f in dir.listSync(recursive: true)) {
    if (f is! File || p.basename(f.path) != 'entry.md') continue;
    try {
      out.add((f.path, parseEntry(f.readAsStringSync())));
    } catch (_) {
      // a damaged entry stays on disk untouched and is skipped
    }
  }
  return out;
});

/// The entries of one journal, each a folder `YYYY/MM/DD/<time>_<slug>/` holding `entry.md`.
/// Entries are read once into memory and kept in step with every save.
class FileJournalStore implements JournalStore {
  FileJournalStore(this.dir);
  final Directory dir;
  final _changes = StreamController<void>.broadcast();
  Future<Map<EntryId, (File, EntrySummary)>>? _loaded;

  Future<Map<EntryId, (File, EntrySummary)>> _entries() => _loaded ??= _scan();

  Future<Map<EntryId, (File, EntrySummary)>> _scan() async => {
    for (final (path, e) in await readEntries(dir.path)) e.id: (File(path), e),
  };

  @override
  Stream<List<EntrySummary>> watch(EntryQuery query) async* {
    Future<List<EntrySummary>> snapshot() async {
      final words = query.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
      final list = [
        for (final (_, e) in (await _entries()).values)
          if (words.isEmpty || words.every('${e.title}\n${e.body}\n${e.prompt ?? ''}\n${e.chosenMood ?? ''}'.toLowerCase().contains)) e,
      ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    }

    yield await snapshot();
    yield* _changes.stream.asyncMap((_) => snapshot());
  }

  @override
  Future<EntrySummary> load(EntryId id) async {
    final hit = (await _entries())[id];
    if (hit == null) throw StateError('No entry $id');
    return hit.$2;
  }

  @override
  Future<EntryId> save(EntryDraft draft) async {
    final entries = await _entries();
    final old = draft.id == null ? null : entries[draft.id];
    final now = DateTime.now();
    final created = old?.$2.createdAt ?? now;
    final e = EntrySummary(
      id: old?.$2.id ?? newId(now),
      createdAt: created,
      title: draft.title,
      body: draft.body,
      prompt: draft.prompt,
      step: draft.step,
      chosenMood: old?.$2.chosenMood,
      voiceMood: old?.$2.voiceMood,
      textMood: old?.$2.textMood,
      type: old?.$2.type ?? 'Text',
    );
    final file = old?.$1 ?? File(p.join(dir.path, _folder(created, draft.title), 'entry.md'));
    await writeAtomic(file, formatEntry(e, edited: now));
    entries[e.id] = (file, e);
    _changes.add(null);
    return e.id;
  }

  @override
  Future<void> setMood(EntryId id, {String? chosen, String? text, String? voice}) async {
    final entries = await _entries();
    final (file, old) = entries[id] ?? (throw StateError('No entry $id'));
    final e = old.withMood(chosen: chosen, text: text, voice: voice);
    await writeAtomic(file, formatEntry(e, edited: DateTime.now()));
    entries[id] = (file, e);
    _changes.add(null);
  }

  @override
  Future<String> attachVoice(EntryId id, File recording, {bool alone = false}) async {
    final entries = await _entries();
    final (file, old) = entries[id] ?? (throw StateError('No entry $id'));
    final name = 'voice/${DateTime.now().microsecondsSinceEpoch}.wav';
    final target = File(p.join(file.parent.path, name));
    await target.parent.create(recursive: true);
    try {
      await recording.rename(target.path);
    } on FileSystemException {
      // a recording in another file system can't be renamed into place
      await recording.copy(target.path);
      await recording.delete();
    }
    // the words can be read from the note too, so this one may get lost on the way
    final heard = asHeard(recording, recording.parent);
    if (await heard.exists()) await heard.rename(asHeard(target, recording.parent).path).catchError((_) => heard);
    if (alone && old.type != 'Voice') {
      final e = old.withMood(type: 'Voice');
      await writeAtomic(file, formatEntry(e, edited: DateTime.now()));
      entries[id] = (file, e);
    }
    _changes.add(null);
    return name;
  }

  // takes only what the app put there, so anything else kept in the folder survives
  @override
  Future<void> remove(EntryId id) async {
    final hit = (await _entries())[id];
    if (hit == null) return;
    final folder = hit.$1.parent;
    await hit.$1.delete();
    (await _entries()).remove(id);
    _changes.add(null);
    for (final name in ['voice', 'images']) {
      final d = Directory(p.join(folder.path, name));
      if (await d.exists()) await d.delete(recursive: true);
    }
    final legacy = File(p.join(folder.path, 'voice.wav'));
    if (await legacy.exists()) await legacy.delete();
    if (folder.path != dir.path && await folder.list().isEmpty) await folder.delete();
  }

  @override
  Future<String> attachImage(EntryId id, File picture) async {
    final hit = (await _entries())[id] ?? (throw StateError('No entry $id'));
    final ext = p.extension(picture.path).toLowerCase();
    if (!imageTypes.contains(ext)) throw ArgumentError('Not a picture: $ext');
    final name = 'images/${DateTime.now().microsecondsSinceEpoch}$ext';
    final target = File(p.join(hit.$1.parent.path, name));
    await target.parent.create(recursive: true);
    await picture.copy(target.path);
    return name;
  }

  @override
  Future<Directory?> folderOf(EntryId id) async => (await _entries())[id]?.$1.parent;

  @override
  Future<List<File>> voicesOf(EntryId id) async {
    final hit = (await _entries())[id];
    if (hit == null) return const [];
    final folder = hit.$1.parent.path;
    // entries made before several notes per entry kept a single voice.wav
    final legacy = File(p.join(folder, 'voice.wav'));
    final dir = Directory(p.join(folder, 'voice'));
    final notes = await dir.exists()
        ? (await dir.list().where((f) => f is File && f.path.endsWith('.wav')).cast<File>().toList())
        : <File>[];
    notes.sort((a, b) => a.path.compareTo(b.path));
    return [if (await legacy.exists()) legacy, ...notes];
  }

  static String _folder(DateTime t, String title) {
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${t.year}-${two(t.month)}-${two(t.day)}T${two(t.hour)}-${two(t.minute)}-${two(t.second)}';
    final s = slug(title);
    return p.join('${t.year}', two(t.month), two(t.day), s.isEmpty ? stamp : '${stamp}_$s');
  }
}

String formatEntry(EntrySummary e, {required DateTime edited}) {
  String q(String s) => jsonEncode(s); // JSON strings are valid YAML scalars
  final b = StringBuffer('---\n')
    ..writeln('id: ${e.id}')
    ..writeln('created: ${e.createdAt.toIso8601String()}')
    ..writeln('edited: ${edited.toIso8601String()}')
    ..writeln('type: ${e.type}');
  if (e.title.isNotEmpty) b.writeln('title: ${q(e.title)}');
  if (e.prompt != null) b.writeln('prompt: ${q(e.prompt!)}');
  if (e.step case final s?) b.writeln('step: {set: ${q(s.setId)}, slot: ${s.slot}, total: ${s.total}}');
  if (e.chosenMood != null || e.voiceMood != null || e.textMood != null) {
    b.writeln('mood:');
    if (e.chosenMood != null) b.writeln('  chosen: ${e.chosenMood}');
    if (e.voiceMood != null) b.writeln('  voice: ${e.voiceMood}');
    if (e.textMood != null) b.writeln('  text: ${e.textMood}');
  }
  b
    ..writeln('---')
    ..write(e.body);
  return b.toString();
}

EntrySummary parseEntry(String text) {
  final m = RegExp(r'^---\n([\s\S]*?)\n---\n?').firstMatch(text);
  if (m == null) throw const FormatException('entry.md has no front matter');
  final Object? meta;
  try {
    meta = loadYaml(m.group(1)!);
  } on YamlException catch (e) {
    throw FormatException('entry.md front matter: ${e.message}');
  }
  if (meta is! Map || meta['id'] == null || meta['created'] == null) {
    throw const FormatException('entry.md lacks id or created');
  }
  final mood = meta['mood'] is Map ? meta['mood'] as Map : const {};
  final step = meta['step'] is Map ? meta['step'] as Map : null;
  return EntrySummary(
    id: '${meta['id']}',
    createdAt: DateTime.parse('${meta['created']}'),
    title: meta['title'] as String? ?? '',
    body: text.substring(m.end),
    prompt: meta['prompt'] as String?,
    step: step == null ? null : (setId: '${step['set']}', slot: step['slot'] as int, total: step['total'] as int),
    chosenMood: mood['chosen'] as String?,
    voiceMood: mood['voice'] as String?,
    textMood: mood['text'] as String?,
    type: meta['type'] as String? ?? 'Text',
  );
}
