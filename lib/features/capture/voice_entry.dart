import 'dart:async';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/speech.dart';
import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../../core/emotions.dart' show moodName;
import '../../design/motion.dart';
import '../settings/speech.dart';
import 'mood_dot.dart';
import 'mood_picker.dart';
import 'voice.dart';

final _link = RegExp(r'^!\[Voice note\]\(([^)]*)\)\s*$', multiLine: true);

/// The words of a voice-only entry, without its voice note lines.
String transcriptOf(String body) => body.replaceAll(_link, '').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();

/// [body] with its words replaced by [words], keeping every voice note line.
// shortcut: words spoken across several notes are kept together under the last note, fine for voice-only entries
String withTranscript(String body, String words) {
  final links = _link.allMatches(body).map((m) => m.group(0)!.trim()).join('\n\n');
  return [links, words.trim()].where((s) => s.isNotEmpty).join('\n\n');
}

/// [typed] with whatever [after] gained over [before], so words that arrive late never replace what was typed.
String mergeWords(String typed, String before, String after) {
  String join(String a, String b) => [a.trim(), b.trim()].where((s) => s.isNotEmpty).join('\n\n');
  if (after.endsWith(before)) return join(after.substring(0, after.length - before.length), typed);
  if (after.startsWith(before)) return join(typed, after.substring(before.length));
  return typed.trim() == before ? after : join(typed, after);
}

/// Asks before deleting an entry for good.
Future<bool> confirmDelete(BuildContext context) => _confirm(
  context,
  'Delete this entry?',
  'Its words, voice notes and pictures are removed from this phone. This can’t be undone.',
  keep: 'Keep',
  lose: 'Delete',
);

void sayNotDeleted(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
  const SnackBar(content: Text('Couldn’t delete the entry. Try again.')),
);

/// Asks before leaving when the last changes couldn't be saved, so a full phone never traps the writer.
Future<bool> confirmLeave(BuildContext context) => _confirm(
  context,
  'Couldn’t save your last changes',
  'This phone may be out of space. Stay and try again, or leave without them.',
  keep: 'Stay',
  lose: 'Leave',
);

Future<bool> _confirm(BuildContext context, String title, String text, {required String keep, required String lose}) async =>
    await showDialog<bool>(
      context: context,
      // stays behind the journal lock
      useRootNavigator: false,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(keep)),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xffff3b30)),
            child: Text(lose),
          ),
        ],
      ),
    ) ??
    false;

/// A voice-only entry: its recordings to play, the mood it carries and its words to correct.
class VoiceEntry extends StatefulWidget {
  const VoiceEntry({
    super.key,
    required this.store,
    required this.entry,
    required this.method,
    required this.writing,
    required this.writeOut,
    this.voices,
    this.speech,
    this.speechReady,
  });
  final JournalStore store;
  final EntrySummary entry;

  /// The entry's recordings when already read, so the page opens with its players in place.
  final List<File>? voices;
  final MoodMethod method;

  /// Entries whose words are being written out right now.
  final ValueListenable<List<EntryId>> writing;

  /// Writes out one voice note into the entry, under the line that places it.
  final Future<void> Function(File file, String link) writeOut;
  final Speech? speech;

  /// Whether [speech] can write words out, when already known.
  final bool? speechReady;
  @override
  State<VoiceEntry> createState() => _VoiceEntryState();
}

class _VoiceEntryState extends State<VoiceEntry> {
  late EntrySummary entry = widget.entry;
  late final words = TextEditingController(text: transcriptOf(entry.body));
  late Future<List<File>> voices = widget.store.voicesOf(entry.id);
  StreamSubscription<Object?>? updates;
  Timer? saving;
  bool changed = false, leaving = false, failed = false;
  // null until it is known, so the card below never changes its mind on screen
  late bool? ready = widget.speechReady;

  // the body as this page last read or wrote it, so its own saves are never taken for new words
  late String known = entry.body;

  @override
  void initState() {
    super.initState();
    checkSpeech();
    updates = widget.store.watch((text: '')).listen((all) {
      final now = all.where((e) => e.id == entry.id).firstOrNull;
      if (now == null || !mounted) return;
      final before = transcriptOf(known), after = transcriptOf(now.body);
      setState(() => entry = now);
      known = now.body;
      // anything this page didn't write itself is words written out in the background
      if (after == before || after == words.text.trim()) return;
      words.text = mergeWords(words.text, before, after);
    });
  }

  Future<void> checkSpeech() async {
    final r = await widget.speech?.ready() ?? false;
    if (mounted) setState(() => ready = r);
  }

  void typed(String _) {
    changed = true;
    saving?.cancel();
    saving = Timer(const Duration(milliseconds: 500), save);
  }

