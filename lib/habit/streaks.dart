import 'package:material_ui/material_ui.dart';

import '../app/ports.dart';
import '../design/tokens.dart';

// Use local calendar components, so a daylight saving change costs no days.
int _day(DateTime date) {
  final d = date.toLocal();
  return DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}

typedef Streak = ({int days, int freezes, bool returning});
Streak streak(Iterable<DateTime> dates, DateTime today) {
  final now = _day(today);
  final days = dates.map(_day).where((d) => d <= now).toSet().toList()..sort();
  int count = 0, held = 0;
  int? last;
  void bridge(int gap) {
    if (gap > held) {
      count = 0;
      held = 0;
    } else {
      held -= gap;
    }
  }

  for (final d in days) {
    if (last != null) bridge(d - last - 1);
    count++;
    if (count % 7 == 0 && held < 2) held++;
    last = d;
  }
  if (last != null && last < now) bridge(now - last - 1);
  return (
    days: count,
    freezes: held,
    returning: last != null && now - last > 1,
  );
}

Iterable<DateTime> completedDays(List<EntrySummary> entries) sync* {
  final sets = <(int, String, int), Set<int>>{};
  for (final e in entries) {
    final s = e.step;
    if (s == null || s.slot < 0 || s.slot >= s.total) continue;
    final slots = sets.putIfAbsent((
      _day(e.createdAt),
      s.setId,
      s.total,
    ), () => {});
    if (slots.add(s.slot) && slots.length == s.total) yield e.createdAt;
  }
}

class StreakPanel extends StatelessWidget {
  const StreakPanel({
    super.key,
    required this.settings,
    required this.entries,
    required this.today,
  });
  final JournalSettings settings;
  final List<EntrySummary> entries;
  final DateTime today;
  @override
  Widget build(BuildContext context) {
    final journal = streak(entries.map((e) => e.createdAt), today);
    final prompts = streak(completedDays(entries), today);
    Widget badge(String name, Streak s, IconData icon) => Container(
      decoration: BoxDecoration(
        color: BeeTheme.honey.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(icon, size: 18),
            ),
            TextSpan(
              text: '  $name · ${s.days} ${s.days == 1 ? 'day' : 'days'}',
            ),
            if (s.freezes > 0)
              TextSpan(
                text:
                    ' · ${s.freezes} ${s.freezes == 1 ? 'freeze' : 'freezes'}',
              ),
          ],
        ),
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
    final milestone =
        settings.enabled(Habit.milestones) &&
        {1, 7, 30, 100, 365}.contains(journal.days) &&
        entries.any((e) => _day(e.createdAt) == _day(today));
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children:
          [
                if (settings.enabled(Habit.journal))
                  badge('Journal', journal, Icons.edit_outlined),
                if (settings.enabled(Habit.prompts))
                  badge('Sets', prompts, Icons.check_circle_outline),
                if (journal.returning && settings.enabled(Habit.journal))
                  const Text('Welcome back. One sentence is enough today.'),
                if (milestone)
                  Text(
                    "${settings.enabled(Habit.celebrations) ? '✦  ' : ''}${journal.days == 1 ? 'A day of writing.' : '${journal.days} days of writing.'}",
                  ),
              ]
              .map<Widget>(
                (w) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: w,
                ),
              )
              .toList(),
    );
  }
}
