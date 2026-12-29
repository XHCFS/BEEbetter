import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../design/entry_route.dart';
import '../design/press.dart';
import '../features/browser/browser.dart';
import '../features/capture/writing.dart';
import '../features/setup/setup.dart';
import '../features/today/daily_card.dart';
import '../habit/streaks.dart';
import '../features/settings/settings.dart';
import 'ports.dart';

class JournalGate extends ConsumerStatefulWidget {
  const JournalGate({super.key});
  @override
  ConsumerState<JournalGate> createState() => _GateState();
}

class _GateState extends ConsumerState<JournalGate>
    with WidgetsBindingObserver {
  JournalId? selected, unlocked;
  bool authenticating = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        unlocked != null &&
        !authenticating) {
      setState(() => unlocked = null);
    }
  }

  Future<bool> authenticate() async {
    if (authenticating) return false;
    authenticating = true;
    try {
      return await ref.read(portsProvider).authenticate();
    } finally {
      authenticating = false;
    }
  }

  void select(JournalId id, {bool authorized = false}) {
    if (mounted) {
      setState(() {
        selected = id;
        unlocked = authorized ? id : null;
      });
    }
  }

  Widget setup({JournalInfo? journal, bool first = false}) {
    final ports = ref.read(portsProvider);
    return Setup(
      first: first,
      initial: journal?.settings ?? const JournalSettings(''),
      temporary: ports.temporary,
      onSubmit: (settings) async {
        if ((settings.locked || journal?.settings.locked == true) &&
            !await authenticate()) {
          throw StateError('Authentication cancelled');
        }
        final id = journal?.id ?? await ports.journals.create(settings);
        if (journal != null) await ports.journals.update(id, settings);
        if (!settings.plain) {
          try {
            await ports.guide.plan(id, settings.answers);
          } catch (_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Journal ready. Revisit setup to retry your routine.',
                  ),
                ),
              );
            }
          }
        }
        if (!mounted) return;
        ref.invalidate(dailyProvider(id));
        if (!first) {
          if (journal == null) {
            Navigator.pop(context);
          } else {
            _navigator.currentState?.pop();
          }
        }
        select(id, authorized: settings.locked);
      },
    );
  }

  Future<void> switcher(List<JournalInfo> journals, JournalId current) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Your journals')),
            for (final j in journals)
              ListTile(
                leading: Icon(
                  j.settings.locked ? Icons.lock_outline : Icons.book_outlined,
                ),
                title: Text(j.settings.name),
                trailing: j.id == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, j.id),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New journal'),
              onTap: () => Navigator.pop(ctx, ''),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice.isEmpty) {
      await configure();
    } else if (choice != current) {
      select(choice);
    }
  }

  Future<void> configure([JournalInfo? existing]) =>
      (existing == null ? Navigator.of(context) : _navigator.currentState!)
          .push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => setup(journal: existing),
            ),
          );

  @override
  Widget build(BuildContext context) => ref
      .watch(journalsProvider)
      .when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(journalsProvider),
              child: const Text('Retry opening journals'),
            ),
          ),
        ),
        data: (list) {
          if (list.isEmpty) return setup(first: true);
          final journal = list.firstWhere(
            (j) => j.id == selected,
            orElse: () => list.first,
          );
          if (_owner != journal.id) {
            _owner = journal.id;
            _navigator = GlobalKey<NavigatorState>();
          }
          final locked = journal.settings.locked && journal.id != unlocked;
          // Keep the entire nested route stack behind the lock, including the editor.
          return Stack(
            fit: StackFit.expand,
            children: [
              if (!locked || selected == journal.id)
                Offstage(
                  offstage: locked,
                  child: TickerMode(
                    enabled: !locked,
                    child: NavigatorPopHandler(
                      enabled: !locked,
                      onPopWithResult: (_) =>
                          _navigator.currentState?.maybePop(),
                      child: Navigator(
                        key: _navigator,
                        pages: [
                          MaterialPage<void>(
                            key: ValueKey(journal.id),
                            child: locked
                                ? const SizedBox.shrink()
                                : JournalShell(
                                    key: ValueKey(journal.id),
                                    journal: journal,
                                    switchJournal: () =>
                                        switcher(list, journal.id),
                                    configure: () => configure(journal),
                                  ),
                          ),
                        ],
                        onDidRemovePage: (_) {},
                      ),
                    ),
                  ),
                ),
              if (locked)
                Scaffold(
                  body: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline, size: 44),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () async {
                            if (await authenticate() &&
                                mounted &&
                                (selected ?? list.first.id) == journal.id) {
                              select(journal.id, authorized: true);
                            }
                          },
                          child: Text('Unlock ${journal.settings.name}'),
                        ),
                        TextButton(
                          onPressed: () => switcher(list, journal.id),
                          child: const Text('Switch journal'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
  var _navigator = GlobalKey<NavigatorState>();
  JournalId? _owner;
}

class JournalShell extends ConsumerStatefulWidget {
  const JournalShell({
    super.key,
    required this.journal,
    required this.switchJournal,
    required this.configure,
  });
  final JournalInfo journal;
  final VoidCallback switchJournal, configure;
  @override
  ConsumerState<JournalShell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<JournalShell> {
  int tab = 0;
  DateTime now = DateTime.now();
  Timer? midnight;
  JournalId get id => widget.journal.id;

  @override
  void initState() {
    super.initState();
    schedule();
  }

  void schedule() {
    final next = DateTime(now.year, now.month, now.day + 1);
    midnight = Timer(next.difference(DateTime.now()), () {
      setState(() => now = DateTime.now());
      ref.invalidate(dailyProvider(id));
      schedule();
    });
  }

  @override
  void dispose() {
    midnight?.cancel();
    super.dispose();
  }

  Future<bool> write(
    BuildContext source, {
    EntrySummary? entry,
    DailyPrompt? prompt,
  }) async {
    final ports = ref.read(portsProvider);
    final store = ports.store(id);
    final route = EntryRoute<bool>(
      source: source,
      builder: (_) => Writing(
        store: store,
        entry: entry,
        prompt: prompt?.content ?? entry?.prompt,
        step: prompt?.step ?? entry?.step,
        readMood: ports.readMood,
      ),
    );
    final changed = await Navigator.push(source, route);
    return changed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final entries = ref.watch(entriesProvider(id));
    final settings = widget.journal.settings;
    final temporary = ref.watch(portsProvider).temporary;
    return Scaffold(
      appBar: AppBar(
        title: Press(
          builder: (_) => TextButton(
            onPressed: widget.switchJournal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    settings.name,
                    overflow: TextOverflow.ellipsis,
                    style: type.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Icon(Icons.expand_more),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    SettingsPage(id: id, configure: () => widget.configure()),
              ),
            ),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.wb_sunny_outlined),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            label: 'Journal',
          ),
          NavigationDestination(icon: Icon(Icons.insights), label: 'Insights'),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(entriesProvider(id)),
                  child: const Text('Retry reading entries'),
                ),
              ),
              data: (rows) {
                final today = rows.where(
                  (e) => DateUtils.isSameDay(now, e.createdAt.toLocal()),
                );
                if (tab == 1) {
                  return Browser(
                    entries: rows,
                    today: now,
                    open: (source, key) => write(
                      source,
                      entry: rows.firstWhere((e) => e.id == key),
                    ),
                  );
                }
                if (tab == 2) return Insights(rows: rows);
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
                  children: [
                    Text(
                      DateFormat('EEEE, MMMM d').format(now),
                      style: type.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Today',
                      style: type.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (!settings.plain)
                      StreakPanel(
                        settings: settings,
                        entries: rows,
                        today: now,
                      ),
                    if (settings.enabled(Habit.daily)) ...[
                      DailyCard(
                        key: ValueKey((id, now.day, settings)),
                        id: id,
                        answered: today
                            .map((e) => e.step)
                            .whereType<SetStep>()
                            .toSet(),
                        write: (source, prompt) =>
                            write(source, prompt: prompt),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Press(
                      builder: (source) => !settings.enabled(Habit.daily)
                          ? FilledButton.icon(
                              onPressed: () => write(source),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Write freely'),
                            )
                          : OutlinedButton.icon(
                              onPressed: () => write(source),
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Write freely'),
                            ),
                    ),
                    if (temporary)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          'Preview · Entries last only for this session.',
                          style: type.bodySmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class Insights extends StatelessWidget {
  const Insights({super.key, required this.rows});
  final List<EntrySummary> rows;
  @override
  Widget build(BuildContext context) {
    final days = rows
        .map((r) => DateUtils.dateOnly(r.createdAt.toLocal()))
        .toSet();
    final totals = <String, int>{};
    for (final row in rows) {
      final label = row.cell.label;
      if (label != null) totals[label] = (totals[label] ?? 0) + 1;
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Insights', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 20),
        if (rows.isEmpty)
          const Text(
            'Your writing patterns will appear after your first entry.',
          )
        else
          Text(
            'You wrote ${rows.length} ${rows.length == 1 ? "entry" : "entries"} across ${days.length} ${days.length == 1 ? "day" : "days"}.',
          ),
        for (final e in totals.entries)
          ListTile(title: Text(e.key), trailing: Text('${e.value}')),
      ],
    );
  }
}
