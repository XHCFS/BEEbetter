import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../app/ports.dart';
import '../../core/markdown.dart';
import '../../design/entry_route.dart';
import '../../design/press.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart';
import '../honeycomb/honeycomb.dart';

enum ViewMode {
  honeycomb('Honeycomb'),
  calendar('Calendar'),
  timeline('Timeline'),
  search('Search');

  const ViewMode(this.label);
  final String label;
}

extension JournalItem on EntrySummary {
  String get heading =>
      title.trim().isNotEmpty ? title : prompt ?? 'Untitled entry';
  CombEntry get cell => CombEntry(
    id: id,
    createdAt: createdAt,
    title: heading,
    chosenMood: chosenMood,
    voiceMood: voiceMood,
    textMood: textMood,
  );
}

class Browser extends StatefulWidget {
  const Browser({
    super.key,
    required this.entries,
    required this.open,
    required this.today,
    this.related,
  });
  final List<EntrySummary> entries;
  final Future<List<EntryId>> Function(String query, List<EntrySummary> among)?
  related;
  final OpenReflection open;
  final DateTime today;
  @override
  State<Browser> createState() => _BrowserState();
}

class _BrowserState extends State<Browser> {
  ViewMode mode = ViewMode.honeycomb;
  late DateTime month = DateTime(widget.today.year, widget.today.month);
  final search = TextEditingController();
  Timer? wait;
  List<EntryId> close = const [];

  // meaning search waits for a pause in typing, and a stale answer never replaces a newer one
  void searched(String text) {
    setState(() => close = const []);
    wait?.cancel();
    final q = text.trim();
    if (q.length < 3 || widget.related == null) return;
    wait = Timer(const Duration(milliseconds: 350), () async {
      try {
        final ids = await widget.related!(q, sorted);
        if (mounted && search.text.trim() == q) setState(() => close = ids);
      } catch (_) {
        // word search still works when the model can't run
      }
    });
  }

  late List<EntrySummary> sorted;
  late List<CombEntry> cells;
  late CombIndex index;
  late Map<EntryId, String> previews;
  void populate() {
    sorted = [...widget.entries]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    previews = {for (final e in sorted) e.id: plainText(e.body).split('\n').first};
    cells = sorted.map((e) => e.cell).toList();
    index = CombIndex(cells);
  }

  @override
  void initState() {
    super.initState();
    populate();
  }

  @override
  void didUpdateWidget(Browser old) {
    super.didUpdateWidget(old);
    if (old.entries != widget.entries) populate();
  }

