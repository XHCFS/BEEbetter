import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import '../../app/ports.dart';
import '../../design/entry_route.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart';
import '../../guide/safety.dart';
import 'voice.dart';

const feelings = ['happy', 'calm', 'neutral', 'sad', 'anxious', 'angry'];

class Writing extends StatefulWidget {
  const Writing({
    super.key,
    required this.store,
    this.entry,
    this.prompt,
    this.step,
    this.readMood,
    this.readVoiceMood,
    this.transcribe,
    this.concern,
  });
  final JournalStore store;
  final Future<String?> Function(String text)? readMood;
  final Future<String?> Function(File wav)? readVoiceMood;
  final Future<String?> Function(File wav)? transcribe;

  /// Called after closing when the entry's words suggest the writer may be in crisis.
  final VoidCallback? concern;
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
  late String? mood = widget.entry?.chosenMood;
  File? voice;
  bool transcribing = false, untranscribed = false;
  Timer? timer;
  int revision = 0, stored = 0;
  bool failed = false, closing = false;
  Future<void>? pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (id case final id?) {
      widget.store.voiceOf(id).then((f) {
        if (mounted) setState(() => voice = f);
      }, onError: (_) {});
    }
  }

  // a recording needs an entry folder, so an untouched new entry is saved first
  Future<void> attach(File recording) async {
    await flush();
    final id = this.id ??= await widget.store.save((
      id: null,
      title: title.text,
      body: body.text,
      prompt: widget.prompt,
      step: widget.step,
    ));
    stored = revision;
    await widget.store.attachVoice(id, recording);
    final file = await widget.store.voiceOf(id);
    if (mounted) setState(() => voice = file);
    if (file != null && widget.transcribe != null) unawaited(words(id, file));
    if (file != null) {
      unawaited(
        widget.readVoiceMood
            ?.call(file)
            .then((m) {
              if (m != null) return widget.store.setMood(id, voice: m);
            })
            .catchError((_) {}),
      );
    }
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
    if (mounted && !failed) {
      final id = this.id;
      if (id != null) unawaited(moods(id));
      Navigator.pop(context, stored > 0 || mood != widget.entry?.chosenMood);
      if (soundsLikeCrisis('${title.text}\n${body.text}')) {
        widget.concern?.call();
      }
    }
    closing = false;
  }

  // the transcript joins whatever was already typed and is saved like typing
  // when the editor was closed meanwhile, the words go straight into the saved entry
  Future<void> words(EntryId id, File file) async {
    setState(() => transcribing = true);
    String? text;
    try {
      text = await widget.transcribe!(file);
      if (!mounted && text != null) {
        final e = await widget.store.load(id);
        final joined = e.body.trim().isEmpty
            ? text
            : '${e.body.trimRight()}\n\n$text';
        await widget.store.save((
          id: id,
          title: e.title,
          body: joined,
          prompt: e.prompt,
          step: e.step,
        ));
        if (e.chosenMood == null) {
          final read = await widget.readMood?.call('${e.title}\n$joined');
          if (read != null) await widget.store.setMood(id, text: read);
        }
      }
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    setState(() {
      transcribing = false;
      untranscribed = text == null;
    });
    if (text == null) return;
    body.text = body.text.trim().isEmpty
        ? text
        : '${body.text.trimRight()}\n\n$text';
    changed(body.text);
  }

  // the picked mood is saved as is; the words are read for a mood only when the writer picked none
  Future<void> moods(EntryId id) async {
    try {
      if (mood != widget.entry?.chosenMood) {
        await widget.store.setMood(id, chosen: mood);
      }
      if (mood == null && stored > 0) {
        final read = await widget.readMood?.call('${title.text}\n${body.text}');
        if (read != null) await widget.store.setMood(id, text: read);
      }
    } catch (_) {
      // the entry is already saved; a mood that fails to read or save is left out
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> pickMood() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How do you feel?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 1.6,
                children: [
                  for (final m in feelings)
                    Material(
                      color: moodTint(m)
                          .withValues(alpha: mood == m ? 1 : 0.45),
                      borderRadius: BorderRadius.circular(BeeTheme.radius),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(BeeTheme.radius),
                        onTap: () => Navigator.pop(context, m),
                        child: Center(
                          child: Text(
                            m[0].toUpperCase() + m.substring(1),
                            style: const TextStyle(
                              color: BeeTheme.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    HapticFeedback.selectionClick();
    if (id == null) changed('');
    setState(() => mood = picked);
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
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  close();
                },
                child: const Text('Done'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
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
                        if (voice case final voice?)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: VoicePlayer(
                              key: ValueKey(voice.path),
                              file: voice,
                            ),
                          ),
                        if (transcribing)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              'Turning your voice into text on this device…',
                              style: text.bodySmall,
                            ),
                          )
                        else if (untranscribed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              'No words found. To get text from voice notes, download a model in Settings, Transcription.',
                              style: text.bodySmall,
                            ),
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
                          autofocus: widget.entry == null,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: RecordBar(
                  done: attach,
                  idle: Align(
                    alignment: Alignment.centerLeft,
                    heightFactor: 1,
                    child: ActionChip(
                      avatar: mood == null
                          ? const Icon(CupertinoIcons.smiley, size: 18)
                          : CircleAvatar(
                              backgroundColor: moodTint(mood!),
                              radius: 7,
                            ),
                      label: Text(
                        mood == null
                            ? 'How do you feel?'
                            : mood![0].toUpperCase() + mood!.substring(1),
                      ),
                      onPressed: pickMood,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
