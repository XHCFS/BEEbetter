import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../design/entry_route.dart';
import '../../design/motion.dart';
import '../../design/hexagon.dart';
import '../../design/press.dart';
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
  });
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
      builder: (_) =>
          DayEntries(date: d, entries: entries, open: widget.onOpen),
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
              onPressed: first.year > 1 ? () => turn(-1) : null,
              icon: const Icon(CupertinoIcons.chevron_left),
            ),
            Expanded(
              child: Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  level.heading(first),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Next period',
              onPressed: first.isBefore(level.page(widget.today))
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
                      onTap: () => openCell(source, frame.unit, cell.date),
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
                  final date = cell.date.isBefore(first) ? first : cell.date;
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
  );
  final DateTime date;
  final Rect rect;
  final String label;
  final String description;
  final CombGroup? group;
  final bool today;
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
  ) {
    final dates = unit.dates(focus).toList();
    final daily = unit == CombLevel.days;
    final minWidth = (daily ? 52.0 : 82.0) * math.max(1.0, scale);
    final columns = (width / minWidth - .5).floor().clamp(1, daily ? 7 : 4);
    final step = math.min(width / (columns + .5), minWidth * 1.35);
    final cellHeight = step * 1.14;
    final pitch = cellHeight * .76;
    final left = (width - (columns + .5) * step) / 2;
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

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.cell, required this.onTap});
  final _Cell cell;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = cell.group?.entries.length ?? 0;
    final tint = cell.group?.tint;
    final filled = count > 0;
    final ink = filled || cell.today
        ? const Color(0xff2d1e3e)
        : colors.onSurfaceVariant;
    final fill =
        tint ??
        (cell.today
            ? const Color(0xfff2b33d)
            : filled
            ? const Color(0xfff6dfaf)
            : colors.surfaceContainerLow);
    return Semantics(
      label: cell.description,
      button: true,
      onTap: onTap,
      child: ExcludeSemantics(
        child: ClipPath(
          clipper: const _HexClip(),
          child: _Tint(
            color: fill,
            child: InkWell(
              onTap: onTap,
              child: CustomPaint(
                foregroundPainter: _Outline(
                  cell.today
                      ? const Color(0xffbc7400)
                      : filled
                      ? const Color(0xff2d1e3e)
                      : colors.outlineVariant,
                  cell.today ? 3 : 1.2,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        cell.label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                      if (filled)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CupertinoIcons.doc_text, size: 12, color: ink),
                            const SizedBox(width: 2),
                            Text(
                              count > 99 ? '99+' : '$count',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                          ],
                        ),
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

class _HexClip extends CustomClipper<Path> {
  const _HexClip();
  @override
  Path getClip(Size size) => hexPath(size, 0);
  @override
  bool shouldReclip(_HexClip old) => false;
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
  });
  final DateTime date;
  final List<CombEntry> entries;
  final OpenReflection open;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: EntryHandle(child: Text(DateFormat.yMMMd().format(date))),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            DateFormat.EEEE().format(date),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty) const Text('No entries on this day.'),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Press(
                builder: (source) => Card.filled(
                  child: ListTile(
                    leading: e.label == null
                        ? null
                        : CircleAvatar(
                            radius: 6,
                            backgroundColor: moodTint(e.label!),
                          ),
                    minLeadingWidth: 12,
                    title: Text(e.title),
                    subtitle: Text(
                      [
                        DateFormat.jm().format(e.createdAt.toLocal()),
                        if (e.label != null) e.label!,
                      ].join(' · '),
                    ),
                    onTap: () async {
                      final changed = await open(source, e.id);
                      if (changed && context.mounted) Navigator.pop(context);
                    },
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
