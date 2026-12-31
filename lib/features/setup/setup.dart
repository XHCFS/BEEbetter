import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../capture/mood_picker.dart';
import '../../design/bee.dart';
import '../../design/press.dart';

class Setup extends StatefulWidget {
  const Setup({
    super.key,
    required this.initial,
    required this.onSubmit,
    required this.temporary,
    this.first = false,
    this.restore,
  });
  final JournalSettings initial;
  final Future<void> Function(JournalSettings) onSubmit;
  final bool first, temporary;

  /// Brings journals in from a backup, where there can be one.
  final VoidCallback? restore;
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final name = TextEditingController(text: widget.initial.name);
  late bool plain = widget.initial.plain;
  late bool locked = widget.initial.locked;
  late final answers = widget.initial.answers;
  late final goals = {...answers.goals};
  late final scores = List<int?>.generate(5, (i) => answers.baseline?[i]);
  late int minutes = answers.minutes;
  late String? time = answers.time, mode = answers.mode;
  late final questionnaire = rootBundle
      .loadString('assets/setup/who5.json')
      .then((s) => loaded = jsonDecode(s) as Map<String, dynamic>);
  // kept so a new question page shows at once instead of a loading bar for one frame
  Map<String, dynamic>? loaded;
  int step = 0;
  bool forward = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void move(int next) {
    FocusScope.of(context).unfocus();
    setState(() {
      forward = next > step;
      step = next;
      error = null;
    });
  }

