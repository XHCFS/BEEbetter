import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/prefs.dart';
import '../../core/emotions.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart' show moodTint;

const quickMoods = ['happy', 'calm', 'neutral', 'sad', 'anxious', 'angry'];

String _title(String w) => w[0].toUpperCase() + w.substring(1);

/// Asks how the writer feels, in the way they chose in Settings, and returns the word.
Future<String?> pickMood(
  BuildContext context,
  MoodMethod method,
  String? current,
) async {
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MoodSheet(method: method, current: current),
  );
  if (picked != null) HapticFeedback.selectionClick();
  return picked;
}

/// What each way of logging a mood is called.
String moodMethodName(MoodMethod m) => switch (m) {
  MoodMethod.quick => 'Quick',
  MoodMethod.meter => 'Mood meter',
  MoodMethod.wheel => 'Feelings wheel',
  MoodMethod.plutchik => 'Plutchik',
};

/// One line on how each way works, for choosing between them.
String moodMethodHint(MoodMethod m) => switch (m) {
  MoodMethod.quick => 'Six moods, one tap.',
  MoodMethod.meter => 'Pleasantness and energy first, then the precise word.',
  MoodMethod.wheel => 'A core feeling first, then a more specific one.',
  MoodMethod.plutchik => 'Eight basic emotions, each mild, plain or intense.',
};

/// The question at the top of the mood sheet.
String moodMethodAsk(MoodMethod m) => switch (m) {
  MoodMethod.quick => 'Pick the closest one.',
  MoodMethod.meter => 'How pleasant, and how much energy? Then find the word.',
  MoodMethod.wheel => 'Start broad, then find the word that fits best.',
  MoodMethod.plutchik => 'Pick the emotion, then how strongly you feel it, mildest first.',
};

/// The ways of logging a mood, each with a line on how it works, the chosen one ticked.
class MoodMethodList extends StatelessWidget {
  const MoodMethodList({super.key, required this.method, required this.onChanged});
  final MoodMethod method;
  final ValueChanged<MoodMethod> onChanged;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(BeeTheme.radius),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final m in MoodMethod.values) ...[
            if (m.index > 0) const Divider(),
            ListTile(
              title: Text(moodMethodName(m)),
              subtitle: Text(moodMethodHint(m)),
              trailing: method == m
                  ? const Icon(CupertinoIcons.checkmark_alt_circle_fill, color: BeeTheme.honey)
                  : Icon(CupertinoIcons.circle, color: scheme.outlineVariant),
              onTap: () => onChanged(m),
            ),
          ],
        ],
      ),
    );
  }
}

/// Settings page for choosing how moods are logged.
class MoodMethodPage extends ConsumerWidget {
  const MoodMethodPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('How you log a mood')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        MoodMethodList(
          method: ref.watch(moodMethodProvider),
          onChanged: ref.read(moodMethodProvider.notifier).select,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'You can switch any time. Moods you already logged keep their words.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    ),
  );
}

class _MoodSheet extends StatefulWidget {
  const _MoodSheet({required this.method, required this.current});
  final MoodMethod method;
  final String? current;
  @override
  State<_MoodSheet> createState() => _MoodSheetState();
}

