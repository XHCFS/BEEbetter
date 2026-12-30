import 'dart:io' show File;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../core/emotions.dart';
import '../../core/markdown.dart' show plainText;
import '../../design/bee.dart';
import '../../design/press.dart';
import '../../design/tokens.dart';
import '../../guide/guide.dart' show isHeavy;
import '../browser/browser.dart' show JournalItem;
import '../honeycomb/comb_index.dart' show moodTint;
import '../honeycomb/honeycomb.dart' show DayEntries, OpenReflection;

String? moodOf(EntrySummary e) => e.chosenMood ?? e.textMood ?? e.voiceMood;

const parts = ['Morning', 'Afternoon', 'Evening', 'Night'];
int partOf(DateTime t) => t.hour >= 5 && t.hour < 12
    ? 0
    : t.hour >= 12 && t.hour < 17
        ? 1
        : t.hour >= 17 && t.hour < 22
            ? 2
            : 3;

String _cap(String s) => s[0].toUpperCase() + s.substring(1);

// shortcut: English only, other languages would show their small words until they get a list of their own
final _small = {
  ...'about above after again against also although always another around away back because been before being below between '
          'both came cannot come could didn does doesn doing done don down during each else even ever every feel feeling feels felt '
          'few find first from gave get getting give goes going gone good got had has have having here hers herself himself into '
          'isn its itself just keep kept knew know last later least less let like liked little long look looked lot lots made make '
          'making many maybe might mine more most much must myself need needed never next nothing now off often once one only onto '
          'other others our ours over own past perhaps put quite rather really right said same saw say see seem seemed seems several '
          'should since some someone something sometimes soon still such take taken than that the their them then there these they '
          'thing things think thinking this those though thought through time times today together tomorrow tonight too took toward '
          'towards under until upon used using very want wanted was wasn way well went were what when where whether which while who '
          'whole whom whose why will wish with without won would yes yesterday yet you your yours yourself'
      .split(' '),
};

/// The words an entry is about: once each, without small words, feelings or the prompt's own.
Set<String> _topics(EntrySummary e) => {
  for (final m in RegExp(r"[\p{L}]{4,}", unicode: true).allMatches('${e.title} ${plainText(e.body)}'.toLowerCase()))
    if (!_small.contains(m[0]) && emotionOf(m[0]!) == null) m[0]!,
};

