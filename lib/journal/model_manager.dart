import 'package:flutter/material.dart';

const downloadNotice =
    'Downloads fetch transcription model files only. '
    'Nothing from your journal is sent. Your recordings, transcripts, entries and moods stay on this device.';

/// Presentation data supplied locally. Opening this screen never checks a server.
class TranscriptionOption {
  final String name;
  final String size;
  final bool installed;
  final Future<void> Function() download;

  const TranscriptionOption({
    required this.name,
    required this.size,
    required this.installed,
    required this.download,
  });
}

class ModelManager extends StatefulWidget {
  final List<TranscriptionOption> options;
  const ModelManager({super.key, this.options = const []});

  @override
  State<ModelManager> createState() => _ModelManagerState();
}

class _ModelManagerState extends State<ModelManager> {
  TranscriptionOption? active;
  final completed = <TranscriptionOption>{};
  TranscriptionOption? failed;

  Future<void> confirm(TranscriptionOption model) async {
    if (active != null || completed.contains(model) || model.installed) return;
    final agreed = await showAdaptiveDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog.adaptive(
        title: Text('Download ${model.name} (${model.size})?'),
        content: const Text(downloadNotice),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Download'),
          ),
        ],
      ),
    );
    if (!mounted || agreed != true || active != null) return;
    setState(() {
      active = model;
      failed = null;
    });
    try {
      await model.download();
      completed.add(model);
    } catch (_) {
      failed = model;
    } finally {
      if (mounted) setState(() => active = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Transcription models')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Card.filled(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.lock_outline),
                        const SizedBox(height: 12),
                        Text(
                          'Transcription runs on your device',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(downloadNotice),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'BEEbetter only connects when you confirm a download. You can write and record offline without a model.',
                ),
                const SizedBox(height: 20),
                if (widget.options.isEmpty)
                  const Text(
                    'No transcription models are available in this build.',
                  ),
                for (final model in widget.options)
                  Card.outlined(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(model.name, style: theme.textTheme.titleMedium),
                          Text(model.size),
                          const SizedBox(height: 12),
                          if (model.installed || completed.contains(model))
                            const Text('Installed')
                          else if (active == model) ...[
                            const Text('Downloading model…'),
                            const LinearProgressIndicator(),
                          ] else ...[
                            if (failed == model)
                              const Text(
                                'Download failed. Check your connection and try again.',
                              ),
                            FilledButton.tonalIcon(
                              onPressed: active == null
                                  ? () => confirm(model)
                                  : null,
                              icon: const Icon(Icons.download_outlined),
                              label: const Text('Download model'),
                            ),
                          ],
                        ],
                      ),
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
