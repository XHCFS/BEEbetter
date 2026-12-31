import 'dart:async';
import 'dart:io' show File;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:flutter/services.dart' show HapticFeedback, MethodChannel;
import 'package:material_ui/material_ui.dart';

import '../design/bee.dart';
import '../design/entry_route.dart';
import '../design/motion.dart';
import '../design/tokens.dart';
import '../design/press.dart';
import '../design/waiting.dart';
import '../features/browser/browser.dart';
import '../core/emotions.dart' show moodName;
import '../features/capture/mood_dot.dart';
import '../features/capture/mood_picker.dart';
import '../features/capture/recorder.dart' show recorderOpen;
import '../features/capture/voice.dart';
import '../features/capture/voice_entry.dart';
import '../features/capture/writing.dart';
import '../features/insights/findings.dart' show readAhead;
import '../features/insights/insights.dart';
import '../features/setup/setup.dart';
import '../features/today/daily_card.dart';
import '../habit/streaks.dart';
import '../features/settings/backup.dart';
import '../features/settings/settings.dart';
import 'ports.dart';
import 'prefs.dart';
import 'reminders.dart';
import 'warm.dart';
import 'widgets.dart';
import '../guide/safety.dart';

class JournalGate extends ConsumerStatefulWidget {
  const JournalGate({super.key});
  @override
  ConsumerState<JournalGate> createState() => _GateState();
}

