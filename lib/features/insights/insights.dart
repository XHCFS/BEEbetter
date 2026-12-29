import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../design/hexagon.dart';
import '../../design/tokens.dart';
import '../../guide/guide.dart' show isHeavy;
import '../honeycomb/comb_index.dart' show moodTint;

String? moodOf(EntrySummary e) => e.chosenMood ?? e.textMood ?? e.voiceMood;

const parts = ['Morning', 'Afternoon', 'Evening', 'Night'];
int partOf(DateTime t) => t.hour >= 5 && t.hour < 12
    ? 0
    : t.hour >= 12 && t.hour < 17
        ? 1
        : t.hour >= 17 && t.hour < 22
            ? 2
            : 3;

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
        words += '${e.title} ${e.body}'.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
      }
      final mood = moodOf(e);
      if (ago < 30 && mood != null) month[29 - ago] ??= mood;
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
  const Insights({super.key, required this.rows, required this.now});
  final List<EntrySummary> rows;
  final DateTime now;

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
                  _Cells(filled: f.total),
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
                      decoration: BoxDecoration(
                        color: m == null ? scheme.surfaceContainerHigh : moodTint(m),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            ),
            f.monthTakeaway,
          ),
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
        ],
      ],
    );
  }
}

/// Three cells that fill one by one as the first entries are written.
class _Cells extends StatelessWidget {
  const _Cells({required this.filled});
  final int filled;
  @override
  Widget build(BuildContext context) {
    Widget cell(int i) => ClipPath(
      clipper: const _HexClip(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutBack,
        width: 34,
        height: 38,
        color: BeeTheme.honey.withValues(alpha: i < filled ? 1 : 0.18),
      ),
    );
    return Column(
      children: [
        cell(0),
        Transform.translate(
          offset: const Offset(0, -8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [cell(1), const SizedBox(width: 4), cell(2)]),
        ),
      ],
    );
  }
}

class _HexClip extends CustomClipper<Path> {
  const _HexClip();
  @override
  Path getClip(Size size) => hexPath(size, 0);
  @override
  bool shouldReclip(_HexClip old) => false;
}
