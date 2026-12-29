import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../design/entry_route.dart';

class Writing extends StatefulWidget {
  const Writing({
    super.key,
    required this.store,
    this.entry,
    this.prompt,
    this.step,
  });
  final JournalStore store;
  final EntrySummary? entry;
  final String? prompt;
  final SetStep? step;
  @override
  State<Writing> createState() => _WritingState();
}

class _WritingState extends State<Writing> with WidgetsBindingObserver {
  late final title = TextEditingController(text: widget.entry?.title);
  late final body = TextEditingController(text: widget.entry?.body);
  late String? id = widget.entry?.id;
  Timer? timer;
  int revision = 0, stored = 0;
  bool failed = false, closing = false;
  Future<void>? pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void changed(String _) {
    revision++;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 450), flush);
    if (failed) setState(() => failed = false);
  }

  // Serialize changes to avoid creating duplicate files on a slow first save.
  Future<void> flush() =>
      pending ??= persist().whenComplete(() => pending = null);
  Future<void> persist() async {
    try {
      while (mounted && revision > stored) {
        final version = revision;
        if (id == null &&
            title.text.trim().isEmpty &&
            body.text.trim().isEmpty) {
          return;
        }
        id = await widget.store.save((
          id: id,
          title: title.text,
          body: body.text,
          prompt: widget.prompt,
          step: widget.step,
        ));
        stored = version;
      }
      if (mounted && failed) setState(() => failed = false);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) flush();
  }

  Future<void> close() async {
    if (closing) return;
    closing = true;
    timer?.cancel();
    await flush();
    if (mounted && !failed) Navigator.pop(context, stored > 0);
    closing = false;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (done, _) {
        if (!done) close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: close),
          title: const EntryHandle(child: Text('Reflection')),
          actions: [TextButton(onPressed: close, child: const Text('Done'))],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (failed)
                    OutlinedButton(
                      onPressed: flush,
                      child: const Text('Couldn’t save. Retry'),
                    ),
                  if (widget.prompt != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Text(widget.prompt!, style: text.titleLarge),
                    ),
                  TextField(
                    controller: title,
                    onChanged: changed,
                    textCapitalization: TextCapitalization.sentences,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration.collapsed(
                      hintText: 'Title (optional)',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: body,
                    onChanged: changed,
                    minLines: 12,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: text.bodyLarge?.copyWith(height: 1.6),
                    decoration: const InputDecoration.collapsed(
                      hintText: 'What’s on your mind?',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