class _MoodSheetState extends State<_MoodSheet> {
  // the corner of the mood meter or the core of the wheel chosen first
  late Object? first = switch (widget.method) {
    MoodMethod.meter =>
      emotionOf(widget.current) == null
          ? null
          : corners.indexWhere(
              (c) =>
                  c.pleasant == emotionOf(widget.current)!.pleasant &&
                  c.energetic == emotionOf(widget.current)!.energetic,
            ),
    MoodMethod.wheel => emotionOf(widget.current)?.core,
    MoodMethod.plutchik => plutchik.where((p) => p.words.contains(widget.current)).firstOrNull?.name,
    MoodMethod.quick => null,
  };

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final words = switch (widget.method) {
      MoodMethod.quick => quickMoods,
      MoodMethod.meter when first is int => [
        for (final e in emotions)
          if (e.pleasant == corners[first! as int].pleasant &&
              e.energetic == corners[first! as int].energetic)
            e.word,
      ],
      MoodMethod.wheel when first is String => [
        for (final e in emotions)
          if (e.core == first) e.word,
      ],
      MoodMethod.plutchik when first is String => plutchik.firstWhere((p) => p.name == first).words,
      _ => const <String>[],
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How do you feel?', style: type.titleLarge),
            const SizedBox(height: 4),
            Text(moodMethodAsk(widget.method), style: type.bodySmall),
            const SizedBox(height: 16),
            if (widget.method == MoodMethod.quick)
              _Grid(words: words, current: widget.current)
            else ...[
              switch (widget.method) {
                MoodMethod.meter => _meter(),
                MoodMethod.plutchik => _plutchik(),
                _ => _wheel(),
              },
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                child: words.isEmpty
                    ? const SizedBox(width: double.infinity)
                    : widget.method == MoodMethod.plutchik
                    ? Padding(padding: const EdgeInsets.only(top: 16), child: _strengths())
                    : Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final w in words)
                              ChoiceChip(
                                label: Text(_title(w)),
                                selected: widget.current == w,
                                // full tint in both themes so the dark label stays readable
                                backgroundColor: moodTint(w),
                                selectedColor: moodTint(w),
                                labelStyle: const TextStyle(
                                  color: BeeTheme.ink,
                                ),
                                side: widget.current == w
                                    ? const BorderSide(
                                        color: BeeTheme.ink,
                                        width: 1.5,
                                      )
                                    : BorderSide.none,
                                showCheckmark: false,
                                onSelected: (_) => Navigator.pop(context, w),
                              ),
                          ],
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // high energy on top and pleasant on the right, as on the mood meter
  Widget _meter() {
    const order = [2, 0, 3, 1];
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 22),
            Expanded(
              child: Center(
                child: Text(
                  'Unpleasant',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  'Pleasant',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            RotatedBox(
              quarterTurns: 3,
              child: Text(
                'Energy',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.7,
                children: [
                  for (final i in order)
                    _Tile(
                      color: moodTint(
                        emotions
                            .firstWhere(
                              (e) =>
                                  e.pleasant == corners[i].pleasant &&
                                  e.energetic == corners[i].energetic,
                            )
                            .word,
                      ),
                      label: corners[i].energetic
                          ? 'High energy'
                          : 'Low energy',
                      selected: first == i,
                      onTap: () => setState(() => first = i),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // the chosen emotion mild, plain and intense, deepening in colour
  Widget _strengths() {
    final p = plutchik.firstWhere((p) => p.name == first);
    final base = Color(p.color);
    return Row(
      children: [
        for (final (i, w) in p.words.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Material(
              // blended over white so dark text reads in both themes
              color: Color.alphaBlend(base.withValues(alpha: const [.45, .75, 1.0][i]), Colors.white),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(BeeTheme.radius),
                side: widget.current == w ? const BorderSide(color: BeeTheme.ink, width: 1.5) : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(BeeTheme.radius),
                onTap: () => Navigator.pop(context, w),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                  child: Column(
                    children: [
                      Text(const ['Mild', 'Plain', 'Intense'][i],
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: BeeTheme.ink.withValues(alpha: .7))),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_title(w), style: Theme.of(context).textTheme.titleSmall?.copyWith(color: BeeTheme.ink)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _plutchik() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final p in plutchik)
        ChoiceChip(
          avatar: CircleAvatar(radius: 6, backgroundColor: Color(p.color)),
          label: Text(_title(p.name)),
          selected: first == p.name,
          showCheckmark: false,
          onSelected: (_) => setState(() => first = p.name),
        ),
    ],
  );

  Widget _wheel() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final c in cores)
        ChoiceChip(
          avatar: CircleAvatar(
            radius: 6,
            backgroundColor: moodTint(
              emotions.firstWhere((e) => e.core == c).word,
            ),
          ),
          label: Text(_title(c)),
          selected: first == c,
          showCheckmark: false,
          onSelected: (_) => setState(() => first = c),
        ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    decoration: BoxDecoration(
      color: color.withValues(alpha: selected ? 1 : .55),
      borderRadius: BorderRadius.circular(BeeTheme.radius),
      border: Border.all(
        color: selected ? BeeTheme.ink : Colors.transparent,
        width: 1.5,
      ),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(BeeTheme.radius),
        onTap: onTap,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected)
                const Icon(
                  CupertinoIcons.checkmark_alt,
                  size: 16,
                  color: BeeTheme.ink,
                ),
              Text(
                label,
                style: const TextStyle(
                  color: BeeTheme.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Grid extends StatelessWidget {
  const _Grid({required this.words, required this.current});
  final List<String> words;
  final String? current;
  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 3,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisSpacing: 10,
    crossAxisSpacing: 10,
    childAspectRatio: 1.6,
    children: [
      for (final m in words)
        _Tile(
          color: moodTint(m),
          label: _title(m),
          selected: current == m,
          onTap: () => Navigator.pop(context, m),
        ),
    ],
  );
}
