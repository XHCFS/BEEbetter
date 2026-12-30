import 'dart:io' show File;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../core/emotions.dart';
import '../../core/markdown.dart' show plainText;
import '../../design/bee.dart';
import '../../design/comb.dart';
import '../../design/motion.dart';
import '../../design/press.dart';
import '../../design/tokens.dart';
import '../../guide/guide.dart' show isHeavy;
import '../browser/browser.dart' show JournalItem;
import '../honeycomb/comb_index.dart' show moodTint;
import '../honeycomb/honeycomb.dart' show DayEntries, OpenReflection;
import 'findings.dart';

typedef _Show = void Function(BuildContext source, DateTime date, List<EntrySummary> found, {String? title, String? heading});

/// Patterns in the entries, in the order they are useful: the week, the moods and their names,
/// what goes with the lighter ones, the writer's rhythm, and an old day to end on.
class Insights extends StatefulWidget {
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
  State<Insights> createState() => _InsightsState();
}

class _InsightsState extends State<Insights> {
  late Findings f = Findings(widget.rows, widget.now);
  Span picked = Span.month;

  @override
  void didUpdateWidget(Insights old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, widget.rows) || old.now != widget.now) f = Findings(widget.rows, widget.now);
  }

  void show(BuildContext source, DateTime date, List<EntrySummary> found, {String? title, String? heading}) => Navigator.of(source).push(
    MaterialPageRoute<void>(
      builder: (_) => DayEntries(
        date: date,
        title: title,
        heading: heading,
        entries: [for (final e in found) e.cell],
        open: widget.open,
        voices: widget.voices,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final Insights(:now, :fit, :reminder, :remindAt) = widget;
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final span = f.older ? picked : Span.month;

    // a card says what was found first, then shows it
    Widget card(String topic, String? finding, List<Widget> body, {Color? color, VoidCallback? onTap}) => _Kept(
      child: Card(
        color: color,
        child: InkWell(
          borderRadius: BorderRadius.circular(BeeTheme.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(topic.toUpperCase(), style: type.labelSmall?.copyWith(letterSpacing: 0.4, fontWeight: FontWeight.w600)),
                if (finding != null) ...[const SizedBox(height: 8), Text(finding, style: type.titleMedium)],
                if (body.isNotEmpty) const SizedBox(height: 16),
                ...body,
              ],
            ),
          ),
        ),
      ),
    );
    Widget note(String text) => Padding(padding: const EdgeInsets.only(top: 16), child: Text(text, style: type.bodyMedium));
    // a row of cells with their names underneath
    Widget named(List<(String, double, String)> cells) => Row(
      children: [
        for (final (name, level, label) in cells)
          Expanded(
            child: Column(
              children: [
                Hive(widest: 60, rows: [[HexCell(layers: HexCell.honey, level: level, label: label)]]),
                const SizedBox(height: 6),
                ExcludeSemantics(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: type.labelSmall))),
              ],
            ),
          ),
      ],
    );

    if (!f.enough) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
        children: [
          Text('Insights', style: type.headlineLarge),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                children: [
                  const Bee('write', size: 110),
                  const SizedBox(height: 16),
                  ExcludeSemantics(child: Hive(widest: 40, rows: [[for (var i = 0; i < 3; i++) HexCell(layers: i < f.total ? HexCell.honey : const [])]])),
                  const SizedBox(height: 16),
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
          ),
        ],
      );
    }

    final story = f.weekStory;
    final lighter = f.wordsWith(heavier: false).take(6).toList(), heavier = f.wordsWith(heavier: true).take(6).toList();
    final eased = f.eased;
    // offered only when the habit and the reminder are clearly apart, around midnight included
    final hour = f.usualHour;
    final apart = hour == null || reminder == null ? 0 : (hour * 60 - reminder).abs();
    final move = hour != null && remindAt != null && apart >= 90 && 1440 - apart >= 90;
    String clockOf(int h) => DateFormat.j().format(DateTime(2024, 1, 1, h));
    final busiest = f.weekdays.reduce((a, b) => a > b ? a : b);
    final rhythm = [
      if (f.partTakeaway case final found?) ...[
        Text(found, style: type.titleMedium),
        const SizedBox(height: 16),
        named([
          for (var i = 0; i < 4; i++)
            if (f.moods[i] > 0)
              (parts[i], 1 - f.heavy[i] / f.moods[i], '${parts[i]}, ${(100 - 100 * f.heavy[i] / f.moods[i]).round()} percent lighter moods'),
        ]),
        const SizedBox(height: 10),
        Text('The more honey, the more of its moods were light.', style: type.bodySmall),
      ],
      if (f.weekdayTakeaway case final found?) ...[
        Text(found, style: type.titleMedium),
        const SizedBox(height: 16),
        named([
          for (var i = 0; i < 7; i++)
            // 1 January 2024 was a Monday
            ('MTWTFSS'[i], f.weekdays[i] / busiest, '${DateFormat.EEEE().format(DateTime(2024, 1, 1 + i))}, ${f.weekdays[i]} days'),
        ]),
      ],
      if (move) ...[
        Text('You usually write around ${clockOf(hour)}.', style: type.titleMedium),
        const SizedBox(height: 4),
        Text('A reminder at that time may fit you better.', style: type.bodyMedium),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonal(onPressed: () => remindAt(hour * 60), child: Text('Remind me at ${clockOf(hour)}')),
        ),
      ],
    ];
    // a gap before each finding but the first
    for (var i = rhythm.length - 1; i > 0; i--) {
      if (rhythm[i] case Text(:final style) when style == type.titleMedium) rhythm.insert(i, const SizedBox(height: 28));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
      children: [
        Text('Insights', style: type.headlineLarge),
        const SizedBox(height: 20),
        card('Your week', null, color: scheme.primaryContainer, [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(story.first, style: type.titleLarge),
                    if (story.length > 1) ...[const SizedBox(height: 8), Text(story.skip(1).join(' '), style: type.bodyMedium)],
                  ],
                ),
              ),
              if (!f.hardWeek) const Padding(padding: EdgeInsets.only(left: 12), child: Bee('write', size: 84)),
            ],
          ),
          const SizedBox(height: 18),
          Hive(
            widest: 44,
            rows: [
              [
                for (var i = 23; i < 30; i++)
                  HexCell(
                    base: scheme.surfaceContainerLow,
                    layers: f.days[i].isEmpty ? const [] : HexCell.honey,
                    label: '${DateFormat.EEEE().format(f.dayAt(i))}, ${f.days[i].isEmpty ? 'nothing written' : 'journaled'}',
                    child: Text(
                      DateFormat.E().format(f.dayAt(i))[0],
                      style: type.labelMedium?.copyWith(fontWeight: FontWeight.w600, color: f.days[i].isEmpty ? scheme.onSurfaceVariant : BeeTheme.ink),
                    ),
                  ),
              ],
            ],
          ),
        ]),
        if (f.older)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 16),
            child: SegmentedButton<Span>(
              showSelectedIcon: false,
              segments: [for (final s in Span.values) ButtonSegment(value: s, label: FittedBox(fit: BoxFit.scaleDown, child: Text(s.label)))],
              selected: {span},
              onSelectionChanged: (s) {
                HapticFeedback.selectionClick();
                setState(() => picked = s.first);
              },
            ),
          ),
        card('Mood, ${span.title}', span == Span.month ? f.changed ?? f.monthTakeaway : f.monthsTakeaway(span), [
          AnimatedSize(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.settle,
            alignment: Alignment.topCenter,
            child: KeyedSubtree(
              key: ValueKey(span),
              child: span == Span.month ? _Days(f: f, show: show) : _Months(months: f.months(span), across: span == Span.year ? 4 : 3, show: show),
            ),
          ),
        ]),
        if (f.feelings(span) case final felt when felt.isNotEmpty)
          card('What you felt', f.feltTakeaway(span), [
            _Feelings(key: ValueKey(span), felt: felt, open: (source, mood, found) => show(source, now, found, title: span.title, heading: 'Feeling $mood')),
            if (f.closerWords(span) case final words?) note(words),
          ]),
        if (lighter.isNotEmpty || heavier.isNotEmpty)
          card(
            lighter.isEmpty ? 'What goes with heavier days' : 'What goes with lighter days',
            switch ((lighter.firstOrNull ?? heavier.first)) {
              MapEntry(key: final w, value: final found) => () {
                final n = found.where((e) => isHeavy(moodOf(e)) == lighter.isEmpty).length;
                return '“${capital(w)}” was in ${found.length} entries, ${n == found.length ? 'all' : '$n'} of them ${lighter.isEmpty ? 'heavier' : 'lighter'}.';
              }(),
            },
            [
              _Words(lighter.isEmpty ? heavier : lighter, honey: lighter.isNotEmpty, show: show, now: now),
              if (lighter.isNotEmpty && heavier.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('And with heavier ones', style: type.bodySmall),
                const SizedBox(height: 8),
                _Words(heavier, honey: false, show: show, now: now),
              ],
              note(
                lighter.isEmpty
                    ? 'They turn up together. It doesn’t mean one causes the other.'
                    : 'They turn up together. It doesn’t mean one causes the other, but the lighter ones may be worth making room for.',
              ),
            ],
          ),
        if (eased != null)
          card(
            'After a heavy day',
            eased.every((e) => e)
                ? 'Each time you wrote again after a heavy day, a lighter one came within three days.'
                : 'When you wrote again after a heavy day, a lighter one came within three days ${eased.where((e) => e).length} times out of ${eased.length}.',
            [
              ExcludeSemantics(
                child: Hive(
                  widest: 44,
                  rows: [
                    // oldest first, in one row or two that interlock
                    for (final half in eased.length > 7 ? [0, 1] : [0])
                      [
                        for (final (i, e) in eased.reversed.indexed)
                          if (eased.length <= 7 || (i < (eased.length + 1) ~/ 2) == (half == 0)) HexCell(layers: e ? HexCell.honey : const []),
                      ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('Each cell is a heavy day you wrote again after. Honey means a lighter one came.', style: type.bodySmall),
            ],
          ),
        if (rhythm.isNotEmpty) card('Your rhythm', null, rhythm),
        if (fit != null) card('How your prompts adapt', _Fit.depth(fit), [_Fit(fit: fit, bringBack: widget.bringBack)]),
        if (f.revisit case (final e, final ago)?)
          Press(
            builder: (source) => Semantics(
              button: true,
              child: card('A day to revisit', ago, color: scheme.primaryContainer, onTap: () => widget.open(source, e.id), [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(plainText(e.body).replaceAll(RegExp(r'\s+'), ' '), maxLines: 4, overflow: TextOverflow.ellipsis, style: type.bodyLarge),
                          const SizedBox(height: 10),
                          Text(
                            '${DateFormat.yMMMMd().format(e.createdAt.toLocal())} · ${moodName(moodOf(e)!)}',
                            style: type.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (!f.hardWeek) const Padding(padding: EdgeInsets.only(left: 12), child: Bee('ride', size: 76)),
                  ],
                ),
              ]),
            ),
          ),
      ],
    );
  }
}

