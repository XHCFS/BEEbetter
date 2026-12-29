import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'app_database.g.dart';

// NOTE:
// To use the database elsewhere in the app:
// import 'package:beebetter/data/database/app_database.dart';
// final db = AppDatabase();

@DriftDatabase(
  tables: [
    User,
    Prompts,
    Records,
    Moods,
    PromptInteractions,
    UserAvoidedPrompts,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // The new constructor for Tests
  // This allows you to pass in NativeDatabase.memory() during testing
  AppDatabase.forTesting(DatabaseConnection super.connection);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _createAudio();
        await _createProfile();
      },
      onUpgrade: (m, from, to) async {
        // Both the original app and early prompting builds used version 1.
        for (final table in <TableInfo>[user, prompts]) {
          final name = table.actualTableName;
          final info = await customSelect('PRAGMA table_info("$name")').get();
          final existing = info.map((r) => r.read<String>('name')).toSet();
          for (final column in table.$columns) {
            if (existing.contains(column.$name)) continue;
            final definition = switch (column.$name) {
              'therapeutic_framework' => "TEXT NOT NULL DEFAULT 'reflection'",
              'difficulty_level' => 'INTEGER NOT NULL DEFAULT 1',
              _ => null,
            };
            if (definition == null) {
              await m.addColumn(table, column);
            } else {
              await customStatement(
                'ALTER TABLE "$name" ADD COLUMN "${column.$name}" $definition',
              );
            }
          }
        }
        final tables = (await customSelect(
          "SELECT name FROM sqlite_master WHERE type='table'",
        ).get()).map((r) => r.read<String>('name')).toSet();
        for (final table in <TableInfo>[
          promptInteractions,
          userAvoidedPrompts,
        ]) {
          if (!tables.contains(table.actualTableName)) {
            await m.createTable(table);
          }
        }
        await _createAudio();
        await _createProfile();
      },
    );
  }

  Future<void> _createProfile() => customStatement(
    'CREATE TABLE IF NOT EXISTS journal_profile ('
    'user_id INTEGER PRIMARY KEY REFERENCES user(id) ON DELETE CASCADE, '
    'goals TEXT NOT NULL)',
  );

  Future<void> _createAudio() => customStatement(
    'CREATE TABLE IF NOT EXISTS journal_audio ('
    'record_id INTEGER PRIMARY KEY REFERENCES records(id) ON DELETE CASCADE, '
    'wav BLOB NOT NULL)',
  );
}

/// Opens a persistent SQLite database file.
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    // Get the app's document directory (e.g., /data/user/0/com.example.app/app_flutter)
    final dbFolder = await getApplicationDocumentsDirectory();
    // Make sure the folder exists
    final file = File(p.join(dbFolder.path, 'beebetter.sqlite'));
    // Return a NativeDatabase that writes to that file
    return NativeDatabase(file);
  });
}
