import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../design/bee.dart';
import '../../design/motion.dart';
import '../../design/press.dart';
import '../../design/tokens.dart';

class DailyCard extends ConsumerStatefulWidget {
  const DailyCard({
    super.key,
    required this.id,
    required this.answered,
    required this.write,
    required this.speak,
  });
  final JournalId id;
  final Set<SetStep> answered;
  final void Function(BuildContext, DailyPrompt) write, speak;
  @override
  ConsumerState<DailyCard> createState() => _DailyCardState();
}

class _DailyCardState extends ConsumerState<DailyCard> {
  final replacements = <PromptId, DailyPrompt>{};
  bool busy = false;
  Future<void> another(DailyPrompt original, DailyPrompt shown) async {
    // it takes a moment too short to show, so a second tap is simply ignored
    if (busy) return;
    busy = true;
    try {
      final next = await ref
          .read(portsProvider)
          .guide
          .another(widget.id, skipped: shown.id);
      if (mounted) setState(() => replacements[original.id] = next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t change the prompt. Try again.'),
          ),
        );
      }
    } finally {
      busy = false;
    }
  }

  void why(DailyPrompt prompt) {
    final type = Theme.of(context).textTheme;
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Why this prompt', style: type.titleLarge),
              const SizedBox(height: 12),
              Text(prompt.reason, style: type.bodyLarge),
              if (prompt.exercise.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(prompt.exercise, style: type.titleSmall),
                const SizedBox(height: 4),
                Text(prompt.source, style: type.bodySmall),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ref
        .watch(dailyProvider(widget.id))
        .when(
          // an empty card of the usual size, so nothing below it moves when the prompt lands
          loading: () => const Card(child: SizedBox(height: 218, width: double.infinity)),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(dailyProvider(widget.id)),
            child: const Text('Retry daily prompts'),
          ),
          data: (set) {
            if (set.isEmpty) return const SizedBox.shrink();
            final pos = set.indexWhere(
              (p) => !widget.answered.contains(p.step),
            );
            if (pos < 0) {
              return const Card(
                child: ListTile(
                  leading: Icon(CupertinoIcons.checkmark_seal_fill, color: BeeTheme.honey),
                  title: Text('Today’s set is complete'),
                  subtitle: Text('You can keep writing freely.'),
                  trailing: Bee('sleep', size: 60),
                ),
              );
            }
            final original = set[pos];
            final prompt = replacements[original.id] ?? original;
            return Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 8, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'PROMPT ${pos + 1} OF ${set.length}',
                          style: type.labelSmall?.copyWith(letterSpacing: 0.4, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 10),
                        for (var i = 0; i < set.length; i++)
                          AnimatedContainer(
                            duration: Motion.fadeIn,
                            margin: const EdgeInsets.only(right: 4),
                            width: i == pos ? 16 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i <= pos ? BeeTheme.honey : Theme.of(context).colorScheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Why this prompt',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(CupertinoIcons.info_circle, size: 20),
                          onPressed: () => why(prompt),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      // a longer prompt eases the card open instead of snapping it
                      child: AnimatedSize(
                        duration: Motion.settle,
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: AnimatedSwitcher(
                          duration: Motion.fadeIn,
                          reverseDuration: Motion.fadeOut,
                          layoutBuilder: (now, before) => Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final old in before) Positioned(top: 0, left: 0, right: 0, child: old),
                              ?now,
                            ],
                          ),
                          child: Column(
                            key: ValueKey(prompt.id),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(prompt.content, style: type.headlineSmall),
                              const SizedBox(height: 8),
                              Text(prompt.reason, style: type.bodySmall),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Row(
                        children: [
                          // a prompt can be answered either way, so neither one leads
                          for (final (label, icon, answer, voice) in [
                            ('Write', CupertinoIcons.pencil, widget.write, false),
                            ('Speak', CupertinoIcons.mic_fill, widget.speak, true),
                          ]) ...[
                            if (voice) const SizedBox(width: 10),
                            Expanded(
                              child: Press(
                                builder: (source) => FilledButton(
                                  onPressed: () => answer(source, prompt),
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 12),
                                    backgroundColor: voice ? BeeTheme.honey : null,
                                    foregroundColor: voice ? BeeTheme.ink : null,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(children: [Icon(icon, size: 18), const SizedBox(width: 8), Text(label)]),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 10),
                          IconButton.filledTonal(
                            tooltip: 'Another prompt',
                            style: IconButton.styleFrom(
                              minimumSize: const Size(50, 50),
                              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                              foregroundColor: Theme.of(context).colorScheme.onSurface,
                            ),
                            onPressed: () => another(original, prompt),
                            icon: const Icon(CupertinoIcons.shuffle, size: 20),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
  }
}
