import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../design/bee.dart';
import '../../design/comb.dart' show HexClip;
import '../../design/entry_route.dart';
import '../../design/motion.dart';
import '../../design/hexagon.dart';
import '../../design/press.dart';
import '../../core/emotions.dart' show moodName;
import '../capture/mood_dot.dart';
import '../capture/voice.dart';
import 'comb_index.dart';

typedef OpenReflection = Future<bool> Function(BuildContext source, String id);

/// Provide an immutable, journal-scoped snapshot. Change the key on journal
/// switches so the visible date and zoom are private to the current journal.
class Honeycomb extends StatefulWidget {
  const Honeycomb({
    super.key,
    required this.entries,
    required this.today,
    required this.onOpen,
    this.todayKey,
    this.voices,
  });
  final Future<List<File>> Function(String id)? voices;
  final List<CombEntry> entries;
  final DateTime today;
  final OpenReflection onOpen;
  final GlobalKey? todayKey;

  @override
  State<Honeycomb> createState() => _HoneycombState();
}

class _HoneycombState extends State<Honeycomb> with TickerProviderStateMixin {
  late CombIndex index = CombIndex(widget.entries);
  late DateTime focus = widget.today;
  late final zoom = AnimationController.unbounded(vsync: this);
  CombLevel level = CombLevel.days;
  late final panX = AnimationController.unbounded(vsync: this);
  late final panY = AnimationController.unbounded(vsync: this);
  late final animation = Listenable.merge([zoom, panX, panY]);
  final anchorKey = GlobalKey();
  DateTime? pin;
  Offset relative = Offset.zero;
  double? start;
  int? fadeFrom;
  double raw = 0;
  bool get calm => MediaQuery.disableAnimationsOf(context);
  // nothing exists before the first entry, so the comb never pages back past it
  DateTime get earliest {
    final first = index.groups[CombLevel.days]!.keys.fold(widget.today, (a, b) => b.isBefore(a) ? b : a);
    return DateTime(first.year, first.month, first.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // an empty day flies in as a picture, which has to have its bee already
    precacheImage(Bee.picture(context, 'ride'), context);
  }

  @override
  void didUpdateWidget(Honeycomb old) {
    super.didUpdateWidget(old);
    if (old.entries != widget.entries) index = CombIndex(widget.entries);
  }

  @override
  void dispose() {
    panX.dispose();
    panY.dispose();
    zoom.dispose();
    super.dispose();
  }

  void settle(CombLevel next, {double? velocity, DateTime? date}) {
    if (level != next) HapticFeedback.selectionClick();
    fadeFrom = calm ? zoom.value.round().clamp(0, 3) : null;
    setState(() {
      if (date != null) focus = date;
      level = next;
    });
    final target = next.index.toDouble();
    if (zoom.value == target) {
      fadeFrom = null;
      return;
    }
    if (calm) {
      zoom.animateWith(CalmFade(zoom.value, target));
    } else {
      zoom.animateWith(
        Motion.spring(
          Motion.smooth,
          zoom.value,
          target,
          (velocity ?? zoom.velocity).clamp(-5.0, 5.0),
        ),
      );
    }
  }

  void turn(int delta) {
    start = null;
    zoom.value = level.index.toDouble();
    panX.value = 0;
    panY.value = 0;
    fadeFrom = null;
    setState(() => focus = level.page(focus, delta));
  }

  Future<void> openCell(BuildContext source, CombLevel unit, DateTime d) async {
    if (unit != CombLevel.days) {
      // A boundary week can straddle two months. Keep the currently
      // focused day when drilling back into its own containing period.
      final anchor = unit.bucket(focus) == d ? focus : d;
      settle(CombLevel.values[unit.index - 1], date: anchor);
      return;
    }
    final entries = index.at(unit, d)?.entries ?? const <CombEntry>[];
    final route = EntryRoute<void>(
      source: source,
      hexagon: true,
      cover: _honey(context, unit, entries.length),
      builder: (_) =>
          DayEntries(date: d, entries: entries, open: widget.onOpen, voices: widget.voices),
    );
    await Navigator.of(context).push(route);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = level.page(focus);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            for (final unit in CombLevel.values)
              Press(
                builder: (_) => ChoiceChip(
                  chipAnimationStyle: Motion.chip,
                  label: Text(switch (unit) {
                    CombLevel.days => 'Days',
                    CombLevel.weeks => 'Weeks',
                    CombLevel.months => 'Months',
                    CombLevel.years => 'Years',
                  }),
                  showCheckmark: false,
                  selected: level == unit,
                  onSelected: (_) => settle(unit),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous period',
              onPressed: level != CombLevel.years && first.isAfter(level.page(earliest)) ? () => turn(-1) : null,
              icon: const Icon(CupertinoIcons.chevron_left),
            ),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  level == CombLevel.years
                      ? (earliest.year == widget.today.year ? '${widget.today.year}' : '${earliest.year} – ${widget.today.year}')
                      : level.heading(first),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next period',
              onPressed: level != CombLevel.years && first.isBefore(level.page(widget.today))
                  ? () => turn(1)
                  : null,
              icon: const Icon(CupertinoIcons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, bounds) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final frames = [
              for (final unit in CombLevel.values)
                _Frame(
                  unit,
                  focus,
                  bounds.maxWidth,
                  scale,
                  index,
                  widget.today,
                  earliest,
                ),
            ];
            // Layout and text are fixed during a gesture. Reuse tile subtrees
            // while interpolating the transforms, even if the pointer reverses.
            for (final frame in frames) {
              for (final cell in frame.cells) {
                final daily = frame.unit == CombLevel.days;
                cell.tile = RepaintBoundary(
                  key: daily && cell.today ? widget.todayKey : null,
                  child: Press(
                    builder: (source) => _Tile(
                      key: daily && cell.date == pin ? anchorKey : null,
                      cell: cell,
                      onTap: cell.future ? null : () => openCell(source, frame.unit, cell.date),
                    ),
                  ),
                );
              }
            }
            final reduced = calm;
            Offset center(double z, DateTime date) {
              final a = frames[z.floor()].parent(date).center;
              final b = frames[z.ceil()].parent(date).center;
              return Offset.lerp(a, b, z - z.floor())!;
            }

            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onScaleStart: (d) {
                if (d.pointerCount < 2) return;
                zoom.stop();
                panX.stop();
                panY.stop();
                fadeFrom = null;
                start = raw = zoom.value.clamp(0.0, 3.0);
                final current = frames[raw.round()];
                final local =
                    d.localFocalPoint - Offset(panX.value, panY.value);
                final cell = current.nearest(local);
                setState(() => pin = cell.date);
                relative = local - center(raw, cell.date);
                if (current.unit == level && level.bucket(focus) != cell.date) {
                  // The first Monday of a quarter may be in the prior quarter.
                  // The years view reaches back past the current decade.
                  final early = level != CombLevel.years && cell.date.isBefore(first);
                  final date = early ? first : cell.date;
                  setState(() => focus = date);
                }
              },
              onScaleUpdate: (d) {
                if (start == null || d.scale <= 0) return;
                raw = start! - math.log(d.scale) / math.ln2;
                if (reduced) return;
                final z = raw.clamp(0.0, 3.0);
                zoom.value = z;
                final delta = d.localFocalPoint - relative - center(z, pin!);
                panX.value = delta.dx;
                panY.value = delta.dy;
              },
              onScaleEnd: (d) {
                if (start == null) return;
                final open = start == 0 && raw < -.52;
                start = null;
                final velocity = d.velocity.pixelsPerSecond;
                if (!reduced) {
                  panX.animateWith(
                    Motion.spring(Motion.smooth, panX.value, 0, velocity.dx),
                  );
                  panY.animateWith(
                    Motion.spring(Motion.smooth, panY.value, 0, velocity.dy),
                  );
                }
                settle(
                  CombLevel.values[raw.round().clamp(0, 3)],
                  velocity: -d.scaleVelocity / math.ln2,
                );
                final source = anchorKey.currentContext;
                if (open && source != null) {
                  openCell(source, CombLevel.days, pin!);
                }
              },
              child: AnimatedBuilder(
                animation: animation,
                builder: (context, _) {
                  final z = zoom.value.clamp(0.0, 3.0);
                  final cross =
                      reduced &&
                      fadeFrom != null &&
                      fadeFrom != level.index &&
                      z != level.index;
                  final fine = frames[cross ? fadeFrom! : z.floor()];
                  final coarse = frames[cross ? level.index : z.ceil()];
                  final t = cross
                      ? ((z - fadeFrom!) / (level.index - fadeFrom!)).clamp(
                          0.0,
                          1.0,
                        )
                      : z - z.floor();
                  return SizedBox(
                    height: fine.height + (coarse.height - fine.height) * t,
                    child: ClipRect(
                      child: Transform.translate(
                        offset: reduced
                            ? Offset.zero
                            : Offset(panX.value, panY.value),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (t > 0) layer(coarse, t, t >= .5),
                            layer(
                              fine,
                              1 - t,
                              t < .5,
                              merge: reduced ? null : coarse,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Pinch to zoom or tap a cell to explore.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        if (first != level.page(widget.today) || level != CombLevel.days)
          TextButton(
            onPressed: () => settle(CombLevel.days, date: widget.today),
            child: const Text('Back to today'),
          ),
      ],
    );
  }

  Widget layer(
    _Frame frame,
    double opacity,
    bool interactive, {
    _Frame? merge,
  }) {
    return Positioned.fill(
      key: ValueKey(frame.unit),
      child: IgnorePointer(
        ignoring: !interactive,
        child: ExcludeSemantics(
          excluding: !interactive,
          child: Opacity(
            opacity: opacity,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (final cell in frame.cells)
                  Positioned.fromRect(
                    key: ValueKey(cell.date),
                    rect: Rect.fromCenter(
                      center: merge == null || merge == frame
                          ? cell.rect.center
                          : Offset.lerp(
                              merge.parent(cell.date).center,
                              cell.rect.center,
                              opacity,
                            )!,
                      width: cell.rect.width,
                      height: cell.rect.height,
                    ),
                    child: Transform.scale(
                      scale: merge == null ? 1 : .52 + .48 * opacity,
                      child: cell.tile,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cell {
  late final Widget tile;
  _Cell(
    this.date,
    this.rect,
    this.label,
    this.description,
    this.group,
    this.today,
    this.future,
    this.unit,
  );
  final DateTime date;
  final Rect rect;
  final String label;
  final String description;
  final CombGroup? group;
  final bool today;
  final bool future;
  final CombLevel unit;
}

class _Frame {
  final CombLevel unit;
  final cells = <_Cell>[];
  late final double height;

  _Frame(
    this.unit,
    DateTime focus,
    double width,
    double scale,
    CombIndex index,
    DateTime today,
    DateTime earliest,
  ) {
    // the years view lists only the years from the first entry to this one
    final dates = unit == CombLevel.years
        ? [for (var y = earliest.year; y <= today.year; y++) DateTime(y)]
        : unit.dates(focus).toList();
    final daily = unit == CombLevel.days;
    final minWidth = (daily ? 52.0 : 82.0) * math.max(1.0, scale);
    final fits = (width / minWidth - .5).floor().clamp(1, daily ? 7 : 4);
    // one short row sits in the middle instead of hugging the left
    final columns = math.min(fits, dates.length);
    final shift = dates.length > columns ? .5 : 0.0;
    final step = math.min(width / (fits + .5), minWidth * 1.35);
    final cellHeight = step * 1.14;
    final pitch = cellHeight * .76;
    final left = (width - (columns + shift) * step) / 2;
    final rows = (dates.length / columns).ceil();
    height = (rows - 1) * pitch + cellHeight;
    for (int i = 0; i < dates.length; i++) {
      final d = dates[i];
      final row = i ~/ columns;
      final column = i % columns;
      final x = left + (column + (row.isOdd ? .5 : 0)) * step;
      final group = index.at(unit, d);
      final count = group?.entries.length ?? 0;
      final moods = group?.labels.join(', ');
      final current = unit.bucket(today) == d;
      cells.add(
        _Cell(
          d,
          Rect.fromLTWH(x, row * pitch, step, cellHeight).deflate(2),
          unit.short(d),
          [
            unit.long(d),
            if (current && daily) 'Today',
            '$count ${count == 1 ? 'entry' : 'entries'}',
            if (moods != null && moods.isNotEmpty) moods,
          ].join(', '),
          group,
          current,
          d.isAfter(unit.bucket(today)),
          unit,
        ),
      );
    }
  }
  _Cell nearest(Offset point) => cells.reduce(
    (a, b) =>
        (a.rect.center - point).distanceSquared <
            (b.rect.center - point).distanceSquared
        ? a
        : b,
  );
  Rect parent(DateTime d) {
    final key = unit.bucket(d);
    return cells
        .firstWhere(
          (c) => c.date == key,
          orElse: () =>
              key.isBefore(cells.first.date) ? cells.first : cells.last,
        )
        .rect;
  }
}

// entries that give a cell its richest honey, per level
const _full = {CombLevel.days: 4, CombLevel.weeks: 10, CombLevel.months: 25, CombLevel.years: 150};
const _lightHoney = [Color(0xffffe4a8), Color(0xffffd480), Color(0xffffc456), Color(0xfff5a524)];
const _darkHoney = [Color(0xffd4952b), Color(0xffe8a635), Color(0xfff7b843), Color(0xffffcb5c)];

/// The colour of a cell with [count] entries. Honey steps up with each one, a quiet reward for coming back.
// both scales keep dark numbers readable, and the dark one never mixes into grey so it never turns brown
Color _honey(BuildContext context, CombLevel unit, int count) {
  final theme = Theme.of(context);
  if (count == 0) return theme.colorScheme.surfaceContainerLow;
  return (theme.brightness == Brightness.dark ? _darkHoney : _lightHoney)[((count - 1) * 3 / (_full[unit]! - 1)).round().clamp(0, 3)];
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.cell, required this.onTap});
  final _Cell cell;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = cell.group?.entries.length ?? 0;
    final unit = cell.unit;
    final fill = cell.future ? Colors.transparent : _honey(context, unit, count);
    final ink = count > 0 ? const Color(0xff1c1c1e) : colors.onSurface;
    final line = cell.future
        ? colors.outlineVariant.withValues(alpha: .5)
        : count > 0
        ? fill
        : colors.outlineVariant;
    final style = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cell.future ? colors.onSurfaceVariant.withValues(alpha: .45) : ink);
    return Semantics(
      label: cell.description,
      button: !cell.future,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ClipPath(
          clipper: const HexClip(),
          child: _Tint(
            color: fill,
            child: InkWell(
              onTap: onTap,
              child: CustomPaint(
                foregroundPainter: _Outline(line, 1.2),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(cell.label, style: style),
                      // the current cell is named in its own ink, so it reads on any honey without a new colour
                      if (cell.today)
                        Text(unit == CombLevel.days ? 'TODAY' : 'NOW', style: style.copyWith(fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: .8, height: 1.3)),
                      if (count > 0 && unit != CombLevel.days) ...[
                        const SizedBox(height: 3),
                          Text(count > 999 ? '999+' : '$count', style: style.copyWith(fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Outline extends CustomPainter {
  const _Outline(this.ink, this.weight);
  final Color ink;
  final double weight;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      hexPath(size, 0),
      Paint()
        ..color = ink
        ..strokeWidth = weight * 2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Outline old) => ink != old.ink || weight != old.weight;
}

class DayEntries extends StatelessWidget {
  const DayEntries({
    super.key,
    required this.date,
    required this.entries,
    required this.open,
    this.voices,
    this.title,
    this.heading,
  });
  final DateTime date;

  /// Set when the entries share a feeling or a month instead of a day.
  final String? title, heading;
  final List<CombEntry> entries;
  final OpenReflection open;
  final Future<List<File>> Function(String id)? voices;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: EntryHandle(child: Text(title ?? DateFormat.yMMMd().format(date))),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            heading ?? DateFormat.EEEE().format(date),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Bee('ride', size: 120),
                  SizedBox(height: 16),
                  Text('Nothing was written on this day.', textAlign: TextAlign.center),
                ],
              ),
            ),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Press(
                builder: (source) => Card.filled(
                  child: Column(
                    children: [
                      ListTile(
                    title: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [
                        if (title != null) DateFormat.MMMEd().format(e.createdAt.toLocal()),
                        DateFormat.jm().format(e.createdAt.toLocal()),
                        if (e.label case final m? when ![e.title, heading].contains('Feeling ${moodName(m)}')) moodName(m),
                      ].join(' · '),
                    ),
                    trailing: switch (e.label) {
                      final m? => MoodDot(m, radius: 5),
                      null => null,
                    },
                    onTap: () async {
                      final changed = await open(source, e.id);
                      if (changed && context.mounted) Navigator.pop(context);
                    },
                  ),
                      if (e.voice && voices != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                          child: EntryVoices(key: ValueKey(e.id), load: () => voices!(e.id)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Keep the ink and labels stable while new journal data changes a day's tint.
class _Tint extends StatefulWidget {
  const _Tint({required this.color, required this.child});
  final Color color;
  final Widget child;
  @override
  State<_Tint> createState() => _TintState();
}

class _TintState extends State<_Tint> with SingleTickerProviderStateMixin {
  late final value = AnimationController.unbounded(vsync: this, value: 1);
  late Color from = widget.color;

  @override
  void didUpdateWidget(_Tint old) {
    super.didUpdateWidget(old);
    if (old.color == widget.color) return;
    from = Color.lerp(from, old.color, value.value)!;
    final velocity = value.velocity;
    value.value = 0;
    value.animateWith(
      MediaQuery.disableAnimationsOf(context)
          ? CalmFade(0, 1)
          : Motion.spring(Motion.gentle, 0, 1, velocity),
    );
  }

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: value,
    child: widget.child,
    builder: (context, child) => Material(
      animationDuration: Duration.zero,
      color: Color.lerp(from, widget.color, value.value),
      child: child,
    ),
  );
}
