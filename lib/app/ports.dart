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

class JournalSettings {
  const JournalSettings(
    this.name, {
    this.plain = false,
    this.locked = false,
    this.answers = const Examination(),
  });
  final String name;
  final bool plain;
  final bool locked;
  final Examination answers;
}

typedef JournalInfo = ({JournalId id, JournalSettings settings});
typedef DailyPrompt = ({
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
    this.chosenMood,
    this.voiceMood,
    this.textMood,
    this.type = 'Text',
  });
  final EntryId id;
  final DateTime createdAt;
  final String title, body, type;
  final String? prompt, chosenMood, voiceMood, textMood;
}

typedef EntryDraft = ({EntryId? id, String title, String body, String? prompt});

abstract interface class Journals {
  Stream<List<JournalInfo>> watch();
  Future<JournalId> create(JournalSettings settings);
  Future<void> update(JournalId id, JournalSettings settings);
  Future<void> delete(JournalId id);
}

abstract interface class Guide {
  Future<Routine> plan(JournalId journal, Examination answers);
  Future<DailySet> today(JournalId journal);
  Future<DailyPrompt> another(JournalId journal, {required PromptId skipped});
}

abstract interface class JournalStore {
  Stream<List<EntrySummary>> watch(EntryQuery query);
  Future<EntrySummary> load(EntryId id);
  Future<EntryId> save(EntryDraft draft);
}

abstract interface class AppPorts {
  Journals get journals;
  Guide get guide;
  JournalStore store(JournalId journal);
  Future<bool> authenticate();
  bool get temporary;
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
final dailyProvider = FutureProvider.autoDispose.family<DailySet, JournalId>(
  (ref, id) => ref.watch(portsProvider).guide.today(id),
);
