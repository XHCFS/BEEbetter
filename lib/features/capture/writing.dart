import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;

import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import '../../app/ports.dart';
import '../../core/markdown.dart';
import '../../design/entry_route.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart';
import '../../guide/safety.dart';
import 'markdown_view.dart';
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
    this.openLinked,
  });
  final JournalStore store;
  final Future<String?> Function(String text)? readMood;
  final Future<String?> Function(File wav)? readVoiceMood;
  final Future<String?> Function(File wav)? transcribe;

  /// Called after closing when the entry's words suggest the writer may be in crisis.
  final VoidCallback? concern;

  /// Opens the entry a `[[title]]` link points to.
  final void Function(String title)? openLinked;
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
  late bool reading = widget.entry?.body.trim().isNotEmpty ?? false;
  Directory? folder;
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
      widget.store.folderOf(id).then((d) {
        if (mounted) setState(() => folder = d);
      }, onError: (_) {});
    }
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

  Future<void> attach(File recording) async {
    final id = await saved();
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
    title.dispose();
    body.dispose();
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

  void insertBlock(String block) => replaceSelection((_) {
    final before = body.selection.isValid
        ? body.selection.textBefore(body.text)
        : body.text;
    return '${before.isEmpty || before.endsWith('\n\n')
        ? ''
        : before.endsWith('\n')
        ? '\n'
        : '\n\n'}$block';
  });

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
      builder: (context) =>
          _LinkSheet(titles: [for (final e in all) e.title.trim()]),
    );
    if (picked != null) replaceSelection((_) => '[[$picked]]');
  }

  Future<void> addFeeling() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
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
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tag a feeling', style: type.titleLarge),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final w in feelingWords)
                  ChoiceChip(
                    label: Text(w),
                    selected: word == w,
                    backgroundColor: moodTint(w).withValues(alpha: .3),
                    selectedColor: moodTint(w),
                    side: BorderSide(
                      color: word == w ? BeeTheme.ink : Colors.transparent,
                    ),
                    labelStyle: const TextStyle(color: BeeTheme.ink),
                    showCheckmark: false,
                    onSelected: (_) => setState(() => word = w),
                  ),
              ],
            ),
            const SizedBox(height: 16),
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