/// A card that stays built once seen, so its honey does not rise again on every scroll past.
class _Kept extends StatefulWidget {
  const _Kept({required this.child});
  final Widget child;
  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: widget.child);
  }
}

/// The last 30 days as a comb in the colours of their moods. A day opens its entries.
class _Days extends StatelessWidget {
  const _Days({required this.f, required this.show});
  final Findings f;
  final _Show show;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget day(int i) {
      final date = f.dayAt(i), mood = f.month[i], found = f.days[i];
      final style = type.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
        color: mood != null
            ? BeeTheme.ink
            : found.isEmpty
            ? scheme.onSurfaceVariant
            : scheme.onSurface,
      );
      // today and the start of a month are named, so the dates can be placed
      final name = i == 29
          ? 'TODAY'
          : i == 0 || date.day == 1
          ? DateFormat.MMM().format(date).toUpperCase()
          : null;
      return HexCell(
        base: found.isEmpty ? scheme.surfaceContainerHigh.withValues(alpha: .45) : null,
        layers: [for (final tint in {for (final m in feelingsOf(mood)) moodTint(m)}) (tint, 1)],
        label: [DateFormat.MMMMd().format(date), if (mood != null) moodName(mood) else if (found.isEmpty) 'nothing written'].join(', '),
        onTap: found.isEmpty ? null : (source) => show(source, date, found),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${date.day}', style: style),
            if (name != null) Text(name, style: style?.copyWith(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: .6, height: 1.3)),
          ],
        ),
      );
    }

    return Hive(
      rows: [
        for (var row = 0; row < 5; row++) [for (var i = row * 6; i < row * 6 + 6; i++) day(i)],
      ],
    );
  }
}

