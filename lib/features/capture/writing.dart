import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../../core/emotions.dart' show corners, emotions, moodName;
import '../../core/markdown.dart';
import '../../design/entry_route.dart';
import '../../design/motion.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart';
import '../../guide/safety.dart';
import 'markdown_view.dart';
import 'mood_dot.dart';
import 'mood_picker.dart';
import 'voice.dart';
import 'voice_entry.dart' show confirmDelete, confirmLeave, sayNotDeleted;


/// Puts a voice note's words on the line after its link, or at the end when the link is gone.
String afterLink(String text, String link, String words) {
  final i = text.indexOf(link);
  if (i < 0) return text.trim().isEmpty ? words : '${text.trimRight()}\n\n$words';
  final end = i + link.length;
  return '${text.substring(0, end)}\n\n$words${text.substring(end)}';
}

class Writing extends StatefulWidget {
  const Writing({
    super.key,
    required this.store,
    this.entry,
    this.voices = const [],
    this.folder,
    this.prompt,
    this.speak,
    this.step,
    this.readMood,
    this.readVoiceMood,
    this.transcribe,
    this.concern,
    this.openLinked,
    this.moodMethod = MoodMethod.quick,
  });
  final JournalStore store;
  final Future<String?> Function(String text)? readMood;
  final Future<String?> Function(File wav)? readVoiceMood;
  final Future<String?> Function(File wav)? transcribe;

  /// Called after closing when the entry's words suggest the writer may be in crisis.
  final VoidCallback? concern;

  /// Opens the entry a `[[title]]` link points to.
  final void Function(String title)? openLinked;
  final MoodMethod moodMethod;
  final EntrySummary? entry;

  /// The entry's recordings and folder when already read, so the page opens complete.
  final List<File> voices;
  final Directory? folder;
  final String? prompt;

  /// Keeps a recording and the picked mood as the whole answer, for a prompt nothing was typed under.
  final Future<void> Function(File recording, String? mood)? speak;
  final SetStep? step;
  @override
  State<Writing> createState() => _WritingState();
}

