import '../features/honeycomb/comb_index.dart';
import '../features/honeycomb/honeycomb.dart';
import '../design/press.dart';
import '../design/entry_route.dart';
import 'package:flutter/services.dart';
import 'profile.dart';
import 'setup.dart';
import '../widgets/background_gradient.dart';

import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoTabBar;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/database/app_database.dart' show Prompt;
import 'editor.dart';
import 'journal.dart';

const destinations = [
  (Icons.wb_sunny_outlined, 'Today'),
  (Icons.auto_stories_outlined, 'Journal'),
  (Icons.insights, 'Insights'),
];

class Home extends StatefulWidget {
  final Journal journal;
  final Profile initial;
  const Home({
    super.key,
    required this.journal,
    this.initial = const Profile(configured: true),
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  late Profile profile = widget.initial;
  Future<void> settings() async {
    final updated = await Navigator.push<Profile>(
      context,
      MaterialPageRoute(
        builder: (ctx) => Setup(
          journal: widget.journal,
          initial: profile,
          onSaved: (p) => Navigator.pop(ctx, p),
        ),
      ),
    );
    if (!mounted || updated == null) return;
    setState(() => profile = updated);
    await suggest();
  }

  int tab = 0;
  bool timeline = false;
  final filingTarget = GlobalKey();
  List<CombEntry> snapshot = const [];
  final search = TextEditingController();
  DateTime? day;
  int period = 7;
  List<Entry>? entries;
  bool failed = false;
  bool loadingPrompts = false;
  List<Prompt> prompts = [];
  Timer? midnight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    suggest();
    scheduleDay();
  }

  void scheduleDay() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        setState(() {});
        suggest();
        scheduleDay();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      scheduleDay();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    midnight?.cancel();
    search.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    try {
      final results = await widget.journal.entries();
      if (mounted) {
        setState(() {
          entries = results;
          snapshot = [
            for (final entry in results)
              CombEntry(
                id: entry.record.id.toString(),
                title: entry.heading,
                createdAt: entry.record.createdAt,
                chosenMood: entry.mood?.name,
              ),
          ];
          failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> suggest({Prompt? skip}) async {
    if (loadingPrompts) return;
    setState(() => loadingPrompts = true);
    try {
      if (skip != null) {
        await widget.journal.interact(skip.id, completed: false);
      }
      final next = await widget.journal.prompts();
      if (next.length > 1 &&
          next.first.id == (skip ?? prompts.firstOrNull)?.id) {
        next.add(next.removeAt(0));
      }
      if (mounted) setState(() => prompts = next);
    } catch (_) {
      if (mounted) setState(() => prompts = []);
    } finally {
      if (mounted) setState(() => loadingPrompts = false);
    }
  }

  Future<bool> edit(BuildContext source, {Entry? entry, Prompt? prompt}) async {
    final route = EntryRoute<String>(
      source: source,
      fileTo: (result) => result == 'Entry saved' && entry == null
          ? filingTarget.currentContext
          : null,
      builder: (_) => Editor(
        journal: widget.journal,
        entry: entry,
        prompt: prompt ?? entry?.prompt,
      ),
    );
    final message = await Navigator.push(context, route);
    await route.completed;
    if (!mounted || message == null) return false;
    if (message == "Entry saved") HapticFeedback.lightImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
    await refresh();
    if (mounted) suggest();
    return true;
  }

  Future<void> pickDate() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: day ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (date != null && mounted) setState(() => day = date);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 720 && size.height >= 420;
    final theme = Theme.of(context);
    final ios = theme.platform == TargetPlatform.iOS;
    void select(int value) => setState(() => tab = value);
    final bar = ios
        ? CupertinoTabBar(
            currentIndex: tab,
            onTap: select,
            activeColor: theme.colorScheme.primary,
            items: [
              for (final d in destinations)
                BottomNavigationBarItem(icon: Icon(d.$1), label: d.$2),
            ],
          )
        : NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: select,
            destinations: [
              for (final d in destinations)
                NavigationDestination(icon: Icon(d.$1), label: d.$2),
            ],
          );
    return Scaffold(
      bottomNavigationBar: wide ? null : bar,
      body: BackgroundGradient(
        body: SafeArea(
          child: Row(
            children: [
              if (wide)
                NavigationRail(
                  selectedIndex: tab,
                  onDestinationSelected: select,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final d in destinations)
                      NavigationRailDestination(
                        icon: Icon(d.$1),
                        label: Text(d.$2),
                      ),
                  ],
                ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: content(theme),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget content(ThemeData theme) {
    final colors = theme.colorScheme;
    final now = DateTime.now();
    final today = tab == 0;
    final rows = entries ?? [];
    final browsing = tab == 1 && !timeline && search.text.isEmpty;
    final visible = tab == 2 || browsing
        ? <Entry>[]
        : rows
              .where(
                (e) => today
                    ? DateUtils.isSameDay(now, e.record.createdAt)
                    : (day == null ||
                              DateUtils.isSameDay(day, e.record.createdAt)) &&
                          e.matches(search.text),
              )
              .toList();
    final prompt = prompts.firstOrNull;
    final widgets = <Widget>[
      Row(
        children: [
          Icon(Icons.hive_outlined, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              today ? DateFormat('EEEE, MMMM d').format(now) : 'BEEbetter',
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.primary,
              ),
            ),
          ),
          if (today)
            IconButton(
              tooltip: "Profile & goals",
              onPressed: settings,
              icon: const Icon(Icons.person_outline),
            ),
          if (tab == 1)
            Press(
              builder: (source) => IconButton(
                tooltip: 'New entry',
                onPressed: () => edit(source),
                icon: const Icon(Icons.add),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        today
            ? (now.hour < 12
                      ? 'Good morning'
                      : now.hour < 18
                      ? 'Good afternoon'
                      : 'Good evening') +
                  (profile.name.isEmpty ? '' : ', ${profile.name}')
            : destinations[tab].$2,
        style: theme.textTheme.headlineLarge?.copyWith(
          letterSpacing: -0.8,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 24),
      if (failed)
        OutlinedButton(
          onPressed: refresh,
          child: const Text('Couldn’t read entries. Retry'),
        ),
      if (today) ...[
        WeekStrip(
          todayKey: filingTarget,
          entries: rows,
          now: now,
          onDay: (date) {
            setState(() {
              day = date;
              tab = 1;
              timeline = true;
              search.clear();
            });
          },
        ),
        const SizedBox(height: 24),
        Press(
          builder: (source) => FilledButton.icon(
            onPressed: () => edit(source),
            icon: const Icon(Icons.edit_outlined),
            label: const Text('New entry'),
          ),
        ),
        const SizedBox(height: 20),
        Press(
          builder: (source) => Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.primaryContainer, colors.secondaryContainer],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  prompt?.category?.replaceAll('_', ' ').toUpperCase() ??
                      'GUIDED REFLECTION',
                  style: theme.textTheme.labelLarge?.copyWith(
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                if (prompt != null) ...[
                  Text(
                    prompt.content,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontFamily: 'serif',
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: loadingPrompts
                            ? null
                            : () => edit(source, prompt: prompt),
                        child: const Text('Reflect'),
                      ),
                      TextButton.icon(
                        onPressed: loadingPrompts
                            ? null
                            : () => suggest(skip: prompt),
                        icon: const Icon(Icons.shuffle),
                        label: const Text('Another prompt'),
                      ),
                    ],
                  ),
                ] else if (loadingPrompts)
                  const LinearProgressIndicator()
                else
                  TextButton(
                    onPressed: () => suggest(),
                    child: const Text('Prompts unavailable. Retry'),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text('Today’s entries', style: theme.textTheme.titleLarge),
      ] else if (tab == 1) ...[
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: 'Search entries or moods',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(search.clear),
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        if (search.text.isEmpty)
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Honeycomb'),
                selected: !timeline,
                onSelected: (_) => setState(() {
                  timeline = false;
                  day = null;
                }),
              ),
              ChoiceChip(
                label: const Text('Timeline'),
                selected: timeline,
                onSelected: (_) => setState(() => timeline = true),
              ),
            ],
          ),
        if (browsing) ...[
          const SizedBox(height: 16),
          Honeycomb(
            entries: snapshot,
            today: now,
            todayKey: filingTarget,
            onOpen: (source, id) => edit(
              source,
              entry: rows.firstWhere((e) => e.record.id.toString() == id),
            ),
          ),
        ] else
          Align(
            alignment: Alignment.centerLeft,
            child: day == null
                ? TextButton.icon(
                    onPressed: pickDate,
                    icon: const Icon(Icons.calendar_today_outlined),
                    label: const Text('Filter by date'),
                  )
                : InputChip(
                    label: Text(DateFormat.yMMMd().format(day!)),
                    onPressed: pickDate,
                    onDeleted: () => setState(() => day = null),
                  ),
          ),
      ] else
        ...insights(theme, rows, now),
      if (entries == null && !failed) const LinearProgressIndicator(),
      if (!browsing && tab != 2 && visible.isEmpty && entries != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 28),
          child: Text(
            today
                ? 'Write a few lines or record a voice note to start your day’s journal.'
                : rows.isEmpty
                ? 'Your saved reflections will appear here.'
                : 'No entries match these filters.',
          ),
        ),
    ];
    return ListView.builder(
      key: PageStorageKey(tab),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 48),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: widgets.length + (tab == 2 ? 0 : visible.length),
      itemBuilder: (context, index) {
        if (index < widgets.length) return widgets[index];
        final e = visible[index - widgets.length];
        return Press(
          builder: (source) => Card.filled(
            margin: const EdgeInsets.only(top: 12),
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 8,
              ),
              onTap: () => edit(source, entry: e),
              leading: Icon(
                e.voice ? Icons.graphic_eq : Icons.notes,
                color: colors.primary,
              ),
              title: Text(
                e.heading,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  DateFormat(
                    today ? 'h:mm a' : 'MMM d, y • h:mm a',
                  ).format(e.record.createdAt),
                  if (e.mood != null) e.mood!.name,
                  if (e.record.title != null && e.prompt != null)
                    '\n${e.prompt!.content}',
                  if (e.record.content != null) '\n${e.record.content}',
                ].join('  '),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> insights(ThemeData theme, List<Entry> rows, DateTime now) {
    final start = DateTime(now.year, now.month, now.day - period + 1);
    final sample = rows
        .where(
          (e) =>
              !e.record.createdAt.isBefore(start) &&
              !e.record.createdAt.isAfter(now),
        )
        .toList();
    final days = sample
        .map((e) => DateUtils.dateOnly(e.record.createdAt))
        .toSet();
    final counts = frequencies(sample).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      Wrap(
        spacing: 10,
        children: [
          for (final d in [7, 30, 90])
            ChoiceChip(
              label: Text('$d days'),
              selected: period == d,
              onSelected: (_) {
                if (period != d) {
                  HapticFeedback.selectionClick();
                  setState(() => period = d);
                }
              },
            ),
        ],
      ),
      const SizedBox(height: 24),
      Text(
        "${sample.length} ${sample.length == 1 ? 'entry' : 'entries'} across "
        "${days.length} ${days.length == 1 ? 'day' : 'days'}",
        style: theme.textTheme.titleLarge,
      ),
      const SizedBox(height: 24),
      Text('Moods you saved', style: theme.textTheme.titleMedium),
      if (counts.isEmpty)
        const Text('Add a mood to a reflection to see patterns here.'),
      for (final count in counts) ...[
        const SizedBox(height: 18),
        Text('${count.key.name}  ·  ${count.value} of ${sample.length}'),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: count.value / sample.length,
          minHeight: 10,
          borderRadius: BorderRadius.circular(6),
        ),
      ],
    ];
  }
}

/// A rolling week gives dates a direct link to the corresponding reflections.
class WeekStrip extends StatelessWidget {
  final List<Entry> entries;
  final DateTime now;
  final GlobalKey todayKey;
  final ValueChanged<DateTime> onDay;

  const WeekStrip({
    super.key,
    required this.entries,
    required this.now,
    required this.todayKey,
    required this.onDay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final days = <DateTime, int>{};
    for (final e in entries) {
      final d = DateUtils.dateOnly(e.record.createdAt);
      days[d] = (days[d] ?? 0) + 1;
    }
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth / 7).clamp(48.0, 100.0).toDouble();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: Row(
            children: List.generate(7, (i) {
              final date = DateTime(now.year, now.month, now.day + i - 6);
              final count = days[date] ?? 0;
              final active = i == 6;
              final ink = active ? colors.onPrimaryContainer : colors.onSurface;
              return Semantics(
                button: true,
                onTap: () => onDay(date),
                label:
                    '${DateFormat.yMMMMEEEEd().format(date)}, '
                    '$count ${count == 1 ? "entry" : "entries"}',
                child: ExcludeSemantics(
                  child: SizedBox(
                    width: width,
                    child: Material(
                      color: active ? colors.primaryContainer : colors.surface,
                      borderRadius: BorderRadius.circular(26),
                      child: InkWell(
                        onTap: () => onDay(date),
                        borderRadius: BorderRadius.circular(26),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            children: [
                              Text(
                                DateFormat('EEEEE').format(date),
                                style: TextStyle(color: ink),
                              ),
                              Text(
                                '${date.day}',
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Icon(
                                count > 0
                                    ? Icons.hexagon
                                    : Icons.hexagon_outlined,
                                key: active ? todayKey : null,
                                size: 12,
                                color: count > 0
                                    ? colors.primary
                                    : colors.outline,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      },
    );
  }
}