/// A cell for each month, layered with the colours of what was felt in it. A month opens its entries.
class _Months extends StatelessWidget {
  const _Months({required this.months, required this.across, required this.show});
  final List<(DateTime, List<EntrySummary>)> months;
  final int across;
  final _Show show;

  // light feelings settle at the top of a cell, heavy ones at the bottom
  static final order = [for (final m in ['happy', 'calm', 'neutral', 'sad', 'anxious', 'angry']) moodTint(m)];

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget month((DateTime, List<EntrySummary>) m) {
      final (first, entries) = m;
      final tints = <Color, int>{};
      for (final tint in entries.expand((e) => feelingsOf(moodOf(e))).map(moodTint)) {
        tints[tint] = (tints[tint] ?? 0) + 1;
      }
      final ink = tints.isNotEmpty
          ? BeeTheme.ink
          : entries.isEmpty
          ? scheme.onSurfaceVariant
          : scheme.onSurface;
      return HexCell(
        base: entries.isEmpty ? scheme.surfaceContainerHigh.withValues(alpha: .45) : null,
        layers: [for (final tint in tints.keys.toList()..sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)))) (tint, tints[tint]!)],
        label: '${DateFormat.yMMMM().format(first)}, ${entries.isEmpty ? 'no' : entries.length} ${entries.length == 1 ? 'entry' : 'entries'}',
        onTap: entries.isEmpty ? null : (source) => show(source, first, entries, title: '${first.year}', heading: DateFormat.MMMM().format(first)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(DateFormat.MMM().format(first), style: type.titleSmall?.copyWith(color: ink)),
            if (entries.isNotEmpty) Text('${entries.length}', style: type.labelSmall?.copyWith(color: ink)),
          ],
        ),
      );
    }

    return Hive(
      rows: [
        for (var i = 0; i < months.length; i += across) [for (final m in months.skip(i).take(across)) month(m)],
      ],
    );
  }
}

