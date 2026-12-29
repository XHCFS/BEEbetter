import '../design/entry_route.dart';
import '../widgets/emotion_wheel.dart';
import '../widgets/markdown_toolbar.dart';

import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../data/database/app_database.dart' show Prompt;
import '../data/database/tables.dart';
import 'journal.dart';
import 'suggestion.dart';

class Editor extends StatefulWidget {
  final Journal journal;
  final Entry? entry;
  final Prompt? prompt;
  const Editor({super.key, required this.journal, this.entry, this.prompt});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> with WidgetsBindingObserver {
  late final title = TextEditingController(text: widget.entry?.record.title);
  late final body = TextEditingController(text: widget.entry?.record.content);
  late Mood? mood = widget.entry?.mood;
  late bool suggested = widget.entry?.suggested ?? false;
  late bool loading = widget.entry?.voice ?? false;
  bool dirty = false,
      busy = false,
      preview = false,
      recording = false,
      playing = false;
  bool audioFailed = false;
  Uint8List? wav;
  AudioRecorder? recorder;
  AudioPlayer? player;
  File? temporary;
  Timer? timer;
  int seconds = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    var previous = body.text;
    body.addListener(() {
      if (previous == body.text) return;
      previous = body.text;
      setState(() => dirty = true);
    });
    if (loading) loadAudio();
  }