  @override
  void dispose() {
    wait?.cancel();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final matches = mode != ViewMode.search || query.isEmpty
        ? sorted
        : sorted
              .where(
                (e) => [e.title, e.prompt, e.body, e.type, e.cell.label]
                    .whereType<String>()
                    .any((v) => v.toLowerCase().contains(query)),
              )
              .toList();
    final groups = <DateTime, List<EntrySummary>>{};
    if (mode == ViewMode.timeline || mode == ViewMode.search) {
      for (final e in matches) {
        groups
            .putIfAbsent(DateUtils.dateOnly(e.createdAt.toLocal()), () => [])
            .add(e);
      }
    }
    final type = Theme.of(context).textTheme;
    Widget tile(EntrySummary item) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Press(
        builder: (source) => Card(
          child: ListTile(
            onTap: () => widget.open(source, item.id),
            title: Text(item.heading),
            subtitle: Text(
              [
                [
                  DateFormat.jm().format(item.createdAt.toLocal()),
                  if (item.type == 'Voice') 'Voice note',
                  ?item.cell.label,
                ].join(' · '),
                if (previews[item.id]!.isNotEmpty) previews[item.id]!,
              ].join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
    final shown = {for (final e in matches) e.id};
    final extra = [
      if (mode == ViewMode.search && query.isNotEmpty)
        for (final id in close)
          if (!shown.contains(id)) ?sorted.where((e) => e.id == id).firstOrNull,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      key: PageStorageKey(mode),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Journal',
              style: type.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            PopupMenuButton<ViewMode>(
              tooltip: 'Change journal view',
              initialValue: mode,
              onSelected: (m) => setState(() => mode = m),
              itemBuilder: (_) => [
                for (final m in ViewMode.values)
                  PopupMenuItem(value: m, child: Text(m.label)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(mode.label, style: type.titleMedium),
                    const Icon(CupertinoIcons.chevron_down),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Search journal',
              icon: const Icon(CupertinoIcons.search),
              onPressed: () => setState(() => mode = ViewMode.search),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (mode == ViewMode.honeycomb)
          Honeycomb(entries: cells, today: widget.today, onOpen: widget.open)
        else if (mode == ViewMode.calendar)
          MonthGrid(
            month: month,
            today: widget.today,
            index: index,
            onOpen: widget.open,
            change: (d) => setState(() => month = d),
          )
        else ...[
          if (mode == ViewMode.search)
            TextField(
              controller: search,
              autofocus: true,
              onChanged: searched,
              decoration: InputDecoration(
                labelText: 'Search entries or moods',
                suffixIcon: IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(CupertinoIcons.xmark_circle_fill),
                  onPressed: () {
                    search.clear();
                    searched('');
                  },
                ),
              ),
            ),
          if (matches.isEmpty && extra.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                query.isNotEmpty && mode == ViewMode.search
                    ? 'No matching entries.'
                    : 'Your first entry will appear here.',
              ),
            ),
          for (final group in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 10),
              child: Text(
                DateFormat.yMMMEd().format(group.key),
                style: type.titleMedium,
              ),
            ),
            for (final item in group.value) tile(item),
          ],
          if (extra.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 10),
              child: Text(
                'RELATED BY MEANING',
                style: type.labelSmall?.copyWith(
                  letterSpacing: 0.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final item in extra) tile(item),
          ],
        ],
      ],
    );
  }
}

class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.today,
    required this.index,
    required this.onOpen,
    required this.change,
  });
  final DateTime month, today;
  final CombIndex index;
  final OpenReflection onOpen;
  final ValueChanged<DateTime> change;
  @override
  Widget build(BuildContext context) {
    final offset = month.weekday - 1;
    final n = DateUtils.getDaysInMonth(month.year, month.month);
    final size = MediaQuery.textScalerOf(context).scale(14);
    final width = (size * 2.7).clamp(48.0, 88.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => change(DateTime(month.year, month.month - 1)),
              icon: const Icon(CupertinoIcons.chevron_left),
            ),
            Expanded(
              child: Text(
                DateFormat.yMMMM().format(month),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: month.isBefore(DateTime(today.year, today.month))
                  ? () => change(DateTime(month.year, month.month + 1))
                  : null,
              icon: const Icon(CupertinoIcons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, b) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: b.maxWidth.clamp(7 * width, double.infinity),
              child: Table(
                children: [
                  TableRow(
                    children: [
                      for (final name in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Center(child: Text(name)),
                        ),
                    ],
                  ),
                  for (int r = 0; r < (offset + n + 6) ~/ 7; r++)
                    TableRow(
                      children: [
                        for (int c = 0; c < 7; c++)
                          dayCell(7 * r + c - offset + 1, n, width),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          'A dot marks a day with entries. Select a date to read them.',
        ),
      ],
    );
  }

  Widget dayCell(int day, int n, double height) {
    if (day < 1 || day > n) return const SizedBox.shrink();
    final date = DateTime(month.year, month.month, day);
    final group = index.at(CombLevel.days, date);
    final active = DateUtils.isSameDay(date, today);
    final color =
        group?.tint ??
        (active
            ? BeeTheme.honey
            : group != null
            ? BeeTheme.honeySoft
            : null);
    return SizedBox(
      height: height + 8,
      child: Press(
        builder: (source) {
          final ink = color == null
              ? Theme.of(source).colorScheme.onSurface
              : BeeTheme.ink;
          void open() => Navigator.of(source).push(
            EntryRoute<void>(
              source: source,
              builder: (_) => DayEntries(
                date: date,
                entries: group?.entries ?? const [],
                open: onOpen,
              ),
            ),
          );
          return Semantics(
            button: true,
            onTap: open,
            label: [
              DateFormat.yMMMMEEEEd().format(date),
              if (active) 'Today',
              '${group?.entries.length ?? 0} entries',
              ...?group?.labels,
            ].join(', '),
            child: ExcludeSemantics(
              child: InkWell(
                onTap: open,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(14),
                    border: active
                        ? Border.all(width: 2, color: const Color(0xffaa6900))
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: ink,
                          fontWeight: group != null
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      if (group != null)
                        Icon(CupertinoIcons.circle, size: 5, color: ink),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
