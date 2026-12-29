import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../design/motion.dart';
import '../../design/press.dart';
import '../../design/tokens.dart';

class DailyCard extends ConsumerStatefulWidget {
  const DailyCard({
    super.key,
    required this.id,
    required this.answered,
    required this.write,
  });
  final JournalId id;
  final Set<SetStep> answered;
  final void Function(BuildContext, DailyPrompt) write;
  @override
  ConsumerState<DailyCard> createState() => _DailyCardState();
}

class _DailyCardState extends ConsumerState<DailyCard> {
  final replacements = <PromptId, DailyPrompt>{};
  bool busy = false;
  Future<void> another(DailyPrompt original, DailyPrompt shown) async {
    setState(() => busy = true);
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
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return ref
        .watch(dailyProvider(widget.id))
        .when(
          loading: () => const LinearProgressIndicator(),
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
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('Today’s set is complete'),
                  subtitle: Text('You can keep writing freely.'),
                ),
              );
            }
            final original = set[pos];
            final prompt = replacements[original.id] ?? original;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Daily set  ·  ${pos + 1} of ${set.length}',
                      style: type.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: pos / set.length,
                      semanticsLabel: 'Daily set progress',
                    ),
                    const SizedBox(height: 16),
                    AnimatedSwitcher(
                      duration: Motion.fadeIn,
                      reverseDuration: Motion.fadeOut,
                      child: Column(
                        key: ValueKey(prompt.id),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            prompt.content,
                            style: type.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.32,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(prompt.reason, style: type.bodyMedium),
                          const SizedBox(height: 12),
                          Text(
                            '${prompt.exercise}  ·  ${prompt.source}',
                            style: type.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Press(
                      builder: (source) => FilledButton(
                        onPressed: busy
                            ? null
                            : () => widget.write(source, prompt),
                        child: const Text('Reflect'),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => another(original, prompt),
                      icon: const Icon(Icons.shuffle_rounded),
                      label: const Text('Another prompt'),
                    ),
                    if (busy)
                      const LinearProgressIndicator(color: BeeTheme.honey),
                  ],
                ),
              ),
            );
          },
        );
  }
}
