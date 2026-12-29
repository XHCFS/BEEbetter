import 'package:beebetter/data/database/app_database.dart';
import 'package:beebetter/journal/journal.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Upgrade the original schema without losing existing reflections',
    () async {
      final native = NativeDatabase.memory(
        setup: (sqlite) {
          sqlite.execute('''
        CREATE TABLE user(id INTEGER PRIMARY KEY, name TEXT NOT NULL, age INTEGER);
        CREATE TABLE prompts(id INTEGER PRIMARY KEY, content TEXT NOT NULL);
        CREATE TABLE records(id INTEGER PRIMARY KEY, created_at INTEGER NOT NULL,
          prompt_id INTEGER, input_type INTEGER NOT NULL, user_id INTEGER,
          title TEXT, content TEXT);
        CREATE TABLE moods(id INTEGER PRIMARY KEY, record_id INTEGER NOT NULL,
          mood INTEGER, source INTEGER NOT NULL);
        INSERT INTO user VALUES (1,'A',NULL);
        INSERT INTO prompts VALUES (1,'What changed?');
        INSERT INTO records VALUES (1,1735689600,1,0,1,NULL,'A new year');
        PRAGMA user_version=1;
      ''');
        },
      );
      final db = AppDatabase.forTesting(DatabaseConnection(native));
      addTearDown(db.close);
      final journal = Journal(db, 1);
      final entry = (await journal.entries()).single;
      expect(entry.heading, 'What changed?');
      expect(entry.record.content, 'A new year');
      expect(await journal.audio(1), isNull);
      expect((await journal.prompts()).single.id, 1);
    },
  );
}
