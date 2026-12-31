import 'dart:io';

import '../ai/speech.dart';
import '../core/backup.dart';

import 'packs.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Temporary presentation contracts. Replace these via adapters when the
/// implementations under core/ and guide/ are available.
typedef JournalId = String;
typedef EntryId = String;
typedef PromptId = String;

enum Goal {
  feelings('Understand my feelings'),
  calm('Feel calmer'),
  cope('Get through something hard'),
  gratitude('Feel more grateful'),
  clarity('Think through decisions'),
  progress('Reach a personal goal'),
  kindness('Be kinder to myself'),
  creative('Be more creative');

  const Goal(this.label);
  final String label;
}

class Examination {
  final Set<Goal> goals;
  final List<int>? baseline;
  final int minutes;
  final String? time;
  final String? mode;
  const Examination({
    this.goals = const {},
    this.baseline,
    this.minutes = 5,
    this.time,
    this.mode,
  });
  int? get wellBeing => baseline?.fold<int>(0, (sum, item) => sum + item * 4);
}

enum Habit {
  daily('Daily sets', 'Offer one to five prompts each day.'),
  journal('Journal streak', 'Count days with any entry.'),
  prompts('Prompt streak', 'Count days with a finished set.'),
  reminders('Reminders', 'Invite me to write at a time I choose.'),
  milestones('Milestones', 'Mark writing milestones on Today.'),
  celebrations('Celebrations', 'Show a little extra joy at milestones.');

  const Habit(this.title, this.description);
  final String title, description;
}

class JournalSettings {
  final int reminder;
  final int? evening;
  final Set<Habit> habits;
  final Set<String> packIds;
  bool enabled(Habit h) =>
      !plain &&
      habits.contains(h) &&
      (h != Habit.prompts || habits.contains(Habit.daily)) &&
      (h != Habit.celebrations || habits.contains(Habit.milestones));

  JournalSettings copyWith({
    bool? plain,
    int? reminder,
    int? evening,
    bool clearEvening = false,
    bool? locked,
    Set<Habit>? habits,
    Set<String>? packIds,
  }) => JournalSettings(
    name,
    plain: plain ?? this.plain,
    reminder: reminder ?? this.reminder,
    evening: clearEvening ? null : evening ?? this.evening,
    locked: locked ?? this.locked,
    answers: answers,
    habits: habits ?? this.habits,
    packIds: packIds ?? this.packIds,
  );

  const JournalSettings(
    this.name, {
    this.plain = false,
    this.reminder = 540,
    this.evening,
    this.habits = const {
      Habit.daily,
      Habit.journal,
      Habit.prompts,
      Habit.milestones,
      Habit.celebrations,
    },
    this.packIds = const {},
    this.locked = false,
    this.answers = const Examination(),
  });
  final String name;
  final bool plain;
  final bool locked;
  final Examination answers;
}

typedef JournalInfo = ({JournalId id, JournalSettings settings});
typedef SetStep = ({String setId, int slot, int total});
typedef DailyPrompt = ({
  SetStep step,
  PromptId id,
  String content,
  String reason,
  String exercise,
  String source,
});
typedef DailySet = List<DailyPrompt>;
typedef Routine = ({int minutes, Set<Goal> goals});
typedef EntryQuery = ({String text});

class EntrySummary {
  const EntrySummary({
    required this.id,
    required this.createdAt,
    required this.title,
    required this.body,
    this.prompt,
    this.step,
    this.chosenMood,
    this.voiceMood,
    this.textMood,
    this.type = 'Text',
  });
  final EntryId id;
  final DateTime createdAt;
  final String title, body, type;
  final SetStep? step;
  final String? prompt, chosenMood, voiceMood, textMood;

  /// A copy with the given moods replaced; a mood left out keeps its value.
  EntrySummary withMood({String? chosen, String? text, String? voice, String? type}) => EntrySummary(
    id: id,
    createdAt: createdAt,
    title: title,
    body: body,
    prompt: prompt,
    step: step,
    chosenMood: chosen ?? chosenMood,
    textMood: text ?? textMood,
    voiceMood: voice ?? voiceMood,
    type: type ?? this.type,
  );
}

