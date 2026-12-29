import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show HapticFeedback;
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
    builder: (_) => _MoodSheet(method: method, current: current),
  );
  if (picked != null) HapticFeedback.selectionClick();
  return picked;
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
            Text(switch (widget.method) {
              MoodMethod.quick => 'Pick the closest one.',
              MoodMethod.meter =>
                'How pleasant, and how much energy? Then find the word.',
              MoodMethod.wheel =>
                'Start broad, then find the word that fits best.',
            }, style: type.bodySmall),
            const SizedBox(height: 16),
            if (widget.method == MoodMethod.quick)
              _Grid(words: words, current: widget.current)
            else ...[
              if (widget.method == MoodMethod.meter) _meter() else _wheel(),
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                child: words.isEmpty
                    ? const SizedBox(width: double.infinity)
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
