import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../design/motion.dart';
import '../../design/press.dart';

class Setup extends StatefulWidget {
  const Setup({
    super.key,
    required this.initial,
    required this.onSubmit,
    required this.temporary,
    this.first = false,
  });
  final JournalSettings initial;
  final Future<void> Function(JournalSettings) onSubmit;
  final bool first, temporary;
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
      .then((s) => jsonDecode(s) as Map<String, dynamic>);
  int step = 0;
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
      0 => widget.first ? 'Your first journal' : 'Journal setup',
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
          title: Text(baseline ? 'WHO-5 · ${step - 1} of 5' : 'BEEbetter'),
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
                duration: Motion.fadeIn,
                reverseDuration: Motion.fadeOut,
                child: ListView(
                  key: ValueKey(step),
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
                  children: [
                    Text(
                      heading,
                      style: type.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (step == 0) ...[
                      const Text(
                        'Each journal has its own entries, calendar and routine. You can switch journals from Today.',
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: name,
                        textCapitalization: TextCapitalization.words,
                        maxLength: 48,
                        decoration: const InputDecoration(
                          labelText: 'Journal name',
                          hintText: 'My journal',
                        ),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Plain journal'),
                        subtitle: const Text(
                          'Write freely without prompts, streaks or reminders.',
                        ),
                        value: plain,
                        onChanged: (v) => setState(() => plain = v),
                      ),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Require device unlock'),
                        subtitle: const Text(
                          'Use the device lock when opening this journal.',
                        ),
                        value: locked,
                        onChanged: (v) => setState(() => locked = v),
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
                          if (!result.hasData) {
                            return const LinearProgressIndicator();
                          }
                          final data = result.requireData;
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
                                onChanged: (v) => setState(() => scores[i] = v),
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
                      const SizedBox(height: 16),
                      const Text(
                        'These preferences guide your routine. They don’t schedule notifications.',
                      ),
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
                    if (step == 0 && !plain)
                      TextButton(
                        onPressed: busy ? null : () => submit(skip: true),
                        child: const Text('Skip questions'),
                      ),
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
