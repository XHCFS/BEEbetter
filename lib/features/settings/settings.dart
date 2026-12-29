import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../core/files.dart' show slug;
import '../../design/appearance.dart';
import '../packs/browser.dart';
import 'session_notes.dart';
import 'speech.dart';
import '../../guide/safety.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, required this.id, required this.configure});
  final JournalId id;
  final VoidCallback configure;
  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  String query = '';
  bool saving = false;
  Future<void> update(JournalSettings next) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await ref.read(portsProvider).journals.update(widget.id, next);
      if (mounted) ref.invalidate(dailyProvider(widget.id));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t save this preference. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref
        .watch(journalsProvider)
        .requireValue
        .firstWhere((j) => j.id == widget.id)
        .settings;
    final mode = ref.watch(appearanceProvider);
    final groups = <String, List<Widget>>{};
    void add(
      String group,
      String title,
      String detail, {
      VoidCallback? open,
      bool? value,
      ValueChanged<bool>? change,
      Widget? extra,
    }) {
      if (!'$group $title $detail'.toLowerCase().contains(query)) return;
      final list = groups.putIfAbsent(group, () => []);
      list.add(
        value == null
            ? ListTile(
                title: Text(title),
                subtitle: Text(detail),
                onTap: open,
                trailing: open == null ? null : const Icon(CupertinoIcons.chevron_right),
              )
            : SwitchListTile.adaptive(
                title: Text(title),
                subtitle: Text(detail),
                value: value,
                onChanged: saving ? null : change,
              ),
      );
      if (extra != null) list.add(extra);
    }

    void show(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    add(
      'Journal',
      'Journal setup',
      'Rename ${settings.name} or revisit goals and time.',
      open: widget.configure,
    );
    add(
      'Journal',
      'Plain journal mode',
      'Pause all prompts, streaks, reminders and celebrations.',
      value: settings.plain,
      change: (v) => update(settings.copyWith(plain: v)),
    );
    add(
      'Journal',
      'Session notes',
      'Review and edit a summary before a therapy session.',
      open: () => show(SessionNotes(id: widget.id)),
    );
    add(
      'Guidance',
      'Prompt packs',
      'Browse, create or import .beepack files.',
      open: () => show(PackBrowser(id: widget.id)),
    );
    for (final h in Habit.values) {
      final blocked =
          settings.plain ||
          h == Habit.prompts && !settings.enabled(Habit.daily) ||
          h == Habit.celebrations && !settings.enabled(Habit.milestones);
      add(
        h == Habit.daily ? 'Guidance' : 'Habits',
        h.title,
        h.description,
        value: settings.enabled(h),
        change: blocked
            ? null
            : (v) {
                final habits = {...settings.habits};
                v ? habits.add(h) : habits.remove(h);
                update(settings.copyWith(habits: habits));
              },
      );
    }
    if (settings.enabled(Habit.reminders)) {
      void time(int minutes, bool second) {
        final initial = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
        add(
          'Habits',
          second ? 'Evening reminder time' : 'Daily reminder time',
          initial.format(context),
          open: () async {
            final choice = await showTimePicker(
              context: context,
              initialTime: initial,
              useRootNavigator: false,
            );
            if (choice == null || !mounted) return;
            final m = choice.hour * 60 + choice.minute;
            await update(
              second
                  ? settings.copyWith(evening: m)
                  : settings.copyWith(reminder: m),
            );
          },
        );
      }

      time(settings.reminder, false);
      add(
        'Habits',
        'Evening reminder',
        'Offer a second invitation to write.',
        value: settings.evening != null,
        change: (v) =>
            update(settings.copyWith(evening: 1200, clearEvening: !v)),
      );
      if (settings.evening != null) time(settings.evening!, true);
      if (ref.watch(portsProvider).temporary) {
        add(
          'Habits',
          'Reminder preview',
          'Times last for this session. No notifications are scheduled.',
        );
      }
    }
    if (ref.read(portsProvider).speech case final speech?) {
      add(
        'Voice',
        'Transcription',
        'Turn voice notes into text on this device.',
        open: () => show(SpeechPage(speech: speech)),
      );
    }
    add(
      'Privacy',
      'Device unlock',
      settings.locked
          ? 'Required to open this journal. Change in setup.'
          : 'Enable a lock for this journal in setup.',
      open: widget.configure,
    );
    if (!ref.read(portsProvider).temporary) {
      add(
        'Privacy',
        'Export journal',
        'Save every entry and voice note as plain files in a zip.',
        open: () async {
          try {
            final bytes = await ref.read(portsProvider).journals.export(widget.id);
            final day = DateTime.now().toIso8601String().substring(0, 10);
            await FilePicker.saveFile(
              fileName: '${slug(settings.name).isEmpty ? 'journal' : slug(settings.name)}-$day.zip',
              bytes: Uint8List.fromList(bytes),
            );
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t export the journal. Try again.')));
            }
          }
        },
      );
    }
    add(
      'Support',
      'Get support now',
      'Help lines if you’re struggling or in crisis.',
      open: () => showSupport(context),
    );
    add(
      'Privacy',
      'Local journal',
      'No accounts, tracking or automatic uploads.',
    );
    add(
      'Appearance',
      'Theme',
      'Use the same theme across journals.',
      extra: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Wrap(
          spacing: 8,
          children: [
            for (final m in ThemeMode.values)
              ChoiceChip(
                label: Text(switch (m) {
                  ThemeMode.system => 'System',
                  ThemeMode.light => 'Paper',
                  ThemeMode.dark => 'Ink night',
                }),
                selected: mode == m,
                onSelected: (_) =>
                    ref.read(appearanceProvider.notifier).select(m),
              ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(CupertinoIcons.search),
                    hintText: 'Search settings',
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
                if (groups.isEmpty)
                  const ListTile(title: Text('No matching settings')),
                for (final group in groups.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
                    child: Text(
                      group.key.toUpperCase(),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(letterSpacing: 0.4),
                    ),
                  ),
                  Card(child: Column(children: group.value)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
