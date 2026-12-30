import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';

typedef NotesDraft = ({DateTime since, String body});

class Drafts extends Notifier<Map<JournalId, NotesDraft>> {
  @override
  Map<JournalId, NotesDraft> build() => {};
  void save(JournalId id, NotesDraft draft) => state = {...state, id: draft};
}

final _drafts = NotifierProvider<Drafts, Map<JournalId, NotesDraft>>(
  Drafts.new,
);

class SessionNotes extends ConsumerStatefulWidget {
  const SessionNotes({super.key, required this.id});
  final JournalId id;
  @override
  ConsumerState<SessionNotes> createState() => _NotesState();
}

class _NotesState extends ConsumerState<SessionNotes> {
  final text = TextEditingController();
  DateTime? since;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    final existing = ref.read(_drafts)[widget.id];
    since = existing?.since;
    text.text = existing?.body ?? '';
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  void save() => ref.read(_drafts.notifier).save(widget.id, (
    since: since!,
    body: text.text,
  ));
  Future<void> prepare() async {
    final now = DateTime.now();
    final start = await showDatePicker(
      context: context,
      initialDate: since ?? now,
      firstDate: DateTime(1900),
      lastDate: now,
      useRootNavigator: false,
    );
    if (start == null || !mounted) return;
    if (since != null &&
        await showDialog<bool>(
              context: context,
              useRootNavigator: false,
              builder: (c) => AlertDialog(
                title: const Text('Replace this draft?'),
                content: const Text(
                  'This will replace your edits with a fresh summary.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Keep draft'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Replace'),
                  ),
                ],
              ),
            ) !=
            true) {
      return;
    }
    if (!mounted) return;
    setState(() => busy = true);
    try {
      final body = await ref
          .read(portsProvider)
          .guide
          .sessionNotes(widget.id, start);
      if (!mounted) return;
      since = start;
      text.text = body;
      save();
    } catch (_) {
      message('Couldn’t prepare your notes. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void message(String body) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body)));
    }
  }

  Future<void> export() async {
    setState(() => busy = true);
    try {
      final path = await FilePicker.saveFile(
        fileName: 'session-notes.txt',
        bytes: utf8.encode(text.text),
        mimeType: 'text/plain',
      );
      if (path != null) message('Notes exported.');
    } catch (_) {
      message('Couldn’t export your notes. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Session notes')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'Choose the date of your last session. You can edit the notes before exporting a copy.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : prepare,
                icon: const Icon(CupertinoIcons.calendar),
                label: Text(
                  since == null
                      ? 'Choose start date'
                      : 'Since ${DateFormat.yMMMd().format(since!)}',
                ),
              ),
              if (busy) const LinearProgressIndicator(),
              if (since != null) ...[
                const SizedBox(height: 16),
                TextField(
                  controller: text,
                  readOnly: busy,
                  minLines: 10,
                  maxLines: null,
                  onChanged: (_) => save(),
                  decoration: const InputDecoration(labelText: 'Private draft'),
                ),
                const SizedBox(height: 16),
                Text(
                  'Drafts last for this session. An exported copy is outside your journal lock.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : export,
                  child: const Text('Export notes'),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'BEEbetter is a journaling companion. It does not provide treatment or crisis support.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