class _GateState extends ConsumerState<JournalGate>
    with WidgetsBindingObserver {
  JournalId? selected, unlocked;
  bool authenticating = false;
  // counts trips to the background, so nothing unlocks after one that began before it
  int away = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    listenForTaps();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android sets alarms on the thread that draws, so they wait until there is nothing to see
    if (state == AppLifecycleState.paused) {
      final ports = ref.read(portsProvider);
      unawaited(reschedule(ports).catchError((_) {}));
      final journal = inUse(ref.read(journalsProvider).value ?? const [], ref.read(prefsProvider), selected);
      if (journal != null) unawaited(leavePrompts(ports.guide, journal).catchError((_) {}));
    }
    if (state == AppLifecycleState.paused && !authenticating) {
      away++;
      // a tap that found the journal locked must not start a recording days later
      unawaited(takeTap());
      if (unlocked != null) setState(() => unlocked = null);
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

  Future<bool> lock(JournalId id, bool on) async {
    if (!await authenticate() || !mounted) return false;
    // already unlocked for this visit, so the lock screen doesn't flash up at once
    select(id, authorized: true);
    final journals = ref.read(portsProvider).journals;
    final now = ref.read(journalsProvider).requireValue.firstWhere((j) => j.id == id).settings;
    await journals.update(id, now.copyWith(locked: on));
    // like every other settings change, so a swapped prompt doesn't come back
    if (mounted) ref.invalidate(dailyProvider(id));
    return true;
  }

  Future<void> ready(JournalInfo journal) => warm(ProviderScope.containerOf(context, listen: false), journal: journal);

  void select(JournalId id, {bool authorized = false}) {
    if (mounted) {
      ref.read(prefsProvider).write('journal', id).ignore();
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
      restore: switch (ports.backups) {
        null => null,
        final backups => () => BackupPage.open(context, backups),
      },
      onSubmit: (settings) async {
        if ((settings.locked || journal?.settings.locked == true) &&
            !await authenticate()) {
          throw StateError('Authentication cancelled');
        }
        final visit = away;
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
        await ready((id: id, settings: settings));
        if (!mounted) return;
        if (!first) {
          if (journal == null) {
            Navigator.pop(context);
          } else {
            _navigator.currentState?.pop();
          }
        }
        select(id, authorized: settings.locked && visit == away);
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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Your journals', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            for (final j in journals)
              ListTile(
                leading: Icon(
                  j.settings.locked ? CupertinoIcons.lock : CupertinoIcons.book,
                ),
                title: Text(j.settings.name),
                trailing: j.id == current ? const Icon(CupertinoIcons.checkmark) : null,
                onTap: () => Navigator.pop(ctx, j.id),
              ),
            ListTile(
              leading: const Icon(CupertinoIcons.add),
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
      // a locked one is read only after it is unlocked
      final next = journals.firstWhere((j) => j.id == choice);
      if (!next.settings.locked) await ready(next);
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
  Widget build(BuildContext context) {
    ref.listen(journalsProvider, (before, now) {
      bool remind(AsyncValue<List<JournalInfo>>? all) => all?.value?.any((j) => j.settings.enabled(Habit.reminders)) ?? false;
      if ((before?.hasValue ?? false) && remind(now) && !remind(before)) unawaited(allowReminders().catchError((_) {}));
    });
    return _build(context);
  }

  Widget _build(BuildContext context) => ref
      .watch(journalsProvider)
      .when(
        loading: () =>
            const Scaffold(body: Waiting()),
        error: (_, _) => Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(journalsProvider),
              child: const Text('Retry opening journals'),
            ),
          ),
        ),
        data: (list) {
          final journal = inUse(list, ref.read(prefsProvider), selected);
          if (journal == null) return setup(first: true);
          if (_owner != journal.id) {
            _owner = journal.id;
            _navigator = GlobalKey<NavigatorState>();
          }
          final locked = journal.settings.locked && journal.id != unlocked;
          if (!locked) _shown = journal.id;
          if (_hidden != journal.settings.locked) {
            _hidden = journal.settings.locked;
            unawaited(
              const MethodChannel('beebetter/screen').invokeMethod<void>('hide', _hidden).catchError((_) {}),
            );
          }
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
                            // once unlocked it stays alive out of sight, since open pages still call into it
                            child: locked && _shown != journal.id
                                ? const SizedBox.shrink()
                                : JournalShell(
                                    key: ValueKey(journal.id),
                                    journal: journal,
                                    switchJournal: () =>
                                        switcher(list, journal.id),
                                    configure: () => configure(journal),
                                    lock: (on) => lock(journal.id, on),
                                    locked: locked,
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
                        const Bee('lock', size: 140),
                        const SizedBox(height: 20),
                        Text('${journal.settings.name} is locked', style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () async {
                            if (!await authenticate() || !mounted) return;
                            final visit = away;
                            await ready(journal);
                            if (mounted && visit == away && inUse(list, ref.read(prefsProvider), selected)?.id == journal.id) {
                              select(journal.id, authorized: true);
                            }
                          },
                          child: const Text('Unlock'),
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
  JournalId? _owner, _shown;
  bool _hidden = false;
}

class JournalShell extends ConsumerStatefulWidget {
  const JournalShell({
    super.key,
    required this.journal,
    required this.switchJournal,
    required this.configure,
    required this.lock,
    required this.locked,
  });
  final JournalInfo journal;
  final VoidCallback switchJournal, configure;

  /// Turns the device lock for this journal on or off, false when it could not confirm who is asking.
  final Future<bool> Function(bool on) lock;

  /// Whether it is out of sight behind the lock.
  final bool locked;
  @override
  ConsumerState<JournalShell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<JournalShell> {
  int tab = 0;
  bool opening = false;
  // tabs keep their place once visited, and one out of sight waits with rebuilding until it is shown
  final pages = <Widget>[for (var i = 0; i < 3; i++) const SizedBox.shrink()];
  DateTime now = DateTime.now();
  Timer? midnight;
  JournalId get id => widget.journal.id;

  @override
  void initState() {
    super.initState();
    schedule();
    taps.addListener(answer);
    WidgetsBinding.instance.addPostFrameCallback((_) => answer());
  }

  @override
  void didUpdateWidget(JournalShell old) {
    super.didUpdateWidget(old);
    if (old.locked && !widget.locked) unawaited(answer());
  }

  /// Opens what a home screen widget was tapped for.
  Future<void> answer() async {
    // the tap waits until the journal is unlocked
    if (widget.locked) return;
    final what = await takeTap();
    // a recording under way stays, and so does a page over the whole app, like a running backup
    if (what == null || !mounted || recorderOpen || Navigator.of(context, rootNavigator: true).canPop()) return;
    final prompt = switch (what) {
      'prompt' || 'speak' when widget.journal.settings.enabled(Habit.daily) => await next().catchError((_) => null),
      _ => null,
    };
    if (!mounted) return;
    unawaited(switch (what) {
      'record' || 'speak' => speak(context, prompt: prompt),
      _ => write(context, prompt: prompt),
    });
  }

  // today's next prompt to answer, null when the set is finished
  Future<DailyPrompt?> next() async {
    final ports = ref.read(portsProvider);
    final set = await ports.guide.today(id), rows = await ports.store(id).watch((text: '')).first;
    final done = {for (final e in rows) ?e.step};
    return set.where((q) => !done.contains(q.step)).firstOrNull;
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
    taps.removeListener(answer);
    super.dispose();
  }

  // one item per note being written out, as an entry can have several at once
  final writing = ValueNotifier<List<EntryId>>(const []);

  // a voice-only entry: the recording is kept first, its words and mood follow in the background
  // everything is read before the recorder opens, as a locked journal takes this page away when the phone sleeps
  Future<void> speak(BuildContext source, {DailyPrompt? prompt}) async {
    final ports = ref.read(portsProvider);
    final store = ports.store(id);
    final file = await recordVoice(source, prompt: prompt?.content);
    if (file == null) return;
    try {
      await keep(ports, store, file, prompt);
    } catch (_) {
      if (mounted) sayNotSaved(context);
    }
  }

  Future<void> keep(AppPorts ports, JournalStore store, File file, DailyPrompt? prompt, {String? mood}) async {
    EntryId? entry;
    try {
      entry = await store.save((id: null, title: '', body: '', prompt: prompt?.content, step: prompt?.step));
      final name = await store.attachVoice(entry, file, alone: true);
      final link = '![Voice note]($name)';
      await store.save((id: entry, title: '', body: link, prompt: prompt?.content, step: prompt?.step));
      if (mood != null) await store.setMood(entry, chosen: mood);
      final saved = (await store.voicesOf(entry)).where((f) => f.path.endsWith(name)).firstOrNull;
      if (saved != null) unawaited(writeOut(ports, store, entry, saved, link));
    } catch (_) {
      if (entry != null && (await store.voicesOf(entry)).isEmpty) await store.remove(entry);
      rethrow;
    }
  }

  // puts a note's words under it and reads the mood from them
  // tone of voice is a last resort because people compose themselves when recording
  Future<void> writeOut(AppPorts ports, JournalStore store, EntryId entry, File file, String link) async {
    writing.value = [...writing.value, entry];
    String? words;
    try {
      words = await ports.speech?.transcribe(file).catchError((_) => null);
      // read again after the wait, so anything typed meanwhile is kept
      final e = await store.load(entry);
      if (words != null) {
        final body = afterLink(e.body, link, words);
        await store.save((id: entry, title: e.title, body: body, prompt: e.prompt, step: e.step));
        await readWords(ports, store, entry);
      }
      // a word or two says too little to read a mood from
      if ((await store.load(entry)).textMood == null) {
        final m = await ports.readVoiceMood(file);
        if (m != null) await store.setMood(entry, voice: m);
      }
    } catch (_) {
      // the recording is already kept, and the entry may have been deleted meanwhile
    } finally {
      writing.value = [...writing.value]..remove(entry);
    }
    if (words != null) offerSupport(words);
  }

  Future<void> readWords(AppPorts ports, JournalStore store, EntryId entry) async {
    final words = transcriptOf((await store.load(entry)).body);
    if (words.isEmpty) return;
    final read = await ports.readMood(words);
    if (read != null) await store.setMood(entry, text: read);
  }

  // spoken words get the same gentle check as written ones
  void offerSupport(String words) {
    if (mounted && soundsLikeCrisis(words)) unawaited(showSupport(context, afterEntry: true));
  }

  // a mood on its own, for days when there is nothing to write
  Future<void> logMood(BuildContext source) async {
    final ports = ref.read(portsProvider);
    final store = ports.store(id);
    final mood = await pickMood(source, ref.read(moodMethodProvider), null);
    if (mood == null) return;
    EntryId? entry;
    try {
      entry = await store.save((id: null, title: '', body: '', prompt: null, step: null));
      await store.setMood(entry, chosen: mood);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save the mood. Check that this phone has free space.')),
        );
      }
      if (entry != null) await store.remove(entry).catchError((_) {});
    }
  }

  Future<bool> write(
    BuildContext source, {
    EntrySummary? entry,
    DailyPrompt? prompt,
  }) async {
    final ports = ref.read(portsProvider);
    final store = ports.store(id);
    final method = ref.read(moodMethodProvider);
    // read before the page opens, so it arrives complete, and a second tap meanwhile is ignored
    if (opening) return false;
    opening = true;
    final voices = entry == null ? const <File>[] : await store.voicesOf(entry.id).catchError((_) => const <File>[]);
    final folder = entry == null ? null : await store.folderOf(entry.id).catchError((_) => null);
    final speechReady = entry?.type == 'Voice' ? await ports.speech?.ready().catchError((_) => false) : null;
    opening = false;
    if (!source.mounted) return false;
    // an older entry marked as voice may hold a title, which only the editor shows
    if (entry != null && entry.type == 'Voice' && entry.title.trim().isEmpty) {
      final changed = await Navigator.of(source).push<bool>(MaterialPageRoute(
            builder: (_) => VoiceEntry(
              store: store,
              entry: entry,
              voices: voices,
              method: method,
              writing: writing,
              writeOut: (file, link) => writeOut(ports, store, entry.id, file, link),
              speech: ports.speech,
              speechReady: speechReady,
            ),
          )) ??
          false;
      // corrected words can change the mood they carry, and a deleted entry is simply gone
      if (changed) {
        try {
          final words = transcriptOf((await store.load(entry.id)).body);
          unawaited(readWords(ports, store, entry.id).catchError((_) {}));
          if (words != transcriptOf(entry.body)) offerSupport(words);
        } catch (_) {
          // nothing left to read
        }
      }
      return changed;
    }
    final route = EntryRoute<bool>(
      source: source,
      builder: (_) => Writing(
        store: store,
        entry: entry,
        voices: voices,
        folder: folder,
        prompt: prompt?.content ?? entry?.prompt,
        step: prompt?.step ?? entry?.step,
        speak: prompt == null ? null : (file, mood) => keep(ports, store, file, prompt, mood: mood),
        readMood: ports.readMood,
        readVoiceMood: ports.readVoiceMood,
        transcribe: ports.speech?.transcribe,
        concern: () => showSupport(source, afterEntry: true),
        moodMethod: method,
        openLinked: (title) async {
          final all = await store.watch((text: '')).first;
          final hit = all.where((e) => e.title.trim().toLowerCase() == title.toLowerCase()).firstOrNull;
          if (!source.mounted) return;
          if (hit == null) {
            ScaffoldMessenger.of(source).showSnackBar(SnackBar(content: Text('No entry called “$title” yet.')));
          } else {
            await write(source, entry: hit);
          }
        },
      ),
    );
    return await Navigator.push(source, route) ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final entries = ref.watch(entriesProvider(id));
    final settings = widget.journal.settings;
    // watched on every tab, so Insights opens with it already there
    final fit = settings.enabled(Habit.daily) ? ref.watch(fitProvider(id)).value : null;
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
                const SizedBox(width: 2),
                const Icon(CupertinoIcons.chevron_down, size: 14),
              ],
            ),
          ),
        ),
        centerTitle: false,
        actions: [
          Press(
            builder: (source) => IconButton(
              tooltip: 'New entry',
              onPressed: () => write(source),
              icon: const Icon(CupertinoIcons.square_pencil),
            ),
          ),
          Press(
            builder: (_) => IconButton(
              tooltip: 'Settings',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      SettingsPage(id: id, configure: () => widget.configure(), lock: (on) => widget.lock(on)),
                ),
              ),
              icon: const Icon(CupertinoIcons.gear),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      // a hairline on top sets it apart from the page
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).dividerTheme.color!, width: 0.5)),
        ),
        child: LayoutBuilder(
          // the page changes as the finger lands, as waiting for it to lift is felt
          // below the bar a swipe to leave the app begins, which must not change it
          builder: (context, bar) => Listener(
            onPointerDown: (e) => e.localPosition.dy < NavigationBarTheme.of(context).height!
                ? show((e.localPosition.dx * pages.length / bar.maxWidth).floor().clamp(0, pages.length - 1))
                : null,
            child: NavigationBar(
              selectedIndex: tab,
              animationDuration: Motion.fadeOut,
              onDestinationSelected: show,
              destinations: const [
                NavigationDestination(
                  icon: Icon(CupertinoIcons.sun_max),
                  selectedIcon: Icon(CupertinoIcons.sun_max_fill),
                  label: 'Today',
                ),
                NavigationDestination(
                  icon: Icon(CupertinoIcons.book),
                  selectedIcon: Icon(CupertinoIcons.book_fill),
                  label: 'Journal',
                ),
                NavigationDestination(
                  icon: Icon(CupertinoIcons.chart_bar),
                  selectedIcon: Icon(CupertinoIcons.chart_bar_fill),
                  label: 'Insights',
                ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: entries.when(
              loading: () => const Waiting(),
              error: (_, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(entriesProvider(id)),
                  child: const Text('Retry reading entries'),
                ),
              ),
              data: (rows) {
                // a page under the editor waits too, so saving while you type costs nothing here
                if (pages[tab] is SizedBox || ModalRoute.isCurrentOf(context) != false) {
                  pages[tab] = page(tab, rows, fit);
                  unawaited(prepare(rows));
                }
                return IndexedStack(
                  index: tab,
                  sizing: StackFit.expand,
                  children: [for (final (i, p) in pages.indexed) TickerMode(enabled: i == tab, child: p)],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  void show(int i) {
    if (i == tab) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(playAlone(null));
    setState(() => tab = i);
  }

  // the entries the tabs out of sight were last made ready for
  List<EntrySummary>? ready;

  // tabs out of sight are built while nothing moves, so a tap on one finds it finished
  Future<void> prepare(List<EntrySummary> rows) async {
    if (identical(ready, rows)) return;
    ready = rows;
    await stillness();
    await readAhead(rows);
    for (var i = 1; i < pages.length; i++) {
      await stillness();
      if (!mounted || !identical(ready, rows)) return;
      if (i == tab) continue;
      final settings = widget.journal.settings;
      setState(() => pages[i] = page(i, rows, settings.enabled(Habit.daily) ? ref.read(fitProvider(id)).value : null));
    }
  }

  Widget page(int tab, List<EntrySummary> rows, PromptFit? fit) {
    final type = Theme.of(context).textTheme;
    final settings = widget.journal.settings;
    final today = rows.where(
      (e) => DateUtils.isSameDay(now, e.createdAt.toLocal()),
    );
    if (tab == 1) {
      return Browser(
        entries: rows,
        voices: ref.read(portsProvider).store(id).voicesOf,
        related: ref.read(portsProvider).related,
        today: now,
        open: (source, key) => write(
          source,
          entry: rows.firstWhere((e) => e.id == key),
        ),
      );
    }
    if (tab == 2) {
      return Insights(
        rows: rows,
        now: now,
        voices: ref.read(portsProvider).store(id).voicesOf,
        open: (source, key) => write(source, entry: rows.firstWhere((e) => e.id == key)),
        fit: fit,
        bringBack: (exercise) async {
          await ref.read(portsProvider).guide.bringBack(id, exercise);
          ref.invalidate(fitProvider(id));
        },
        reminder: !settings.plain && settings.enabled(Habit.reminders) ? settings.reminder : null,
        remindAt: (minute) async {
          final ports = ref.read(portsProvider);
          await ports.journals.update(id, settings.copyWith(reminder: minute));
        },
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 36),
      children: [
        Text(
          DateFormat('EEEE, MMMM d').format(now).toUpperCase(),
          style: type.labelSmall?.copyWith(letterSpacing: 0.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(greeting(now), style: type.headlineLarge),
        const SizedBox(height: 20),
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
            write: (source, prompt) => write(source, prompt: prompt),
            speak: (source, prompt) => speak(source, prompt: prompt),
          ),
          const SizedBox(height: 12),
        ],
        // writing and speaking sit side by side as equal ways to begin
        Row(
          children: [
            Expanded(
              child: Press(
                builder: (source) => _Start(
                  icon: CupertinoIcons.pencil,
                  label: 'Write freely',
                  strong: !settings.enabled(Habit.daily),
                  onTap: () => write(source),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Press(
                builder: (source) => _Start(
                  icon: CupertinoIcons.mic_fill,
                  label: 'Voice note',
                  honey: true,
                  onTap: () => speak(source),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _MoodRow(
          last: today.where((e) => e.moodOnly).firstOrNull,
          onTap: logMood,
        ),
        for (final e in rows.where((e) => e.type == 'Voice' && DateUtils.isSameDay(e.createdAt.toLocal(), now)))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Press(
              builder: (source) => Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(CupertinoIcons.waveform),
                      title: Text(e.prompt ?? 'Voice note', maxLines: 2, overflow: TextOverflow.ellipsis, style: type.titleMedium),
                      subtitle: Text(
                        [DateFormat.jm().format(e.createdAt.toLocal()), if (e.preview.isNotEmpty) e.preview].join('\n'),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => write(source, entry: e),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      child: EntryVoices(key: ValueKey((e.id, e.voiceCount)), count: e.voiceCount, load: () => ref.read(portsProvider).store(id).voicesOf(e.id)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (ref.read(portsProvider).temporary)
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
  }
}

/// Morning from five to noon, afternoon until six, evening the rest.
String greeting(DateTime now) => now.hour < 5
    ? 'Hi, night owl'
    : now.hour < 12
        ? 'Good morning'
        : now.hour < 18
            ? 'Good afternoon'
            : 'Good evening';

/// A large tile that starts an entry, by writing or by voice.
class _Start extends StatelessWidget {
  const _Start({required this.icon, required this.label, required this.onTap, this.honey = false, this.strong = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool honey, strong;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = honey ? BeeTheme.honey : strong ? scheme.onSurface : scheme.surfaceContainerLow;
    final fg = honey ? BeeTheme.ink : strong ? scheme.surface : scheme.onSurface;
    return Semantics(
      button: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(BeeTheme.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(BeeTheme.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: fg, size: 24),
                const SizedBox(height: 18),
                Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Logs a mood with nothing else, and shows the latest one logged today.
class _MoodRow extends StatelessWidget {
  const _MoodRow({required this.last, required this.onTap});
  final EntrySummary? last;
  final void Function(BuildContext source) onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final mood = last?.chosenMood;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(BeeTheme.radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(BeeTheme.radius),
        onTap: () => onTap(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              if (mood == null)
                Icon(CupertinoIcons.smiley, color: scheme.onSurface)
              else
                MoodDot(mood, radius: 11),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(mood == null ? 'Log how you feel' : 'Feeling ${moodName(mood)}', style: type.titleMedium),
                    Text(
                      mood == null
                          ? 'Just the mood, no writing needed.'
                          : 'At ${DateFormat.jm().format(last!.createdAt.toLocal())} · tap to log again',
                      style: type.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(CupertinoIcons.chevron_right, size: 16, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