typedef EntryDraft = ({
  EntryId? id,
  String title,
  String body,
  String? prompt,
  SetStep? step,
});

abstract interface class Journals {
  Stream<List<JournalInfo>> watch();
  Future<JournalId> create(JournalSettings settings);
  Future<void> update(JournalId id, JournalSettings settings);
  Future<void> delete(JournalId id);
}

/// How the daily prompts fit the writer right now, the same facts the daily set is picked from.
///
/// [depth] is the hardest prompt offered, 1 to 5, and [deeperIn] the days of journaling until the next step.
/// [answered] counts the kinds of prompt answered in the last six months.
/// [resting] holds kinds that come up less because they were mostly swapped away.
typedef PromptFit = ({
  int depth,
  int? deeperIn,
  bool gentle,
  Map<String, int> answered,
  String? favourite,
  Set<String> resting,
});

abstract interface class Guide implements PackLibrary {
  Future<String> sessionNotes(JournalId journal,DateTime since);
  Future<Routine> plan(JournalId journal, Examination answers);
  Future<DailySet> today(JournalId journal);
  Future<DailyPrompt> another(JournalId journal, {required PromptId skipped});
  Future<PromptFit> fit(JournalId journal);

  /// The first prompt of today and of each of the next six days, by dates like 2026-12-31.
  /// Those days then begin with it. Today's is the next one to answer, null when the set is finished.
  Future<Map<String, String?>> ahead(JournalId journal);

  /// Lets a resting kind of prompt come up as before.
  Future<void> bringBack(JournalId journal, String exercise);
}

abstract interface class JournalStore {
  Stream<List<EntrySummary>> watch(EntryQuery query);
  Future<EntrySummary> load(EntryId id);
  Future<EntryId> save(EntryDraft draft);
  Future<void> setMood(EntryId id, {String? chosen, String? text, String? voice});

  /// Moves a finished recording into the entry and returns the path to write in its Markdown,
  /// like `voice/1735600000.wav`. With [alone] the entry is marked as a voice-only entry.
  Future<String> attachVoice(EntryId id, File recording, {bool alone = false});

  /// Deletes an entry with its voice notes and pictures.
  Future<void> remove(EntryId id);

  /// The entry's voice notes, oldest first.
  Future<List<File>> voicesOf(EntryId id);

  /// Copies a picture into the entry and returns the path to write in its Markdown, like `images/1735600000.jpg`.
  Future<String> attachImage(EntryId id, File picture);

  /// The entry's folder, where its pictures live, or null where entries are not files.
  Future<Directory?> folderOf(EntryId id);
}

abstract interface class AppPorts {
  Journals get journals;
  Guide get guide;
  JournalStore store(JournalId journal);
  Future<bool> authenticate();
  bool get temporary;

  /// The mood the written words suggest, read on the device; null when it can't tell.
  Future<String?> readMood(String text);

  /// How a 16 kHz mono WAV recording sounds, read on the device; null when unsure.
  Future<String?> readVoiceMood(File wav);

  /// Ids of [among] close in meaning to [query], closest first, worked out on the device.
  Future<List<EntryId>> related(String query, List<EntrySummary> among);

  /// On-device transcription, or null where it isn't offered.
  Speech? get speech;

  /// Backups to a file or a server of one's own, or null where nothing is kept.
  Backups? get backups;
}

final portsProvider = Provider<AppPorts>(
  (_) => throw StateError('Install app adapters'),
);
final journalsProvider = StreamProvider(
  (ref) => ref.watch(portsProvider).journals.watch(),
);
final entriesProvider = StreamProvider.autoDispose
    .family<List<EntrySummary>, JournalId>(
      (ref, id) => ref.watch(portsProvider).store(id).watch((text: '')),
    );
// worked out again with every new entry, so the page never lags behind what was just answered
final fitProvider = FutureProvider.autoDispose.family<PromptFit, JournalId>((ref, id) {
  ref.watch(entriesProvider(id));
  return ref.watch(portsProvider).guide.fit(id);
});
final dailyProvider = FutureProvider.autoDispose.family<DailySet, JournalId>(
  (ref, id) => ref.watch(portsProvider).guide.today(id),
);