  Future<void> loadAudio() async {
    setState(() {
      loading = true;
      audioFailed = false;
    });
    try {
      wav = await widget.journal.audio(widget.entry!.record.id);
      audioFailed = wav == null;
    } catch (_) {
      audioFailed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && recording && !busy) toggleRecord();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    player?.dispose();
    releaseRecorder();
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> releaseRecorder() async {
    try {
      await recorder?.dispose();
    } finally {
      await clearTemp();
    }
  }

  Future<void> clearTemp() async {
    final path = temporary;
    temporary = null;
    try {
      if (path != null && await path.exists()) await path.delete();
    } on FileSystemException {
      // The OS may already have reclaimed this cache file.
    }
  }

  void notify(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<bool> confirm(String action, String detail) async =>
      await showAdaptiveDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog.adaptive(
          title: Text('$action?'),
          content: Text(detail),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                action,
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> close() async {
    if (busy) return;
    if ((dirty || recording) &&
        !await confirm(
          'Discard changes',
          'Your unsaved changes will be lost.',
        )) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> save({bool delete = false}) async {
    if (busy || recording) return;
    if (delete &&
        !await confirm(
          'Delete entry',
          'This removes the entry, mood and any recording.',
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      if (delete) {
        await widget.journal.remove(widget.entry!.record.id);
      } else {
        await widget.journal.save(
          id: widget.entry?.record.id,
          prompt: widget.prompt?.id,
          title: title.text,
          body: body.text,
          wav: wav,
          mood: mood,
          suggested: suggested,
        );
      }
      if (mounted) {
        Navigator.pop(context, delete ? 'Entry deleted' : 'Entry saved');
      }
    } catch (_) {
      notify('Couldn’t update your journal. Your changes are still here.');
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggleRecord() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final mic = recorder ??= AudioRecorder();
      if (recording) {
        timer?.cancel();
        final path = await mic.stop();
        HapticFeedback.mediumImpact();
        recording = false;
        if (path == null) throw StateError('Missing recording');
        final data = await File(path).readAsBytes();
        if (data.length <= 44) throw StateError('Empty recording');
        wav = data;
        dirty = true;
        await clearTemp();
      } else {
        if (!await mic.hasPermission()) {
          notify('Allow microphone access in Settings to record a note.');
          return;
        }
        final directory = await getTemporaryDirectory();
        if (!mounted) return;
        temporary = File(
          '${directory.path}/bee-${DateTime.now().microsecondsSinceEpoch}.wav',
        );
        await mic.start(
          const RecordConfig(
            encoder: AudioEncoder.wav,
            sampleRate: 16000,
            numChannels: 1,
          ),
          path: temporary!.path,
        );
        if (!mounted) return;
        seconds = 0;
        HapticFeedback.mediumImpact();
        recording = true;
        timer = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => seconds++);
          if (seconds >= 300) toggleRecord();
        });
      }
    } catch (_) {
      recording = false;
      timer?.cancel();
      await recorder?.dispose();
      recorder = null;
      await clearTemp();
      notify('Recording failed. Check microphone access and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> play() async {
    try {
      if (player == null) {
        player = AudioPlayer();
        player!.onPlayerComplete.listen((_) {
          if (mounted) setState(() => playing = false);
        });
      }
      if (playing) {
        await player!.stop();
      } else {
        await player!.play(BytesSource(wav!, mimeType: 'audio/wav'));
      }
      if (mounted) setState(() => playing = !playing);
    } catch (_) {
      notify('Couldn’t play the recording.');
    }
  }

  Future<void> infer() async {
    setState(() => busy = true);
    try {
      final value = await suggestMood(body.text, wav);
      if (!mounted) return;
      if (value == null) {
        notify('No clear match. Choose a feeling if you like.');
        return;
      }
      final accept = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Feeling ${value.name}?'),
          content: const Text('This is a guess. Only you know how you feel.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Dismiss'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Use mood'),
            ),
          ],
        ),
      );
      if (accept == true && mounted) {
        HapticFeedback.selectionClick();
        setState(() {
          mood = value;
          suggested = true;
          dirty = true;
        });
      }
    } catch (_) {
      notify('Suggestions unavailable. You can still choose a mood or save.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> choose() async {
    final choice = await showModalBottomSheet<Mood>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => EmotionWheel(selected: mood),
    );
    if (mounted && choice != null) {
      HapticFeedback.selectionClick();
      setState(() {
        mood = choice;
        suggested = false;
        dirty = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final ready = body.text.trim().isNotEmpty || wav != null;
    final locked = busy || recording || loading || audioFailed;
    return PopScope<String>(
      canPop: !dirty && !recording && !busy,
      onPopInvokedWithResult: (done, _) {
        if (!done) close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close',
            onPressed: close,
            icon: const Icon(Icons.close),
          ),
          title: EntryHandle(
            child: Text(widget.entry == null ? 'New entry' : 'Reflection'),
          ),
          actions: [
            if (widget.entry != null)
              IconButton(
                tooltip: 'Delete entry',
                onPressed: busy || recording ? null : () => save(delete: true),
                icon: const Icon(Icons.delete_outline),
              ),
            TextButton(
              onPressed: locked || !ready || !dirty ? null : () => save(),
              child: const Text('Save'),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 48),
                children: [
                  if (busy || loading) const LinearProgressIndicator(),
                  if (widget.prompt != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: Text(
                        widget.prompt!.content,
                        style: type.headlineSmall?.copyWith(
                          fontFamily: 'serif',
                          height: 1.35,
                        ),
                      ),
                    ),
                  TextField(
                    controller: title,
                    onChanged: (_) => setState(() => dirty = true),
                    enabled: !busy,
                    style: type.titleLarge,
                    decoration: const InputDecoration(
                      hintText: 'Title (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (preview)
                    MarkdownBody(
                      data: body.text,
                      selectable: true,
                      sizedImageBuilder: (config) =>
                          Text(config.alt ?? 'Image'),
                    )
                  else
                    TextField(
                      controller: body,
                      enabled: !busy,
                      minLines: 7,
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      style: type.bodyLarge?.copyWith(height: 1.55),
                      decoration: const InputDecoration(
                        hintText: 'What’s on your mind?',
                      ),
                    ),
                  if (!preview && !busy) MarkdownToolbar(controller: body),
                  if (body.text.isNotEmpty)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () => setState(() => preview = !preview),
                        child: Text(preview ? 'Edit text' : 'Preview Markdown'),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (audioFailed)
                    OutlinedButton(
                      onPressed: loadAudio,
                      child: const Text('Couldn’t load voice note. Retry'),
                    )
                  else if (wav == null)
                    OutlinedButton.icon(
                      onPressed: busy || loading ? null : toggleRecord,
                      icon: Icon(recording ? Icons.stop : Icons.mic_none),
                      label: Text(
                        recording
                            ? 'Stop  •  ${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'
                            : 'Record a voice note · up to 5 min',
                      ),
                    )
                  else
                    Wrap(
                      children: [
                        OutlinedButton.icon(
                          onPressed: busy ? null : play,
                          icon: Icon(playing ? Icons.stop : Icons.play_arrow),
                          label: Text(playing ? 'Stop' : 'Play voice note'),
                        ),
                        TextButton(
                          onPressed: busy || playing
                              ? null
                              : () async {
                                  if (await confirm(
                                        'Remove recording',
                                        'Save the entry to apply this change.',
                                      ) &&
                                      mounted) {
                                    setState(() {
                                      wav = null;
                                      dirty = true;
                                    });
                                  }
                                },
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  const Divider(height: 40),
                  Text('How did you feel?', style: type.titleLarge),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (mood != null)
                        InputChip(
                          label: Text(mood!.name),
                          onDeleted: busy
                              ? null
                              : () => setState(() {
                                  mood = null;
                                  dirty = true;
                                  suggested = false;
                                }),
                        ),
                      ActionChip(
                        label: Text(
                          mood == null ? 'Choose mood' : 'Change mood',
                        ),
                        onPressed: busy ? null : choose,
                      ),
                    ],
                  ),
                  if (ready)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: locked ? null : infer,
                        icon: const Icon(Icons.auto_awesome_outlined),
                        label: Text(
                          'Suggest from ${body.text.trim().isEmpty ? 'voice (first 30 s)' : 'text'} on device',
                        ),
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
