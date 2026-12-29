import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/background_gradient.dart';
import 'journal.dart';
import 'model_manager.dart';
import 'profile.dart';

class Setup extends StatefulWidget {
  final Journal journal;
  final Profile initial;
  final ValueChanged<Profile> onSaved;
  const Setup({
    super.key,
    required this.journal,
    required this.initial,
    required this.onSaved,
  });
  @override
  State<Setup> createState() => _SetupState();
}

class _SetupState extends State<Setup> {
  late final name = TextEditingController(text: widget.initial.name);
  late final age = TextEditingController(text: widget.initial.age?.toString());
  late final goals = {...widget.initial.goals};
  final form = GlobalKey<FormState>();
  bool saving = false;

  @override
  void dispose() {
    name.dispose();
    age.dispose();
    super.dispose();
  }

  Future<void> save({bool skip = false}) async {
    if (saving || (!skip && !form.currentState!.validate())) return;
    final initial = widget.initial;
    final value = Profile(
      name: skip ? initial.name : name.text.trim(),
      age: skip ? initial.age : int.tryParse(age.text),
      goals: skip ? initial.goals : goals,
      configured: true,
    );
    setState(() => saving = true);
    try {
      await widget.journal.saveProfile(value);
      if (mounted) widget.onSaved(value);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Couldn’t save your preferences. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial.configured;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: editing ? AppBar(title: const Text('Profile & goals')) : null,
      body: BackgroundGradient(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: form,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(24),
                  children: [
                    if (editing)
                      ListTile(
                        leading: const Icon(Icons.offline_pin_outlined),
                        title: const Text("Transcription models"),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const ModelManager(),
                          ),
                        ),
                      ),
                    if (!editing) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Icon(
                          Icons.hive_outlined,
                          size: 48,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Welcome to BEEbetter',
                        style: theme.textTheme.headlineLarge,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Write freely or follow a prompt. Your journal is stored on this device.',
                      ),
                      const SizedBox(height: 28),
                    ],
                    Text(
                      'What brings you here?',
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Choose any goals to guide your prompts. You can change them later.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final goal in goalCategories.keys)
                          FilterChip(
                            label: Text(goal),
                            selected: goals.contains(goal),
                            onSelected: saving
                                ? null
                                : (add) => setState(() {
                                    if (add) {
                                      goals.add(goal);
                                    } else {
                                      goals.remove(goal);
                                    }
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: name,
                      enabled: !saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Preferred name (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: age,
                      enabled: !saving,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(3),
                      ],
                      validator: (text) {
                        if (text == null || text.isEmpty) return null;
                        final n = int.tryParse(text) ?? 0;
                        return n > 0 && n <= 120
                            ? null
                            : 'Enter an age from 1 to 120 or leave blank.';
                      },
                      decoration: const InputDecoration(
                        labelText: 'Age (optional)',
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: saving ? null : () => save(),
                      child: Text(editing ? 'Save changes' : 'Open my journal'),
                    ),
                    if (!editing)
                      TextButton(
                        onPressed: saving ? null : () => save(skip: true),
                        child: const Text('Skip for now'),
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