  Future<void> save() async {
    saving?.cancel();
    if (words.text.trim() == transcriptOf(entry.body)) {
      if (failed) setState(() => failed = false);
      return;
    }
    final body = withTranscript(entry.body, words.text);
    try {
      known = body;
      await widget.store.save((
        id: entry.id,
        title: entry.title,
        body: body,
        prompt: entry.prompt,
        step: entry.step,
      ));
      if (mounted && failed) setState(() => failed = false);
    } catch (_) {
      known = entry.body;
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> leave() async {
    if (leaving) return;
    leaving = true;
    await save();
    final go = mounted && (!failed || await confirmLeave(context));
    if (go && mounted) Navigator.pop(context, changed);
    leaving = false;
  }

  Future<void> delete() async {
    if (!await confirmDelete(context) || !mounted) return;
    leaving = true;
    saving?.cancel();
    await playAlone(null);
    try {
      await widget.store.remove(entry.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      leaving = false;
      if (mounted) sayNotDeleted(context);
    }
  }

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
    try {
      await save();
      final name = await widget.store.attachVoice(entry.id, file, alone: true);
      final link = '![Voice note]($name)';
      final now = await widget.store.load(entry.id);
      await widget.store.save((
        id: now.id,
        title: now.title,
        body: '${now.body.trimRight()}\n\n$link'.trim(),
        prompt: now.prompt,
        step: now.step,
      ));
      final all = widget.store.voicesOf(entry.id);
      if (mounted) setState(() => voices = all);
      final saved = (await all).where((f) => f.path.endsWith(name)).firstOrNull;
      if (saved != null) unawaited(widget.writeOut(saved, link));
    } catch (_) {
      if (mounted) sayNotSaved(context);
    }
  }

  // notes recorded before transcription was set up can still get their words
  Future<void> writeAll() async {
    await save();
    final links = [for (final m in _link.allMatches(entry.body)) (m.group(0)!.trim(), m.group(1)!)];
    for (final f in await voices) {
      final link = links.where((l) => f.path.endsWith(l.$2)).firstOrNull?.$1;
      await widget.writeOut(f, link ?? f.path);
    }
    if (mounted && words.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No words could be made out in this recording.')));
    }
  }

  Future<void> setUpSpeech() async {
    await Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SpeechPage(speech: widget.speech!)));
    await checkSpeech();
    if (ready == true && mounted) await writeAll();
  }

  @override
  void dispose() {
    updates?.cancel();
    saving?.cancel();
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
    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 28, 4, 8),
      child: Text(text, style: type.titleMedium),
    );
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(DateFormat.yMMMd().format(when)),
          actions: [
            IconButton(tooltip: 'Delete entry', onPressed: delete, icon: const Icon(CupertinoIcons.trash)),
            const SizedBox(width: 4),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(entry.prompt ?? 'Voice note', style: entry.prompt == null ? type.headlineMedium : type.titleLarge),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 2, 4, 16),
                    child: Text('${DateFormat.EEEE().format(when)} · ${DateFormat.jm().format(when)}', style: type.bodySmall),
                  ),
                  FutureBuilder<List<File>>(
                    future: voices,
                    initialData: widget.voices,
                    builder: (_, got) => Column(
                      children: [
                        for (final f in got.data ?? const <File>[])
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: VoicePlayer(key: ValueKey(f.path), file: f),
                          ),
                      ],
                    ),
                  ),
                  Card(
                    child: ListTile(
                      leading: Icon(CupertinoIcons.mic, color: scheme.onSurface),
                      title: const Text('Add another recording'),
                      onTap: addNote,
                    ),
                  ),
                  header('Mood'),
                  Card(
                    child: ListTile(
                      leading: mood == null
                          ? Icon(CupertinoIcons.smiley, color: scheme.onSurface)
                          : MoodDot(mood, radius: 11),
                      title: Text(switch (mood) {
                        null => 'How did you feel?',
                        final m when toneOnly => 'Perhaps $m?',
                        final m => m[0].toUpperCase() + moodName(m).substring(1),
                      }),
                      subtitle: guessed ? Text(toneOnly ? 'Only a guess from how it sounds.' : 'Read from what you said.') : null,
                      trailing: Text(mood == null ? 'Add' : 'Change', style: type.bodyMedium?.copyWith(color: scheme.secondary)),
                      onTap: chooseMood,
                    ),
                  ),
                  header('What you said'),
                  if (failed)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(onPressed: save, child: const Text('Couldn’t save. Try again')),
                    ),
                  TextField(
                    controller: words,
                    onChanged: typed,
                    minLines: 3,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: type.bodyLarge,
                    decoration: InputDecoration(
                      hintText: 'Add a few words of your own',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: widget.writing,
                    builder: (_, busy, _) => AnimatedSize(
                      duration: Motion.settle,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: busy.contains(entry.id)
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                              child: Row(
                                children: [
                                  const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                                  const SizedBox(width: 10),
                                  Text('Writing out your words on this phone…', style: type.bodySmall),
                                ],
                              ),
                            )
                          : words.text.trim().isNotEmpty || widget.speech == null || ready == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Card(
                                child: ListTile(
                                  leading: Icon(CupertinoIcons.text_quote, color: scheme.onSurface),
                                  title: Text(ready! ? 'Write out what I said' : 'Turn on transcription'),
                                  subtitle: ready! ? null : const Text('BEEbetter can write out your words here. It works offline.'),
                                  trailing: const Icon(CupertinoIcons.chevron_right, size: 18),
                                  onTap: ready! ? writeAll : setUpSpeech,
                                ),
                              ),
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