  Future<void> submit({bool skip = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final baseline = scores.every((v) => v != null)
        ? scores.cast<int>().toList()
        : null;
    final exam = skip || plain
        ? answers
        : Examination(
            goals: Set.unmodifiable(goals),
            baseline: baseline,
            minutes: minutes,
            time: time,
            mode: mode,
          );
    try {
      await widget.onSubmit(
        JournalSettings(
          name.text.trim().isEmpty ? 'My journal' : name.text.trim(),
          answers: exam,
          reminder: widget.initial.reminder,
          evening: widget.initial.evening,
          habits: widget.initial.habits,
          packIds: widget.initial.packIds,
          locked: locked,
          plain: plain,
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Couldn’t finish setup. Check your device lock and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget options<T>(List<T> list, T? selected, ValueChanged<T> change) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final v in list)
        ChoiceChip(
          chipAnimationStyle: Motion.chip,
          label: Text('$v'),
          selected: v == selected,
          onSelected: (_) => setState(() => change(v)),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final baseline = step >= 2 && step <= 6;
    final i = step - 2;
    final heading = switch (step) {
      0 => widget.first ? 'Welcome to BEEbetter' : 'Journal setup',
      1 => 'What brings you here?',
      7 => 'Your daily rhythm',
      _ => 'Over the last two weeks…',
    };
    return PopScope(
      canPop: step == 0 && !busy,
      onPopInvokedWithResult: (done, _) {
        if (!done && !busy && step > 0) move(step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leading: step > 0
              ? BackButton(onPressed: busy ? null : () => move(step - 1))
              : Navigator.canPop(context)
              ? CloseButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                )
              : null,
          title: Text(baseline ? 'Check-in · ${step - 1} of 5' : 'BEEbetter'),
          actions: [
            if (step > 0)
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        if (step == 1) {
                          goals.clear();
                          move(2);
                        } else if (baseline) {
                          scores.fillRange(0, 5, null);
                          move(7);
                        } else {
                          minutes = answers.minutes;
                          time = answers.time;
                          mode = answers.mode;
                          submit();
                        }
                      },
                child: const Text('Skip'),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                reverseDuration: const Duration(milliseconds: 220),
                // pages slide in the direction of travel so a new question never looks like a cleared answer
                transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                    position: Tween(
                      begin: Offset((child.key == ValueKey(step)) == forward ? .18 : -.18, 0),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
                    child: child,
                  ),
                ),
                child: ListView(
                  key: ValueKey(step),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
                  children: [
                    if (step == 0 && widget.first) ...[
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: Bee('write', size: 150),
                      ),
                      const SizedBox(height: 20),
                    ],
                    Text(
                      heading,
                      style: type.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (step == 0) ...[
                      Text(
                        widget.first
                            ? 'A private journal that stays on this phone. Give it a name to begin.'
                            : 'Each journal has its own entries, calendar and routine. You can switch journals from Today.',
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 48,
                        decoration: const InputDecoration(
                          labelText: 'Journal name',
                          hintText: 'My journal',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (widget.temporary)
                        const Text(
                          'Preview · Closing the app clears this session.',
                        ),
                    ] else if (step == 1) ...[
                      const Text(
                        'Choose any goals for your prompts. You can change them later.',
                      ),
                      const SizedBox(height: 16),
                      for (final goal in Goal.values)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(goal.label),
                          value: goals.contains(goal),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              goals.add(goal);
                            } else {
                              goals.remove(goal);
                            }
                          }),
                        ),
                    ] else if (baseline)
                      FutureBuilder<Map<String, dynamic>>(
                        future: questionnaire,
                        builder: (context, result) {
                          if (result.hasError) {
                            return const Text(
                              'Questionnaire unavailable. You can skip this step.',
                            );
                          }
                          final data = result.data ?? loaded;
                          if (data == null) {
                            return const LinearProgressIndicator();
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'This optional well-being check gives you a starting point for comparison. It cannot diagnose a condition.',
                              ),
                              const SizedBox(height: 20),
                              Text(
                                data['items'][i] as String,
                                style: type.titleLarge,
                              ),
                              const SizedBox(height: 12),
                              RadioGroup<int>(
                                groupValue: scores[i],
                                onChanged: (v) {
                                  setState(() => scores[i] = v);
                                  // a short pause lets the choice register before the next question slides in
                                  Future.delayed(
                                    const Duration(milliseconds: 350),
                                    () {
                                      if (mounted && step == i + 2) {
                                        move(step + 1);
                                      }
                                    },
                                  );
                                },
                                child: Column(
                                  children: [
                                    for (int v = 5; v >= 0; v--)
                                      RadioListTile<int>(
                                        value: v,
                                        contentPadding: EdgeInsets.zero,
                                        title: Text(
                                          data['answers'][v] as String,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              ExpansionTile(
                                tilePadding: EdgeInsets.zero,
                                title: const Text('Source and license'),
                                children: [
                                  SelectableText(
                                    "${data['source']}\n${data['license']}",
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      )
                    else ...[
                      const Text('How many minutes feel manageable?'),
                      options([1, 5, 15], minutes, (v) => minutes = v),
                      const SizedBox(height: 24),
                      const Text('When do you prefer to reflect?'),
                      options(
                        ['Morning', 'Afternoon', 'Evening'],
                        time,
                        (v) => time = v,
                      ),
                      const SizedBox(height: 24),
                      const Text('How do you like to capture thoughts?'),
                      options(['Writing', 'Speaking'], mode, (v) => mode = v),
                      // the mood model is app-wide, so it is asked once, with the first journal
                      if (widget.first) ...[
                        const SizedBox(height: 24),
                        const Text('How would you like to name a feeling?'),
                        const SizedBox(height: 8),
                        Consumer(
                          builder: (_, ref, _) => MoodMethodList(
                            method: ref.watch(moodMethodProvider),
                            onChanged: ref.read(moodMethodProvider.notifier).select,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      const Text('You can change these any time in Settings.'),
                    ],
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 24),
                    Press(
                      builder: (_) => FilledButton(
                        onPressed:
                            busy || (baseline && scores[step - 2] == null)
                            ? null
                            : () {
                                if (plain || step == 7) {
                                  submit();
                                } else {
                                  move(step + 1);
                                }
                              },
                        child: Text(
                          busy
                              ? 'Opening…'
                              : plain || step == 7
                              ? 'Open journal'
                              : 'Continue',
                        ),
                      ),
                    ),
                    if (step == 0 && !plain) ...[
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: busy ? null : () => submit(skip: true),
                        child: const Text('Skip questions'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () {
                                plain = true;
                                submit();
                              },
                        child: Text(
                          'Just write, no prompts or streaks',
                          style: type.bodyMedium?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                      if (widget.restore case final restore? when widget.first)
                        TextButton(onPressed: busy ? null : restore, child: const Text('I have a backup')),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