/// The feelings that came up most as one cluster, the most frequent in the middle and the rarer ones smaller.
class _Feelings extends StatelessWidget {
  const _Feelings({super.key, required this.felt, required this.open});
  final List<MapEntry<String, List<EntrySummary>>> felt;
  final void Function(BuildContext source, String mood, List<EntrySummary> found) open;

  // how many cells each row holds, and which rank sits in each place
  static const shapes = [
    (rows: [1], places: [0]),
    (rows: [2], places: [0, 1]),
    (rows: [2, 1], places: [0, 1, 2]),
    (rows: [1, 2, 1], places: [2, 0, 1, 3]),
    (rows: [2, 3], places: [1, 2, 3, 0, 4]),
    (rows: [1, 2, 3], places: [3, 0, 1, 4, 2, 5]),
    (rows: [2, 3, 2], places: [1, 2, 6, 0, 3, 5, 4]),
  ];

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final top = felt.take(7).toList();
    final shape = shapes[top.length - 1];
    Widget cell(int rank) {
      final MapEntry(key: mood, value: found) = top[rank];
      return FractionallySizedBox(
        widthFactor: .76 + .24 * found.length / top.first.value.length,
        heightFactor: .76 + .24 * found.length / top.first.value.length,
        child: HexCell(
          layers: [(moodTint(mood), 1)],
          label: '$mood, ${found.length} ${found.length == 1 ? 'time' : 'times'}',
          onTap: (source) => open(source, mood, found),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(capital(mood), style: type.titleSmall?.copyWith(color: BeeTheme.ink)),
              Text('${found.length}', style: type.labelMedium?.copyWith(color: BeeTheme.ink)),
            ],
          ),
        ),
      );
    }

    var place = 0;
    return Hive(
      widest: 112,
      gap: 2,
      rows: [
        for (final n in shape.rows) [for (var i = 0; i < n; i++) cell(shape.places[place++])],
      ],
    );
  }
}

/// Words with how many entries hold them. A word opens those entries.
class _Words extends StatelessWidget {
  const _Words(this.words, {required this.honey, required this.show, required this.now});
  final List<MapEntry<String, List<EntrySummary>>> words;
  final bool honey;
  final _Show show;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      children: [
        for (final MapEntry(key: w, value: found) in words)
          Press(
            builder: (source) => ActionChip(
              backgroundColor: honey ? scheme.primaryContainer : null,
              label: Text.rich(
                TextSpan(
                  text: w,
                  children: [TextSpan(text: '  ${found.length}', style: TextStyle(color: scheme.onSurfaceVariant))],
                ),
              ),
              labelStyle: type.bodyMedium,
              onPressed: () => show(source, now, found, title: 'Last 90 days', heading: capital(w)),
            ),
          ),
      ],
    );
  }
}

/// What the daily prompts have learnt about the writer, and what they do with it.
class _Fit extends StatelessWidget {
  const _Fit({required this.fit, this.bringBack});
  final PromptFit fit;
  final void Function(String exercise)? bringBack;

  /// Where the prompts stand, in one sentence.
  static String depth(PromptFit fit) => fit.gentle
      ? 'Kept light for now, since the last few days looked heavy.'
      : switch (fit.deeperIn) {
          null => 'Prompts go as deep as they get. You’ve earned the hard questions.',
          final n => 'Depth ${fit.depth} of 5. ${n == 1 ? 'One more day' : '$n more days'} of journaling opens deeper questions.',
        };

  // the packs name some exercises with their full method in brackets
  static String name(String exercise) => exercise.split(' (').first;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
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
          excludeSemantics: true,
          child: Hive(
            widest: 44,
            rows: [
              [for (var i = 1; i <= 5; i++) HexCell(layers: i <= fit.depth ? HexCell.honey : const [])],
            ],
          ),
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
