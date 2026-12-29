import 'dart:convert';

import 'package:drift/drift.dart' show Value, Variable;

import '../data/database/app_database.dart' show UserCompanion;
import 'journal.dart';

const goalCategories = {
  'Creative writing': ['creative_writing', 'narrative'],
  'Mindfulness': ['mindfulness', 'gratitude', 'joy'],
  'Processing emotions': [
    'emotional_processing',
    'coping',
    'self-compassion',
    'stress_management',
  ],
  'Personal growth': ['goals', 'growth', 'self-discovery', 'personal_growth'],
  'Relationships': ['relationships', 'forgiveness'],
};

class Profile {
  final String name;
  final int? age;
  final Set<String> goals;
  final bool configured;

  const Profile({
    this.name = '',
    this.age,
    this.goals = const {},
    this.configured = false,
  });
}

extension ProfileStorage on Journal {
  Future<Profile> loadProfile() async {
    final row = await (db.select(
      db.user,
    )..where((u) => u.id.equals(user))).getSingle();
    final settings = await db
        .customSelect(
          'SELECT goals FROM journal_profile WHERE user_id=?',
          variables: [Variable.withInt(user)],
        )
        .getSingleOrNull();
    return Profile(
      name: settings == null && row.name == 'User' ? '' : row.name,
      age: row.age,
      configured: settings != null,
      goals: settings == null
          ? <String>{}
          : (jsonDecode(settings.read<String>('goals')) as List)
                .cast<String>()
                .toSet(),
    );
  }

  Future<void> saveProfile(Profile value) async {
    await db.transaction(() async {
      await (db.update(db.user)..where((u) => u.id.equals(user))).write(
        UserCompanion(name: Value(value.name.trim()), age: Value(value.age)),
      );
      await db.customStatement(
        'INSERT OR REPLACE INTO journal_profile(user_id,goals) VALUES (?,?)',
        [user, jsonEncode(value.goals.toList())],
      );
    });
  }
}
