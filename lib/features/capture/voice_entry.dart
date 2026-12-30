import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../honeycomb/comb_index.dart' show moodTint;
import 'mood_picker.dart';
import 'voice.dart';

final _link = RegExp(r'^!\[Voice note\]\([^)]*\)\s*$', multiLine: true);

/// The words of a voice-only entry, without its voice note lines.
String transcriptOf(String body) => body.replaceAll(_link, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

/// [body] with its words replaced by [words], keeping every voice note line.
// shortcut: words spoken across several notes are kept together under the last note, fine for voice-only entries
String withTranscript(String body, String words) {
  final links = _link.allMatches(body).map((m) => m.group(0)!.trim()).join('\n\n');
  return [links, words.trim()].where((s) => s.isNotEmpty).join('\n\n');
}

/// A voice-only entry: its recordings to play, the mood it carries and its words to correct.
class VoiceEntry extends StatefulWidget {
  const VoiceEntry({super.key, required this.store, required this.entry, required this.method, this.readVoiceMood});
  final JournalStore store;
  final EntrySummary entry;
  final MoodMethod method;
  final Future<String?> Function(File wav)? readVoiceMood;
  @override
  State<VoiceEntry> createState() => _VoiceEntryState();
}

class _VoiceEntryState extends State<VoiceEntry> {
  late EntrySummary entry = widget.entry;
  late final words = TextEditingController(text: transcriptOf(entry.body));
  late Future<List<File>> voices = widget.store.voicesOf(entry.id);
  StreamSubscription<Object?>? updates;
  Timer? saving;
  bool edited = false, changed = false;

  @override
  void initState() {
    super.initState();
    // the words and the mood arrive in the background after recording, so the page follows them until the writer types
    updates = widget.store.watch((text: '')).listen((all) {
      final now = all.where((e) => e.id == entry.id).firstOrNull;
      if (now == null || !mounted) return;
      setState(() => entry = now);
      if (!edited) words.text = transcriptOf(now.body);
    });
  }

  void typed(String _) {
    edited = changed = true;
    saving?.cancel();
    saving = Timer(const Duration(milliseconds: 500), save);
  }

  Future<void> save() => widget.store.save((
    id: entry.id,
    title: entry.title,
    body: withTranscript(entry.body, words.text),
    prompt: entry.prompt,
    step: entry.step,
  ));

  Future<void> chooseMood() async {
    final picked = await pickMood(context, widget.method, entry.chosenMood ?? entry.textMood ?? entry.voiceMood);
    if (picked == null) return;
    changed = true;
    await widget.store.setMood(entry.id, chosen: picked);
  }

  Future<void> addNote() async {
    final file = await recordVoice(context);
    if (file == null) return;
    changed = true;
    saving?.cancel();
    await save();
    final name = await widget.store.attachVoice(entry.id, file);
    final now = await widget.store.load(entry.id);
    await widget.store.save((
      id: entry.id,
      title: now.title,
      body: '${now.body.trimRight()}\n\n![Voice note]($name)'.trim(),
      prompt: now.prompt,
      step: now.step,
    ));
    if (!mounted) return;
    setState(() => voices = widget.store.voicesOf(entry.id));
    final saved = (await voices).where((f) => f.path.endsWith(name)).firstOrNull;
    // tone of voice is read only when there are no words to go by
    if (saved != null && entry.chosenMood == null && entry.textMood == null && words.text.trim().isEmpty) {
      final m = await widget.readVoiceMood?.call(saved).catchError((_) => null);
      if (m != null) await widget.store.setMood(entry.id, voice: m);
    }
  }

  @override
  void dispose() {
    updates?.cancel();
    if (saving?.isActive ?? false) {
      saving!.cancel();
      save();
    }
    words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final mood = entry.chosenMood ?? entry.textMood ?? entry.voiceMood;
    final guessed = entry.chosenMood == null && mood != null;
    final toneOnly = guessed && entry.textMood == null;
    final when = entry.createdAt.toLocal();
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) Navigator.pop(context, changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(DateFormat.MMMEd().add_jm().format(when))),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text('Voice note', style: type.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              FutureBuilder<List<File>>(
                future: voices,
                builder: (_, got) => Column(
                  children: [for (final f in got.data ?? const <File>[]) VoicePlayer(key: ValueKey(f.path), file: f)],
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: addNote,
                  icon: const Icon(CupertinoIcons.mic_fill, size: 18),
                  label: const Text('Add another recording'),
                ),
              ),
              const SizedBox(height: 20),
              Text('Mood', style: type.titleMedium),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: ActionChip(
                  avatar: mood == null
                      ? const Icon(CupertinoIcons.smiley, size: 18)
                      : CircleAvatar(radius: 9, backgroundColor: moodTint(mood)),
                  label: Text(switch (mood) {
                    null => 'How did you feel?',
                    final m when toneOnly => 'Perhaps $m?',
                    final m => m[0].toUpperCase() + m.substring(1),
                  }),
                  onPressed: chooseMood,
                ),
              ),
              if (guessed)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    toneOnly ? 'A rough guess from your tone of voice. Tap to set how you felt.' : 'Read from what you said. Tap to change it.',
                    style: type.bodySmall,
                  ),
                ),
              const SizedBox(height: 24),
              Text('What you said', style: type.titleMedium),
              const SizedBox(height: 8),
              TextField(
                controller: words,
                onChanged: typed,
                minLines: 4,
                maxLines: null,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'The words appear here once they are written out. You can correct them or add your own.',
                  hintMaxLines: 3,
                  filled: true,
                  fillColor: scheme.surfaceContainerLow,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
