import 'profile.dart';


import 'package:drift/drift.dart';

import '../data/database/app_database.dart' as data;
import '../data/database/tables.dart';
import '../prompting_system/services/adaptation_system.dart';
import '../prompting_system/services/prompt_selection_system.dart';

class Entry {
  final data.Record record;
  final data.Prompt? prompt;
  final Mood? mood;
  final bool suggested;
  const Entry(this.record, this.prompt, this.mood, this.suggested);

  bool get voice => record.inputType == InputType.voice.index;
  String get heading =>
      record.title ?? prompt?.content ?? (voice ? 'Voice note' : 'Reflection');
  bool matches(String query) =>
      [heading, prompt?.content, record.content, mood?.name]
          .whereType<String>()
          .any((v) => v.toLowerCase().contains(query.trim().toLowerCase()));
}

class Journal {
  final data.AppDatabase db;
  final int user;
  Journal(this.db, this.user);

  Future<List<Entry>> entries() => db.transaction(() async {
    final records =
        await (db.select(db.records)
              ..where((r) => r.userId.equals(user))
              ..orderBy([
                (r) => OrderingTerm.desc(r.createdAt),
                (r) => OrderingTerm.desc(r.id),
              ]))
            .get();
    final prompts = {
      for (final p in await db.select(db.prompts).get()) p.id: p,
    };
    final moods = <int, data.Mood>{};
    final query = db.select(db.moods).join([
      innerJoin(db.records, db.records.id.equalsExp(db.moods.recordId)),
    ])..where(db.records.userId.equals(user));
    for (final row in await query.get()) {
      final m = row.readTable(db.moods);
      if (m.mood == null || m.mood! < 0 || m.mood! >= Mood.values.length) {
        continue;
      }
      if (m.source == MoodSource.user.index || !moods.containsKey(m.recordId)) {
        moods[m.recordId] = m;
      }
    }
    return records.map((r) {
      final m = moods[r.id];
      return Entry(
        r,
        prompts[r.promptId],
        m == null ? null : Mood.values[m.mood!],
        m?.source == MoodSource.ai.index,
      );
    }).toList();
  });

  Future<Uint8List?> audio(int id) async {
    final row = await db
        .customSelect(
          'SELECT wav FROM journal_audio JOIN records ON record_id=records.id '
          'WHERE record_id=? AND user_id=?',
          variables: [Variable.withInt(id), Variable.withInt(user)],
        )
        .getSingleOrNull();
    return row?.read<Uint8List>('wav');
  }

  Future<List<data.Prompt>> prompts() async {
    await AdaptationService(db).runAdaptation(user);
    final profile = await loadProfile();
    final ranked = await PromptSelectionSystem(db).rankPromptsForUser(
      userId: user,
      goalCategories: profile.goals.expand(
        (goal) => goalCategories[goal] ?? const <String>[],
      ),
    );
    return ranked.map((p) => p.prompt).toList();
  }

  Future<int> interact(int prompt, {required bool completed}) => db
      .into(db.promptInteractions)
      .insert(
        data.PromptInteractionsCompanion.insert(
          userId: user,
          promptId: prompt,
          completed: completed,
          skipped: !completed,
        ),
      );

  Future<int> save({
    int? id,
    int? prompt,
    required String title,
    required String body,
    Uint8List? wav,
    Mood? mood,
    bool suggested = false,
  }) => db.transaction(() async {
    if (body.trim().isEmpty && wav == null) throw ArgumentError('Empty entry');
    final values = data.RecordsCompanion(
      title: Value(title.trim().isEmpty ? null : title.trim()),
      content: Value(body.trim().isEmpty ? null : body.trim()),
      inputType: Value((wav == null ? InputType.text : InputType.voice).index),
      promptId: Value(prompt),
      userId: Value(user),
    );
    final int key;
    if (id == null) {
      key = await db.into(db.records).insert(values);
      if (prompt != null) await interact(prompt, completed: true);
    } else {
      key = id;
      final count = await (db.update(
        db.records,
      )..where((r) => r.id.equals(key) & r.userId.equals(user))).write(values);
      if (count != 1) throw StateError('Entry unavailable');
      await _clearDetails(key);
    }
    if (wav != null) {
      await db.customStatement('INSERT INTO journal_audio VALUES (?,?)', [
        key,
        wav,
      ]);
    }
    if (mood != null) {
      await db
          .into(db.moods)
          .insert(
            data.MoodsCompanion.insert(
              recordId: key,
              mood: Value(mood.index),
              source: Value(
                (suggested ? MoodSource.ai : MoodSource.user).index,
              ),
            ),
          );
    }
    return key;
  });

  Future<void> _clearDetails(int key) async {
    await db.customStatement('DELETE FROM journal_audio WHERE record_id=?', [
      key,
    ]);
    await (db.delete(db.moods)..where((m) => m.recordId.equals(key))).go();
  }

  Future<void> remove(int id) => db.transaction(() async {
    final record = await (db.select(
      db.records,
    )..where((r) => r.id.equals(id) & r.userId.equals(user))).getSingle();
    await _clearDetails(record.id);
    await (db.delete(db.records)..where((r) => r.id.equals(id))).go();
  });
}

Map<Mood, int> frequencies(Iterable<Entry> entries) {
  final totals = <Mood, int>{};
  for (final entry in entries) {
    final mood = entry.mood;
    if (mood != null) totals[mood] = (totals[mood] ?? 0) + 1;
  }
  return totals;
}