class _WritingState extends State<Writing> with WidgetsBindingObserver {
  late final title = TextEditingController(text: widget.entry?.title);
  late final body = TextEditingController(text: widget.entry?.body);
  late String? id = widget.entry?.id;
  late String? mood = widget.entry?.chosenMood;
  // the mood read from the words or the voice, shown until the writer picks one
  late String? guess = widget.entry?.textMood ?? widget.entry?.voiceMood;
  // a guess from tone of voice alone, shown more tentatively than one from words
  late bool toneOnly = widget.entry?.textMood == null && widget.entry?.voiceMood != null;
  Timer? guessing;
  late bool reading = widget.entry?.body.trim().isNotEmpty ?? false;
  late Directory? folder = widget.folder;
  late List<File> voices = widget.voices;
  bool transcribing = false, untranscribed = false;
  Timer? timer;
  int revision = 0, stored = 0;
  bool failed = false, closing = false;
  final typing = FocusNode();
  Future<void>? pending;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.entry == null) WidgetsBinding.instance.addPostFrameCallback((_) => begin());
    if (id case final id? when folder == null) {
      widget.store.voicesOf(id).then((f) {
        if (mounted) setState(() => voices = f);
      }, onError: (_) {});
      widget.store.folderOf(id).then((d) {
        if (mounted) setState(() => folder = d);
      }, onError: (_) {});
    }
  }

  // the keyboard comes once the page is open, because its arrival would freeze the opening halfway
  void begin() {
    if (!mounted) return;
    final opening = ModalRoute.of(context)?.animation;
    void ready(AnimationStatus status) {
      if (!status.isCompleted) return;
      opening?.removeStatusListener(ready);
      WidgetsBinding.instance.endOfFrame.then((_) {
        if (mounted && FocusScope.of(context).focusedChild == null) typing.requestFocus();
      });
    }

    opening?.addStatusListener(ready);
    ready(opening?.status ?? AnimationStatus.completed);
  }

  // recordings and pictures need an entry folder, so an untouched new entry is saved first
  Future<EntryId> saved() async {
    await flush();
    final id = this.id ??= await widget.store.save((
      id: null,
      title: title.text,
      body: body.text,
      prompt: widget.prompt,
      step: widget.step,
    ));
    stored = revision;
    return id;
  }

  // each recording lands at the cursor as its own note, and its words follow it
  Future<void> attach(File recording) async {
    if (widget.speak case final speak? when this.id == null && title.text.trim().isEmpty && body.text.trim().isEmpty) {
      await speak(recording, mood);
      if (mounted) Navigator.pop(context, true);
      return;
    }
    final id = await saved();
    final name = await widget.store.attachVoice(id, recording);
    final link = '![Voice note]($name)';
    final home = folder ?? await widget.store.folderOf(id);
    if (mounted) {
      folder = home;
      insertBlock('$link\n');
      changed(body.text);
    }
    final all = await widget.store.voicesOf(id);
    if (mounted) setState(() => voices = all);
    final file = all.where((f) => f.path.endsWith(name)).firstOrNull;
    if (file == null) return;
    // the words tell the mood best, so tone of voice is read only when there are none
    if (widget.transcribe != null) {
      unawaited(words(id, file, link));
    } else {
      unawaited(tone(id, file));
    }
  }

  Future<void> tone(EntryId id, File file) async {
    try {
      final m = await widget.readVoiceMood?.call(file);
      if (m == null) return;
      await widget.store.setMood(id, voice: m);
      if (mounted && guess == null) {
        setState(() {
          guess = m;
          toneOnly = true;
        });
      }
    } catch (_) {
      // a mood that fails to read is left out
    }
  }

  void changed(String _) {
    revision++;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 450), flush);
    guessing?.cancel();
    guessing = Timer(const Duration(seconds: 2), guessMood);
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
            plainText(body.text).isEmpty) {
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

  // reads the words once typing pauses, so the mood is there to see and change before leaving
  Future<void> guessMood() async {
    if (mood != null) return;
    final text = plainText('${title.text}\n${body.text}');
    if (text.trim().length < 12) return;
    final read = strongestFeeling(body.text) ?? await widget.readMood?.call(text).catchError((_) => null);
    if (read != null && mounted && mood == null) {
      setState(() {
        guess = read;
        toneOnly = false;
      });
    }
  }

  Future<void> close() async {
    if (closing) return;
    closing = true;
    timer?.cancel();
    guessing?.cancel();
    await flush();
    final go = mounted && (!failed || await confirmLeave(context));
    if (go && mounted) {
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
  Future<void> words(EntryId id, File file, String link) async {
    setState(() => transcribing = true);
    String? text;
    try {
      text = await widget.transcribe!(file);
      if (!mounted && text != null) {
        final e = await widget.store.load(id);
        final joined = afterLink(e.body, link, text);
        await widget.store.save((
          id: id,
          title: e.title,
          body: joined,
          prompt: e.prompt,
          step: e.step,
        ));
        if (e.chosenMood == null) {
          final read = await widget.readMood?.call(plainText('${e.title}\n$joined'));
          if (read != null) await widget.store.setMood(id, text: read);
        }
      }
      // a word or two says too little to read a mood from
      if (text != null && await widget.readMood?.call(text) == null) unawaited(tone(id, file));
    } catch (_) {
      text = null;
    }
    if (text == null) unawaited(tone(id, file));
    if (!mounted) return;
    setState(() {
      transcribing = false;
      untranscribed = text == null;
    });
    if (text == null) return;
    body.text = afterLink(body.text, link, text);
    changed(body.text);
  }

  // the picked mood is saved as is; the words are read for a mood only when the writer picked none
  Future<void> moods(EntryId id) async {
    try {
      if (mood != widget.entry?.chosenMood) {
        await widget.store.setMood(id, chosen: mood);
      }
      if (mood == null && stored > 0) {
        // a feeling the writer tagged is surer than any guess from the words
        final read =
            strongestFeeling(body.text) ??
            await widget.readMood?.call(
              plainText('${title.text}\n${body.text}'),
            );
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
    guessing?.cancel();
    title.dispose();
    body.dispose();
    typing.dispose();
    super.dispose();
  }

  void replaceSelection(String Function(String selected) make, {int? caret}) {
    final v = body.value;
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final made = make(sel.textInside(v.text));
    body.value = TextEditingValue(
      text: sel.textBefore(v.text) + made + sel.textAfter(v.text),
      selection: TextSelection.collapsed(
        offset: sel.start + (caret ?? made.length),
      ),
    );
    changed('');
  }

  void wrap(String mark) => replaceSelection(
    (t) => '$mark${t.isEmpty ? '' : t}$mark',
    caret: body.selection.isValid && !body.selection.isCollapsed
        ? null
        : mark.length,
  );

  // adds the prefix to every line the selection touches, or removes it when all of them have it
  void prefixLines(String prefix) {
    final v = body.value;
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final start = sel.start == 0 ? 0 : v.text.lastIndexOf('\n', sel.start - 1) + 1;
    var end = v.text.indexOf('\n', sel.end);
    if (end < 0) end = v.text.length;
    final lines = v.text.substring(start, end).split('\n');
    final all = lines.every((l) => l.startsWith(prefix));
    final block = lines
        .map((l) => all ? l.substring(prefix.length) : '$prefix$l')
        .join('\n');
    body.value = TextEditingValue(
      text: v.text.replaceRange(start, end, block),
      selection: TextSelection.collapsed(offset: start + block.length),
    );
    changed('');
  }

  void insertBlock(String block) {
    // a block goes after selected words, never over them
    if (body.selection.isValid) body.selection = TextSelection.collapsed(offset: body.selection.end);
    replaceSelection((_) {
    final before = body.selection.isValid
        ? body.selection.textBefore(body.text)
        : body.text;
    return '${before.isEmpty || before.endsWith('\n\n')
        ? ''
        : before.endsWith('\n')
        ? '\n'
        : '\n\n'}$block';
    });
  }

  Future<void> addPicture() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      final path = picked.firstOrNull?.path;
      if (path == null) return;
      final id = await saved();
      final name = await widget.store.attachImage(id, File(path));
      folder ??= await widget.store.folderOf(id);
      insertBlock('![](${Uri.encodeFull(name)})\n');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t add the picture. Try another one.'),
          ),
        );
      }
    }
  }

  Future<void> linkEntry() async {
    final all = (await widget.store.watch((
      text: '',
    )).first).where((e) => e.id != id && e.title.trim().isNotEmpty).toList();
    if (!mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) =>
          _LinkSheet(titles: [for (final e in all) e.title.trim()]),
    );
    if (picked != null) replaceSelection((_) => '[[$picked]]');
  }

  Future<void> addFeeling() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _FeelingSheet(),
    );
    if (picked != null) replaceSelection((_) => '$picked ');
  }

  Future<void> addCard() async {
    final kind = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Add a card',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final k in callouts.keys)
              ListTile(
                leading: Icon(calloutIcons[k], color: calloutTints[k]),
                title: Text(callouts[k]!),
                subtitle: Text(calloutHints[k]!),
                onTap: () => Navigator.pop(context, k),
              ),
          ],
        ),
      ),
    );
    if (kind != null) insertBlock('> [!$kind]\n> ');
  }

  Widget toolbar() {
    Widget tool(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      icon: Icon(icon, size: 20),
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          tool(CupertinoIcons.smiley, 'Tag a feeling', addFeeling),
          tool(CupertinoIcons.rectangle_stack, 'Add a card', addCard),
          tool(CupertinoIcons.link, 'Link an entry', linkEntry),
          tool(CupertinoIcons.photo, 'Add a picture', addPicture),
          tool(CupertinoIcons.bold, 'Bold', () => wrap('**')),
          tool(CupertinoIcons.italic, 'Italic', () => wrap('_')),
          tool(
            CupertinoIcons.textformat_size,
            'Heading',
            () => prefixLines('## '),
          ),
          tool(CupertinoIcons.list_bullet, 'List', () => prefixLines('- ')),
          tool(
            CupertinoIcons.checkmark_square,
            'Checklist',
            () => prefixLines('- [ ] '),
          ),
          tool(CupertinoIcons.text_quote, 'Quote', () => prefixLines('> ')),
          tool(
            CupertinoIcons.table,
            'Table',
            () => insertBlock('| | |\n|---|---|\n| | |\n'),
          ),
        ],
      ),
    );
  }

  Future<void> delete() async {
    if (!await confirmDelete(context) || !mounted) return;
    // nothing may save the entry back while it is being removed
    closing = true;
    timer?.cancel();
    guessing?.cancel();
    stored = revision;
    await pending;
    await playAlone(null);
    try {
      await widget.store.remove(id!);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      closing = false;
      if (mounted) sayNotDeleted(context);
    }
  }

  Future<void> chooseMood() async {
    final picked = await pickMood(context, widget.moodMethod, mood ?? guess);
    if (picked == null || !mounted) return;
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
          title: EntryHandle(
            child: Text(
              widget.prompt != null
                  ? 'Reflection'
                  : DateFormat.MMMEd().format(
                      widget.entry?.createdAt.toLocal() ?? DateTime.now(),
                    ),
            ),
          ),
          actions: [
            if (widget.entry != null)
              IconButton(tooltip: 'Delete entry', onPressed: delete, icon: const Icon(CupertinoIcons.trash)),
            IconButton(
              tooltip: reading ? 'Edit' : 'Read',
              icon: Icon(reading ? CupertinoIcons.pencil : CupertinoIcons.book),
              onPressed: () {
                FocusScope.of(context).unfocus();
                setState(() => reading = !reading);
              },
            ),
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
                        // while editing every note plays from here, while reading only notes the text doesn't place
                        // it all eases open and shut, so the words being typed never jump
                        AnimatedSize(
                          duration: Motion.settle,
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final voice in voices)
                                if (!reading || !body.text.contains(voice.path.split('/').last))
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: reading
                                        ? VoicePlayer(key: ValueKey(voice.path), file: voice)
                                        : Card(
                                            key: ValueKey(voice.path),
                                            child: VoicePlayer(file: voice, compact: true),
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
                            ],
                          ),
                        ),
                        if (reading) ...[
                          if (title.text.trim().isNotEmpty) ...[
                            Text(
                              title.text,
                              style: text.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          EntryMarkdown(
                            // the Markdown redraws only on new text, so a folder that loads later needs a fresh widget
                            key: ValueKey(folder?.path),
                            text: body.text,
                            folder: folder,
                            openEntry: widget.openLinked,
                          ),
                        ] else ...[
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
                            focusNode: typing,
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
                      ],
                    ),
                  ),
                ),
              ),
              if (!reading) toolbar(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: RecordBar(
                  done: attach,
                  prompt: widget.prompt,
                  idle: Align(
                    alignment: Alignment.centerLeft,
                    heightFactor: 1,
                    child: ActionChip(
                      tooltip: mood == null && guess != null
                          ? (toneOnly ? 'A rough guess from your tone of voice. Tap to set it.' : 'Read from your words. Tap to change.')
                          : null,
                      avatar: switch (mood ?? guess) {
                        null => const Icon(CupertinoIcons.smiley, size: 18),
                        final m => MoodDot(
                          m,
                          radius: 9,
                          // a sparkle marks a guess, so it never passes for the writer's own pick
                          child: mood == null ? const Icon(CupertinoIcons.sparkles, size: 11, color: BeeTheme.ink) : null,
                        ),
                      },
                      label: Text(switch ((mood, guess)) {
                        (final m?, _) => m[0].toUpperCase() + moodName(m).substring(1),
                        (null, final g?) => toneOnly ? 'Perhaps $g?' : 'Seems $g',
                        _ => 'How do you feel?',
                      }),
                      onPressed: chooseMood,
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

/// Picks a feeling and how strong it is, and returns its tag like `:anxious 7:`.
class _FeelingSheet extends StatefulWidget {
  const _FeelingSheet();
  @override
  State<_FeelingSheet> createState() => _FeelingSheetState();
}

class _FeelingSheetState extends State<_FeelingSheet> {
  String? word;
  double level = 5;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    // the tint sits on white in both themes, so the ink always reads
    Widget chip(String w) => ChoiceChip(
      label: Text(w),
      selected: word == w,
      backgroundColor: Color.alphaBlend(moodTint(w).withValues(alpha: .4), Colors.white),
      selectedColor: moodTint(w),
      side: BorderSide(color: word == w ? BeeTheme.ink : Colors.transparent),
      labelStyle: const TextStyle(color: BeeTheme.ink),
      showCheckmark: false,
      onSelected: (_) => setState(() => word = w),
    );
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text('Tag a feeling', style: type.titleLarge),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final c in corners) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 8),
                      child: Text(c.label, style: type.bodySmall),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final e in emotions)
                          if (e.pleasant == c.pleasant && e.energetic == c.energetic) chip(e.word),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          // always in reach, however long the list
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('How strong? ${level.round()} of 10', style: type.bodyMedium),
                Slider(
                  value: level,
                  min: 1,
                  max: 10,
                  divisions: 9,
                  onChanged: (v) => setState(() => level = v),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: word == null
                        ? null
                        : () => Navigator.pop(context, ':$word ${level.round()}:'),
                    child: const Text('Add'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lists entry titles to link to, with a search field.
class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.titles});
  final List<String> titles;
  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final shown = widget.titles
        .where((t) => t.toLowerCase().contains(query))
        .toSet()
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .6,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(CupertinoIcons.search),
                    hintText: 'Link to an entry',
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
              ),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Entries with a title appear here.'),
                ),
              Expanded(
                child: ListView(
                  children: [
                    for (final t in shown)
                      ListTile(
                        leading: const Icon(CupertinoIcons.doc_text),
                        title: Text(t),
                        onTap: () => Navigator.pop(context, t),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
