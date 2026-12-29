import 'dart:io';
import 'dart:typed_data';

import 'package:beebetter/data/database/app_database.dart' hide Mood;
import 'package:beebetter/data/database/tables.dart';
import 'package:beebetter/journal/journal.dart';
import 'package:beebetter/journal/suggestion.dart';
import 'package:beebetter/prompting_system/services/prompt_initalizer.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late Journal journal;
  setUp(() async {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    journal = Journal(
      db,
      await db.into(db.user).insert(UserCompanion.insert(name: 'A')),
    );
  });
  tearDown(() => db.close());

  test(
    'Load the actual prompt pack, complete once and revise the mood',
    () async {
      await PromptInitializationService(db).initializePromptsFromJson(
        await File('assets/prompts.json').readAsString(),
      );
      final prompts = await journal.prompts();
      expect(prompts, hasLength(50));
      final key = await journal.save(
        title: '',
        body: 'A new idea',
        prompt: prompts.first.id,
        mood: Mood.curious,
        suggested: true,
      );
      final entry = (await journal.entries()).single;
      expect(entry.suggested, isTrue);
      expect(entry.heading, prompts.first.content);
      expect(entry.matches('IDEA'), isTrue);
      await journal.save(
        id: key,
        title: 'Today',
        body: 'A better idea',
        prompt: prompts.first.id,
        mood: Mood.proud,
      );
      expect(await db.select(db.promptInteractions).get(), hasLength(1));
      expect(frequencies(await journal.entries()), {Mood.proud: 1});
      expect((await journal.entries()).single.suggested, isFalse);
    },
  );

  test('Audio, mood and record share ownership and deletion', () async {
    final wav = Uint8List.fromList([0, 1, 2, 3]);
    final key = await journal.save(
      title: '',
      body: '',
      wav: wav,
      mood: Mood.grateful,
    );
    final other = Journal(
      db,
      await db.into(db.user).insert(UserCompanion.insert(name: 'B')),
    );
    expect(await other.entries(), isEmpty);
    expect(await other.audio(key), isNull);
    await expectLater(other.remove(key), throwsStateError);
    await expectLater(
      other.save(id: key, title: '', body: 'test'),
      throwsStateError,
    );
    expect(await journal.audio(key), orderedEquals(wav));
    await journal.remove(key);
    expect(await journal.entries(), isEmpty);
    expect(await db.customSelect('SELECT * FROM journal_audio').get(), isEmpty);
    expect(await db.select(db.moods).get(), isEmpty);
  });

  test('Reject empty entries and malformed voice samples', () async {
    await expectLater(
      journal.save(title: 'Only a title', body: '  '),
      throwsArgumentError,
    );
    expect(() => readPcm(Uint8List(20)), throwsFormatException);
    expect(await journal.entries(), isEmpty);
  });
}