/// What the Insights tab shows, worked out from the entries alone.
class Findings {
  Findings(List<EntrySummary> all, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final local = [for (final e in all) (e, e.createdAt.toLocal())]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (e, t) in local) {
      final day = DateTime(t.year, t.month, t.day);
      final ago = today.difference(day).inDays;
      if (ago < 7) {
        week++;
        weekDays.add(day);
        words += '${e.title} ${plainText(e.body)}'.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      }
      final mood = moodOf(e);
      if (ago < 30 && mood != null) month[29 - ago] ??= mood;
      if (ago < 30) {
        for (final f in feelingsOf(mood)) {
          (felt[f] ??= []).add(e);
        }
      }
      if (ago < 30) hours[t.hour]++;
      if (ago < 28 && mood != null) {
        final half = ago < 14 ? now2 : before2;
        half.$1.add(mood);
        if (isHeavy(mood)) half.$2.add(mood);
      }
      if (ago < 90 && mood != null) {
        for (final w in _topics(e)) {
          final n = topics[w] ??= [0, 0];
          n[0]++;
          if (isHeavy(mood)) n[1]++;
        }
        moodDays++;
        if (isHeavy(mood)) heavyDays++;
      }
      weekdays[t.weekday - 1]++;
      if (mood != null) {
        moods[partOf(t)]++;
        if (isHeavy(mood)) heavy[partOf(t)]++;
      }
    }
    total = all.length;
  }

  int total = 0, week = 0, words = 0;
  final weekDays = <DateTime>{};
  // the newest mood of each of the last 30 days, oldest first, null where none was recorded
  final month = List<String?>.filled(30, null);
  final weekdays = List.filled(7, 0);
  final moods = List.filled(4, 0), heavy = List.filled(4, 0);

  /// The entries behind each feeling of the last 30 days.
  final felt = <String, List<EntrySummary>>{};
  final hours = List.filled(24, 0);
  // every mood and the heavy ones, for the last two weeks and the two before
  final now2 = (<String>[], <String>[]), before2 = (<String>[], <String>[]);
  // how many entries of the last 90 days hold a word, and how many of those were heavy
  final topics = <String, List<int>>{};
  int moodDays = 0, heavyDays = 0;

  List<MapEntry<String, List<EntrySummary>>> get feelings =>
      felt.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));

  String? get feltTakeaway {
    final top = feelings;
    final count = top.fold(0, (n, e) => n + e.value.length);
    if (count < 3) return null;
    if (top.length == 1) return 'Every mood you logged was ${top.first.key}.';
    if (top[0].value.length == top[1].value.length) return '${top.length} different feelings in 30 days.';
    return '${_cap(top.first.key)} came up most, out of ${top.length} different feelings.';
  }

  /// What moved between the last two weeks and the two before, or null when nothing clearly did.
  String? get changed {
    final (a, b) = (now2, before2);
    if (a.$1.length < 4 || b.$1.length < 4) return null;
    final shift = a.$2.length / a.$1.length - b.$2.length / b.$1.length;
    if (shift <= -.25) return 'The last two weeks felt lighter than the two before.';
    if (shift >= .25) return 'The last two weeks felt heavier than the two before. Go gently.';
    final counts = <String, int>{};
    for (final f in a.$1.expand(feelingsOf)) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
    final before = b.$1.expand(feelingsOf).toSet();
    final fresh = [for (final e in counts.entries) if (e.value >= 2 && !before.contains(e.key)) e.key];
    return fresh.isEmpty ? null : '${_cap(fresh.first)} showed up in the last two weeks, and not in the two before.';
  }

  /// Words that turn up clearly more on heavier days, or on lighter ones.
  List<String> wordsWith({required bool heavier}) {
    if (moodDays < 8) return const [];
    final usual = heavyDays / moodDays;
    final hits = [
      for (final MapEntry(key: w, value: n) in topics.entries)
        if (n[0] >= 3)
          if (n[1] / n[0] - usual case final d when heavier ? d >= .3 : d <= -.3) (w, d.abs() * n[0]),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final h in hits.take(6)) h.$1];
  }

  /// The hour most entries of the month start in, once a habit shows.
  int? get usualHour {
    final count = hours.reduce((a, b) => a + b);
    var top = 0;
    for (var h = 1; h < 24; h++) {
      if (hours[h] > hours[top]) top = h;
    }
    return count >= 6 && hours[top] * 5 >= count * 2 ? top : null;
  }

  bool get enough => total >= 3;

  String? get monthTakeaway {
    final known = month.whereType<String>().toList();
    if (known.length < 3) return null;
    final h = known.where(isHeavy).length;
    if (h * 2 > known.length) return 'More heavy days than light ones this month. Writing them down is already a way of looking after yourself.';
    if (h == 0) return 'No heavy days recorded this month.';
    return 'Mostly lighter days this month, with $h heavier ${h == 1 ? 'one' : 'ones'}.';
  }

  /// Names the part of the day whose entries are clearly heavier, once each part has a few moods.
  String? get partTakeaway {
    final shares = [for (var i = 0; i < 4; i++) if (moods[i] >= 3) (i, heavy[i] / moods[i])];
    if (shares.length < 2) return null;
    shares.sort((a, b) => b.$2.compareTo(a.$2));
    if (shares.first.$2 - shares.last.$2 < 0.3) return 'Your mood looks about the same whatever the time of day.';
    return '${parts[shares.first.$1]} entries tend to be heavier than ${parts[shares.last.$1].toLowerCase()} ones.';
  }

  String? get weekdayTakeaway {
    if (total < 5) return null;
    final most = weekdays.reduce((a, b) => a > b ? a : b);
    // 1 January 2024 was a Monday
    final top = [for (var i = 0; i < 7; i++) if (weekdays[i] == most) '${DateFormat('EEEE').format(DateTime(2024, 1, 1 + i))}s'];
    if (top.length > 2) return 'You write across the whole week.';
    return 'You write most on ${top.join(' and ')}.';
  }
}

