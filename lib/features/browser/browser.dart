import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../app/ports.dart';
import '../../core/markdown.dart';
import '../../design/bee.dart';
import '../../design/press.dart';
import '../capture/voice.dart';
import '../../core/emotions.dart' show moodName;
import '../capture/mood_dot.dart';
import '../honeycomb/comb_index.dart';
import '../honeycomb/honeycomb.dart';

enum ViewMode { honeycomb, list }

extension JournalItem on EntrySummary {
  /// An entry that only records how the writer felt, with no words or voice.
  bool get moodOnly =>
      title.trim().isEmpty && body.trim().isEmpty && prompt == null && type != 'Voice' && chosenMood != null;

  /// How many voice notes the entry places, so a list knows when to load them again.
  int get voiceCount => '![Voice note]('.allMatches(body).length;
  String get heading => title.trim().isNotEmpty
      ? title
      : moodOnly
      ? 'Feeling ${moodName(chosenMood!)}'
      : prompt ??
            switch (type == 'Voice' ? '' : plainText(body).split('\n').first) {
              '' => type == 'Voice' || voiceCount > 0 ? 'Voice note' : 'Untitled entry',
              final line => line,
            };

  /// The words under the heading, without the line the heading already shows.
  String get preview {
    final lines = plainText(body).split('\n');
    final used = title.trim().isEmpty && prompt == null && type != 'Voice';
    return lines.skip(used ? 1 : 0).firstOrNull ?? '';
  }
  CombEntry get cell => _Cell(this);
}

// reads its title only when shown, since that takes going through the whole entry
class _Cell extends CombEntry {
  _Cell(this.entry)
    : super(
        id: entry.id,
        createdAt: entry.createdAt,
        title: '',
        chosenMood: entry.chosenMood,
        voiceMood: entry.voiceMood,
        textMood: entry.textMood,
        voice: entry.type == 'Voice',
      );
  final EntrySummary entry;
  @override
  String get title => entry.heading;
}

class Browser extends StatefulWidget {
  const Browser({
    super.key,
    required this.entries,
    required this.open,
    required this.today,
    this.related,
    this.voices,
  });
  final List<EntrySummary> entries;
  final Future<List<EntryId>> Function(String query, List<EntrySummary> among)?
  related;
  final OpenReflection open;
  final DateTime today;

  /// The voice notes of an entry, so voice-only entries play right in the list.
  final Future<List<File>> Function(EntryId id)? voices;
  @override
  State<Browser> createState() => _BrowserState();
}

class _BrowserState extends State<Browser> {
  ViewMode mode = ViewMode.honeycomb;
  final search = TextEditingController();
  final searchFocus = FocusNode();
  Timer? wait;
  List<EntryId> close = const [];
  bool looking = false;

  // meaning search waits for a pause in typing, and a stale answer never replaces a newer one
  void searched(String text) {
    wait?.cancel();
    final q = text.trim();
    // the last answer stays up until the next one lands, so the list doesn't blink with every letter
    setState(() {
      looking = q.length >= 3 && widget.related != null;
      if (!looking) close = const [];
    });
    if (!looking) return;
    wait = Timer(const Duration(milliseconds: 350), () async {
      try {
        final ids = await widget.related!(q, sorted);
        if (mounted && search.text.trim() == q) setState(() => close = ids);
      } catch (_) {
        // word search still works when the model can't run
        if (mounted && search.text.trim() == q) close = const [];
      }
      if (mounted && search.text.trim() == q) setState(() => looking = false);
    });
  }

  late List<EntrySummary> sorted;
  late List<CombEntry> cells;
  late Map<EntryId, CombEntry> cellOf;
  void populate() {
    sorted = [...widget.entries]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    cells = sorted.map((e) => e.cell).toList();
    cellOf = {for (final c in cells) c.id: c};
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
    searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = search.text.trim().toLowerCase();
    final matches = query.isEmpty
        ? sorted
        : sorted
              .where(
                (e) => [e.title, e.prompt, e.body, e.type, cellOf[e.id]!.label]
                    .whereType<String>()
                    .any((v) => v.toLowerCase().contains(query)),
              )
              .toList();
    final groups = <DateTime, List<EntrySummary>>{};
    if (mode == ViewMode.list) {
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
          child: Column(
            children: [
              ListTile(
            onTap: () => widget.open(source, item.id),
            title: Text(cellOf[item.id]!.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                [
                  DateFormat.jm().format(item.createdAt.toLocal()),
                  if (item.type == 'Voice' && cellOf[item.id]!.title != 'Voice note') 'Voice note',
                  if (!item.moodOnly)
                    if (cellOf[item.id]!.label case final m?) moodName(m),
                ].join(' · '),
                if (item.preview case final p when p.isNotEmpty) p,
              ].join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: switch (cellOf[item.id]!.label) {
              final m? => MoodDot(m, radius: 5),
              null => null,
            },
          ),
              if (item.type == 'Voice' && widget.voices != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: EntryVoices(key: ValueKey((item.id, item.voiceCount)), count: item.voiceCount, load: () => widget.voices!(item.id)),
                ),
            ],
          ),
        ),
      ),
    );
    final shown = {for (final e in matches) e.id};
    final extra = [
      if (query.isNotEmpty)
        for (final id in close)
          if (!shown.contains(id)) ?sorted.where((e) => e.id == id).firstOrNull,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Journal',
                style: type.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Search journal',
              icon: const Icon(CupertinoIcons.search),
              onPressed: () {
                setState(() => mode = ViewMode.list);
                searchFocus.requestFocus();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        SegmentedButton<ViewMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ViewMode.honeycomb, label: Text('Honeycomb'), icon: Icon(CupertinoIcons.hexagon)),
            ButtonSegment(value: ViewMode.list, label: Text('List'), icon: Icon(CupertinoIcons.list_bullet)),
          ],
          selected: {mode},
          onSelectionChanged: (m) => setState(() => mode = m.first),
        ),
        const SizedBox(height: 16),
        if (mode == ViewMode.honeycomb)
          Honeycomb(entries: cells, today: widget.today, onOpen: widget.open, voices: widget.voices)
        else ...[
          TextField(
              controller: search,
              focusNode: searchFocus,
              onChanged: searched,
              decoration: InputDecoration(
                hintText: 'Search entries, moods or meaning',
                prefixIcon: const Icon(CupertinoIcons.search),
                suffixIcon: query.isEmpty ? null : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(CupertinoIcons.xmark_circle_fill),
                  onPressed: () {
                    search.clear();
                    searched('');
                  },
                ),
              ),
            ),
          if (matches.isEmpty && extra.isEmpty && !looking)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Bee(query.isNotEmpty ? 'worried' : 'write', size: 120),
                  const SizedBox(height: 12),
                  Text(
                    query.isNotEmpty ? 'No entries match that yet.' : 'Your first entry will appear here.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          for (final group in groups.entries) ...[
            Builder(
              builder: (_) => Padding(
                padding: const EdgeInsets.only(top: 20, bottom: 10),
                child: Text(
                  DateFormat.yMMMEd().format(group.key),
                  style: type.titleMedium,
                ),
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
