import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../capture/mood_picker.dart';
import '../../core/files.dart' show slug;
import '../../design/appearance.dart';
import '../../design/tokens.dart';
import '../packs/browser.dart';
import 'session_notes.dart';
import 'speech.dart';
import '../../guide/safety.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key, required this.id, required this.configure, required this.lock});
  final JournalId id;
  final VoidCallback configure;
  final Future<bool> Function(bool on) lock;
  @override
  ConsumerState<SettingsPage> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsPage> {
  String query = '';
  Future<void> saves = Future.value();

  // changes wait their turn and build on the one before, so quick taps are never lost
  // saving is too quick to show, and greying the switches for it only flickers
  Future<void> update(JournalSettings Function(JournalSettings now) change) {
    final journals = ref.read(portsProvider).journals;
    return saves = saves.then((_) => _save(journals, change));
  }

  Future<void> _save(Journals journals, JournalSettings Function(JournalSettings now) change) async {
    try {
      final now = (await journals.watch().first).firstWhere((j) => j.id == widget.id).settings;
      await journals.update(widget.id, change(now));
      if (mounted) ref.invalidate(dailyProvider(widget.id));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Couldn’t save this preference. Please try again.'),
          ),
        );
      }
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
      IconData? icon,
      Color tint = BeeTheme.honey,
    }) {
      if (!'$group $title $detail'.toLowerCase().contains(query)) return;
      final list = groups.putIfAbsent(group, () => []);
      final leading = icon == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(7),
              ),
              child: SizedBox.square(
                dimension: 29,
                child: Icon(icon, size: 17, color: Colors.white),
              ),
            );
      if (list.isNotEmpty) list.add(const Divider(height: 0.5, indent: 60));
      list.add(
        value == null
            ? ListTile(
                leading: leading,
                title: Text(title),
                subtitle: Text(detail),
                onTap: open,
                trailing: open == null
                    ? null
                    : const Icon(CupertinoIcons.chevron_right),
              )
            : SwitchListTile.adaptive(
                secondary: leading,
                title: Text(title),
                subtitle: Text(detail),
                value: value,
                onChanged: change,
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
      icon: CupertinoIcons.book_fill,
    );
    add(
      'Journal',
      'Plain journal mode',
      'Pause all prompts, streaks, reminders and celebrations.',
      value: settings.plain,
      change: (v) => update((now) => now.copyWith(plain: v)),
      icon: CupertinoIcons.doc_plaintext,
      tint: const Color(0xff8E8E93),
    );
    add(
      'Journal',
      'Session notes',
      'Review and edit a summary before a therapy session.',
      open: () => show(SessionNotes(id: widget.id)),
      icon: CupertinoIcons.person_2_fill,
      tint: const Color(0xff5AC8FA),
    );
    add(
      'Feelings',
      'How you log a mood',
      moodMethodName(ref.watch(moodMethodProvider)),
      icon: CupertinoIcons.smiley_fill,
      tint: const Color(0xffFF9500),
      open: () => show(const MoodMethodPage()),
    );
    add(
      'Guidance',
      'Prompt packs',
      'Browse, create or import .beepack files.',
      open: () => show(PackBrowser(id: widget.id)),
      icon: CupertinoIcons.square_stack_3d_up_fill,
      tint: const Color(0xffAF52DE),
    );
    for (final h in Habit.values) {
      if (settings.plain && h != Habit.daily) continue;
      final blocked =
          settings.plain ||
          h == Habit.prompts && !settings.enabled(Habit.daily) ||
          h == Habit.celebrations && !settings.enabled(Habit.milestones);
      add(
        h == Habit.daily ? 'Guidance' : 'Habits',
        h.title,
        h.description,
        value: settings.enabled(h),
        icon: switch (h) {
          Habit.daily => CupertinoIcons.sparkles,
          Habit.journal => CupertinoIcons.flame_fill,
          Habit.prompts => CupertinoIcons.checkmark_seal_fill,
          Habit.reminders => CupertinoIcons.bell_fill,
          Habit.milestones => CupertinoIcons.flag_fill,
          Habit.celebrations => CupertinoIcons.gift_fill,
        },
        tint: switch (h) {
          Habit.journal => const Color(0xffFF9500),
          Habit.reminders => const Color(0xffFF3B30),
          Habit.prompts || Habit.milestones => const Color(0xff34C759),
          _ => BeeTheme.honey,
        },
        change: blocked
            ? null
            : (v) => update((now) => now.copyWith(habits: v ? {...now.habits, h} : ({...now.habits}..remove(h)))),
      );
    }
    if (settings.plain) {
      add(
        'Habits',
        'Paused by plain journal mode',
        'Streaks, reminders and milestones come back when you turn it off.',
      );
    }
    if (settings.enabled(Habit.reminders) && !settings.plain) {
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
              (now) => second ? now.copyWith(evening: m) : now.copyWith(reminder: m),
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
            update((now) => now.copyWith(evening: 1200, clearEvening: !v)),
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
        icon: CupertinoIcons.waveform,
        tint: const Color(0xffFF2D55),
      );
    }
    add(
      'Privacy',
      'Device unlock',
      'Ask for your fingerprint, face or passcode to open this journal.',
      value: settings.locked,
      change: (on) async {
        if (await widget.lock(on) || !context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t confirm it’s you. Check that this phone has a screen lock.')),
        );
      },
      icon: CupertinoIcons.lock_fill,
      tint: const Color(0xff34C759),
    );
    if (!ref.read(portsProvider).temporary) {
      add(
        'Privacy',
        'Export journal',
        'Save every entry and voice note as plain files in a zip.',
        icon: CupertinoIcons.square_arrow_up,
        tint: const Color(0xff007AFF),
        open: () async {
          try {
            final bytes = await ref
                .read(portsProvider)
                .journals
                .export(widget.id);
            final day = DateTime.now().toIso8601String().substring(0, 10);
            await FilePicker.saveFile(
              fileName:
                  '${slug(settings.name).isEmpty ? 'journal' : slug(settings.name)}-$day.zip',
              bytes: Uint8List.fromList(bytes),
            );
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Couldn’t export the journal. Try again.'),
                ),
              );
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
      icon: CupertinoIcons.heart_fill,
      tint: const Color(0xffFF3B30),
    );
    add(
      'Privacy',
      'Local journal',
      'No accounts, tracking or automatic uploads.',
      icon: CupertinoIcons.hand_raised_fill,
      tint: const Color(0xff5856D6),
    );
    add(
      'Appearance',
      'Theme',
      'Use the same theme across journals.',
      icon: CupertinoIcons.circle_lefthalf_fill,
      tint: const Color(0xff007AFF),
      extra: Container(
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsetsDirectional.fromSTEB(60, 0, 16, 16),
        child: Wrap(
          spacing: 8,
          children: [
            for (final m in ThemeMode.values)
              ChoiceChip(
                chipAnimationStyle: Motion.chip,
                label: Text(switch (m) {
                  ThemeMode.system => 'System',
                  ThemeMode.light => 'Light',
                  ThemeMode.dark => 'Dark',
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
        // the list runs on under the home bar instead of stopping short of it
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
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
                      style: Theme.of(context).textTheme.labelSmall
                          ?.copyWith(letterSpacing: 0.4),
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