class Insights extends StatelessWidget {
  const Insights({super.key, required this.rows, required this.now, required this.open, this.reminder, this.remindAt, this.voices, this.fit, this.bringBack});
  final List<EntrySummary> rows;
  final DateTime now;
  final OpenReflection open;
  final Future<List<File>> Function(EntryId id)? voices;

  /// How the daily prompts adapt, null while they are off.
  final PromptFit? fit;
  final void Function(String exercise)? bringBack;

  /// The reminder's minute of the day, null when reminders are off.
  final int? reminder;
  final void Function(int minute)? remindAt;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final f = Findings(rows, now);
    final scheme = Theme.of(context).colorScheme;
    Widget card(String title, Widget body, String? takeaway) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(), style: type.labelSmall?.copyWith(letterSpacing: 0.4, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              body,
              if (takeaway != null) ...[
                const SizedBox(height: 14),
                Text(takeaway, style: type.bodyMedium),
              ],
            ],
          ),
        ),
      ),
    );
    Widget number(int n, String label) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$n', style: type.headlineMedium),
          Text(label, style: type.bodySmall),
        ],
      ),
    );
    final lighter = f.wordsWith(heavier: false), heavier = f.wordsWith(heavier: true);
    Widget words(String label, List<String> found) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: type.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final w in found)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(16)),
                child: Text(w, style: type.bodyMedium),
              ),
          ],
        ),
      ],
    );
    // offered only when the habit and the reminder are clearly apart, around midnight included
    final hour = f.usualHour;
    final apart = hour == null || reminder == null ? 0 : (hour * 60 - reminder!).abs();
    final move = hour != null && remindAt != null && apart >= 90 && 1440 - apart >= 90;
    String clockOf(int h) => DateFormat.j().format(DateTime(2024, 1, 1, h));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
      children: [
        Text('Insights', style: type.headlineLarge),
        const SizedBox(height: 20),
        if (!f.enough)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Bee('write', size: 110),
                  const SizedBox(height: 12),
                  Text('Patterns appear after a few entries', style: type.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  Text(
                    '${3 - f.total} more ${3 - f.total == 1 ? 'entry' : 'entries'} to go. Everything here is worked out on this device.',
                    style: type.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          )
        else ...[
          card(
            'Last 7 days',
            Row(children: [number(f.week, f.week == 1 ? 'entry' : 'entries'), number(f.weekDays.length, f.weekDays.length == 1 ? 'day' : 'days'), number(f.words, 'words')]),
            null,
          ),
          card(
            'Mood, last 30 days',
            Row(
              children: [
                for (final m in f.month)
                  Expanded(
                    child: Container(
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final tint in {for (final f in feelingsOf(m)) moodTint(f)}) Expanded(child: ColoredBox(color: tint)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            f.changed ?? f.monthTakeaway,
          ),
          if (f.felt.isNotEmpty)
            card(
              'What you felt',
              Column(
                children: [
                  for (final MapEntry(key: mood, value: found) in f.feelings.take(6))
                    Press(
                      builder: (source) => InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => Navigator.of(source).push(
                          MaterialPageRoute<void>(
                            builder: (_) => DayEntries(
                              date: now,
                              feeling: mood,
                              entries: [for (final e in found) e.cell],
                              open: open,
                              voices: voices,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              SizedBox(width: 104, child: Text(_cap(mood), style: type.bodyMedium)),
                              Expanded(
                                child: LinearProgressIndicator(
                                  value: found.length / f.feelings.first.value.length,
                                  minHeight: 10,
                                  color: moodTint(mood),
                                  backgroundColor: Colors.transparent,
                                  borderRadius: BorderRadius.circular(5),
                                  semanticsLabel: '$mood, ${found.length} ${found.length == 1 ? 'time' : 'times'}',
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text('${found.length}', style: type.bodyMedium),
                              const SizedBox(width: 6),
                              Icon(CupertinoIcons.chevron_right, size: 14, color: scheme.onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              f.feltTakeaway,
            ),
          if (lighter.isNotEmpty || heavier.isNotEmpty)
            card(
              'What comes with it',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (lighter.isNotEmpty) words('On lighter days', lighter),
                  if (lighter.isNotEmpty && heavier.isNotEmpty) const SizedBox(height: 16),
                  if (heavier.isNotEmpty) words('On heavier days', heavier),
                ],
              ),
              'Words that turn up together with a mood. It doesn’t mean they cause it.',
            ),
          if (fit case final fit?) card('How your prompts adapt', _Fit(fit: fit, bringBack: bringBack), null),
          if (f.partTakeaway != null)
            card(
              'Time of day',
              Column(
                children: [
                  for (var i = 0; i < 4; i++)
                    if (f.moods[i] > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            SizedBox(width: 88, child: Text(parts[i], style: type.bodyMedium)),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: f.heavy[i] / f.moods[i],
                                minHeight: 8,
                                semanticsLabel: '${parts[i]} heavy share',
                              ),
                            ),
                          ],
                        ),
                      ),
                  Align(alignment: Alignment.centerLeft, child: Text('Share of heavy moods', style: type.bodySmall)),
                ],
              ),
              f.partTakeaway,
            ),
          if (f.weekdayTakeaway != null)
            card(
              'Days you write',
              SizedBox(
                height: 90,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Container(
                              height: 64 * f.weekdays[i] / f.weekdays.reduce((a, b) => a > b ? a : b),
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(color: BeeTheme.honey, borderRadius: BorderRadius.circular(4)),
                            ),
                            const SizedBox(height: 6),
                            Text('MTWTFSS'[i], style: type.labelSmall),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              f.weekdayTakeaway,
            ),
          if (move)
            card(
              'Your rhythm',
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('You usually write around ${clockOf(hour)}. A reminder at that time may fit you better.', style: type.bodyMedium),
                  const SizedBox(height: 14),
                  FilledButton.tonal(
                    onPressed: () => remindAt!(hour * 60),
                    child: Text('Remind me at ${clockOf(hour)}'),
                  ),
                ],
              ),
              null,
            ),
        ],
      ],
    );
  }
}


/// What the daily prompts have learnt about the writer, and what they do with it.
class _Fit extends StatelessWidget {
  const _Fit({required this.fit, this.bringBack});
  final PromptFit fit;
  final void Function(String exercise)? bringBack;

  // the packs name some exercises with their full method in brackets
  static String name(String exercise) => exercise.split(' (').first;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final kinds = fit.answered.entries.take(4).toList();
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Text(text, style: type.bodySmall),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Prompt depth ${fit.depth} of 5',
          child: Row(
            children: [
              for (var i = 1; i <= 5; i++)
                Expanded(
                  child: Container(
                    height: 10,
                    margin: EdgeInsets.only(right: i < 5 ? 4 : 0),
                    decoration: BoxDecoration(
                      color: i <= fit.depth ? BeeTheme.honey : scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          fit.gentle
              ? 'Kept light for now, since the last few days looked heavy.'
              : switch (fit.deeperIn) {
                  null => 'Prompts go as deep as they get. You’ve earned the hard questions.',
                  final n => 'Depth ${fit.depth} of 5. ${n == 1 ? 'One more day' : '$n more days'} of journaling opens deeper questions.',
                },
          style: type.bodyMedium,
        ),
        if (kinds.isNotEmpty) ...[
          label('What you answer, last 6 months'),
          for (final MapEntry(key: kind, value: n) in kinds)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text(name(kind), style: type.bodyMedium)),
                  const SizedBox(width: 12),
                  Text('$n', style: type.bodyMedium),
                ],
              ),
            ),
          if (fit.favourite case final f?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${name(f)} comes up more often, because you keep answering it.', style: type.bodyMedium),
            ),
        ],
        if (fit.resting.isNotEmpty) ...[
          label('Resting, because you often swap them'),
          for (final kind in fit.resting)
            Row(
              children: [
                Expanded(child: Text(name(kind), style: type.bodyMedium)),
                TextButton(
                  onPressed: () => bringBack?.call(kind),
                  style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 16)),
                  child: const Text('Bring back'),
                ),
              ],
            ),
        ],
      ],
    );
  }
}
