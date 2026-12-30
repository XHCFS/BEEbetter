import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/packs.dart';
import '../../app/ports.dart';
import '../../design/tokens.dart';
import 'editor.dart';

class PackBrowser extends ConsumerStatefulWidget {
  const PackBrowser({super.key, required this.id});
  final JournalId id;
  @override
  ConsumerState<PackBrowser> createState() => _Packs();
}

class _Packs extends ConsumerState<PackBrowser> {
  PackLibrary get library => ref.read(portsProvider).guide;
  bool busy = false;
  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Couldn’t open or save this pack. Check the file and try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([PromptPack? pack]) async {
    var draft = pack;
    while (true) {
      if (!mounted) return;
      final result = await Navigator.push<PromptPack>(
        context,
        MaterialPageRoute(builder: (_) => PackEditor(initial: draft)),
      );
      if (result == null || !mounted) return;
      draft = result;
      if (await review(result, 'Save pack') && mounted) {
        await library.savePack(result);
        if (mounted) ref.invalidate(dailyProvider(widget.id));
        return;
      }
    }
  }

  Future<bool> review(PromptPack pack, String action) async =>
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('Review pack')),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView.builder(
                    padding: const EdgeInsets.all(20),
                    itemCount: pack.prompts.length + 2,
                    itemBuilder: (_, i) {
                      if (i == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pack.name,
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 2),
                            Text('By ${pack.author}', style: Theme.of(context).textTheme.bodySmall),
                            if (pack.description.isNotEmpty) ...[const SizedBox(height: 12), Text(pack.description)],
                            const SizedBox(height: 12),
                            Text(
                              '${pack.ordered ? 'In order' : 'Any order'} · ${pack.weekdays.isEmpty
                                  ? 'Every day'
                                  : ([
                                      for (final d
                                          in pack.weekdays.toList()..sort())
                                        const [
                                          'Mon',
                                          'Tue',
                                          'Wed',
                                          'Thu',
                                          'Fri',
                                          'Sat',
                                          'Sun',
                                        ][d - 1],
                                    ]).join(', ')}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 16),
                            const Divider(),
                            const SizedBox(height: 4),
                          ],
                        );
                      }
                      if (i > pack.prompts.length) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: Text(action),
                          ),
                        );
                      }
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        minLeadingWidth: 24,
                        leading: Text('$i', style: Theme.of(context).textTheme.bodySmall),
                        title: Text(pack.prompts[i - 1]),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ) ??
      false;

  Future<void> pick() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty || !mounted) return;
    final file = files.single;
    if (file.extension?.toLowerCase() != 'beepack' || file.path == null) {
      throw const FormatException();
    }
    final pack = await library.files!.preview(File(file.path!));
    if (!mounted) return;
    if (await review(pack, 'Add to library') && mounted) {
      // Imported IDs never replace an existing pack.
      await library.savePack(
        PromptPack(
          id: 'import-${DateTime.now().microsecondsSinceEpoch}',
          name: pack.name,
          author: pack.author,
          description: pack.description,
          prompts: pack.prompts,
          weekdays: pack.weekdays,
          ordered: pack.ordered,
        ),
      );
    }
  }

  Future<void> export(PromptPack pack) async {
    final file = await library.files!.exportPack(pack.id);
    final bytes = await file.readAsBytes();
    if (mounted) {
      await FilePicker.saveFile(fileName: 'prompts.beepack', bytes: bytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref
        .watch(journalsProvider)
        .requireValue
        .firstWhere((j) => j.id == widget.id)
        .settings;
    final supported = library.files != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Prompt packs')),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ref
                .watch(packsProvider)
                .when(
                  loading: () => const CircularProgressIndicator(),
                  error: (_, _) => TextButton(
                    onPressed: () => ref.invalidate(packsProvider),
                    child: const Text('Retry library'),
                  ),
                  data: (packs) {
                    final items = packs.reversed.toList();
                    return ListView.builder(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
                      itemCount: items.length + 1,
                      itemBuilder: (_, index) {
                        if (index == 0) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Choose packs for ${settings.name}. Changes apply to the next unstarted set.',
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => run(() => edit()),
                                    icon: const Icon(CupertinoIcons.add),
                                    label: const Text('New pack'),
                                  ),
                                  OutlinedButton(
                                    onPressed: !supported || busy
                                        ? null
                                        : () => run(pick),
                                    child: const Text('Import .beepack'),
                                  ),
                                ],
                              ),
                              if (!supported)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Text(
                                    'File import and export are unavailable in this preview.',
                                  ),
                                ),
                              if (busy) const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator()),
                              const SizedBox(height: 20),
                            ],
                          );
                        }
                        final p = items[index - 1];
                        final active = settings.packIds.contains(p.id);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Card(
                          child: ListTile(
                            leading: Icon(
                              color: active ? BeeTheme.honey : null,
                              active
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.square_stack_3d_up,
                            ),
                            title: Text(p.name),
                            subtitle: Text(
                              '${p.author} · ${p.prompts.length} ${p.prompts.length == 1 ? 'prompt' : 'prompts'}${active ? ' · Active' : ''}',
                            ),
                            onTap: busy
                                ? null
                                : () => run(() async {
                                    if (!await review(
                                          p,
                                          active
                                              ? 'Stop using in this journal'
                                              : 'Use in this journal',
                                        ) ||
                                        !mounted) {
                                      return;
                                    }
                                    final ids = {...settings.packIds};
                                    active ? ids.remove(p.id) : ids.add(p.id);
                                    await ref
                                        .read(portsProvider)
                                        .journals
                                        .update(
                                          widget.id,
                                          settings.copyWith(packIds: ids),
                                        );
                                    if (mounted) {
                                      ref.invalidate(dailyProvider(widget.id));
                                    }
                                  }),
                            trailing: p.builtIn && !supported
                                ? null
                                : PopupMenuButton<String>(
                                    tooltip: 'More for ${p.name}',
                                    icon: const Icon(CupertinoIcons.ellipsis),
                                    enabled: !busy,
                                    onSelected: (v) => run(
                                      () => v == 'edit' ? edit(p) : export(p),
                                    ),
                                    itemBuilder: (_) => [
                                      if (!p.builtIn)
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Text('Edit pack'),
                                        ),
                                      if (supported)
                                        const PopupMenuItem(
                                          value: 'export',
                                          child: Text('Export .beepack'),
                                        ),
                                    ],
                                  ),
                          ),
                          ),
                        );
                      },
                    );
                  },
                ),
          ),
        ),
      ),
    );
  }
}
