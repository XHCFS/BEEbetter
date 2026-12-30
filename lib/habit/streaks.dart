import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../app/ports.dart';
import '../design/bee.dart';
import '../design/motion.dart';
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
    final type = Theme.of(context).textTheme;
    Widget stat(String label, Streak s, IconData icon) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: s.days > 0 ? BeeTheme.honey : type.bodySmall?.color,
              ),
              const SizedBox(width: 6),
              _Pop(
                value: s.days,
                child: Text(
                  '${s.days}',
                  style: type.headlineMedium?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            s.freezes > 0
                ? '$label · ${s.freezes} ${s.freezes == 1 ? 'freeze' : 'freezes'}'
                : label,
            style: type.bodySmall,
          ),
        ],
      ),
    );
    final milestone =
        settings.enabled(Habit.milestones) &&
        {1, 7, 30, 100, 365}.contains(journal.days) &&
        // a streak that starts over is not a first day
        (journal.days > 1 || entries.every((e) => _day(e.createdAt) == _day(today))) &&
        entries.any((e) => _day(e.createdAt) == _day(today));
    final note = [
      if (journal.returning && settings.enabled(Habit.journal))
        'Welcome back. One sentence is enough today.',
      if (milestone)
        "${settings.enabled(Habit.celebrations) ? '✦  ' : ''}${journal.days == 1 ? 'Your first day of writing.' : '${journal.days} days of writing.'}",
    ];
    final stats = [
      if (settings.enabled(Habit.journal))
        stat('Day streak', journal, CupertinoIcons.flame_fill),
      // a zero beside a live day streak reads as a miss, so the set streak shows once it has started
      if (settings.enabled(Habit.prompts) &&
          (prompts.days > 0 || journal.days == 0))
        stat('Set streak', prompts, CupertinoIcons.checkmark_seal_fill),
    ];
    if (stats.isEmpty && note.isEmpty) return const SizedBox.shrink();
    // zeros on day one read like a score already lost, so a new journal gets a welcome instead
    final Widget card;
    if (entries.isEmpty && stats.isNotEmpty) {
      card = Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your streak starts with one entry', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'A sentence counts. Each week you keep it earns a freeze for a day you miss.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Bee('streak', size: 84),
              ],
            ),
          ),
        ),
      );
    } else {
      card = Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stats.isNotEmpty)
                  Row(
                    children: [
                      ...stats,
                      if (journal.days > 0) const Bee('streak', size: 72),
                    ],
                  ),
                for (final n in note) ...[
                  if (stats.isNotEmpty) const SizedBox(height: 12),
                  Text(n, style: type.bodyMedium),
                ],
              ],
            ),
          ),
        ),
      );
    }
    // the welcome card grows into the stats card when the first entry lands
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutBack,
      transitionBuilder: (child, t) => FadeTransition(
        opacity: t,
        child: ScaleTransition(
          scale: Tween(begin: .92, end: 1.0).animate(t),
          child: child,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(entries.isEmpty), child: card),
    );
  }
}

/// Springs [child] in with a light tap whenever [value] goes up, so a growing streak is felt.
class _Pop extends StatefulWidget {
  const _Pop({required this.value, required this.child});
  final int value;
  final Widget child;
  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final scale = AnimationController.unbounded(vsync: this, value: 1);

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.value > old.value) {
      HapticFeedback.mediumImpact();
      scale.animateWith(Motion.spring(Motion.bouncy, .6, 1, 0));
    }
  }

  @override
  void dispose() {
    scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: scale,
    alignment: Alignment.centerLeft,
    child: widget.child,
  );
}
