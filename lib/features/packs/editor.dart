import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../design/motion.dart';
import '../../app/packs.dart';

class PackEditor extends StatefulWidget {
  const PackEditor({super.key, this.initial});
  final PromptPack? initial;
  @override
  State<PackEditor> createState() => _EditorState();
}

class _EditorState extends State<PackEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.initial?.name);
  late final author = TextEditingController(text: widget.initial?.author);
  late final description = TextEditingController(
    text: widget.initial?.description,
  );
  late final prompts = [
    for (final text in widget.initial?.prompts ?? [''])
      TextEditingController(text: text),
  ];
  late final days = {...?widget.initial?.weekdays};
  late bool ordered = widget.initial?.ordered ?? false;
  @override
  void dispose() {
    for (final c in [name, author, description, ...prompts]) {
      c.dispose();
    }
    super.dispose();
  }

  void review() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      PromptPack(
        id:
            widget.initial?.id ??
            'custom-${DateTime.now().microsecondsSinceEpoch}',
        name: name.text.trim(),
        author: author.text.trim().isEmpty ? 'Anonymous' : author.text.trim(),
        description: description.text.trim(),
        ordered: ordered,
        weekdays: days,
        prompts: [for (final p in prompts) p.text.trim()],
      ),
    );
  }

  Widget field(
    String label,
    TextEditingController c, {
    bool optional = false,
    bool multiline = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: c,
      maxLines: multiline ? null : 1,
      decoration: InputDecoration(labelText: label),
      validator: (v) =>
          optional || v!.trim().isNotEmpty ? null : 'Enter $label',
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.initial == null ? 'New pack' : 'Edit pack'),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Packs are available to all journals on this device. Keep private reflections in your journal.',
                  ),
                  const SizedBox(height: 20),
                  field('Pack name', name),
                  field('Author (optional)', author, optional: true),
                  field(
                    'Description',
                    description,
                    multiline: true,
                    optional: true,
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Follow this order'),
                    subtitle: const Text('Use the prompts in the order shown.'),
                    value: ordered,
                    onChanged: (v) => setState(() => ordered = v),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Use on selected days, or leave empty for every day.',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (var d = 1; d <= 7; d++)
                        FilterChip(
                          chipAnimationStyle: Motion.chip,
                          // seven fit one row on a phone without the tick
                          showCheckmark: false,
                          labelPadding: EdgeInsets.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          label: Text(
                            const [
                              'Mon',
                              'Tue',
                              'Wed',
                              'Thu',
                              'Fri',
                              'Sat',
                              'Sun',
                            ][d - 1],
                          ),
                          selected: days.contains(d),
                          onSelected: (v) =>
                              setState(() => v ? days.add(d) : days.remove(d)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  for (var i = 0; i < prompts.length; i++)
                    Column(
                      key: ObjectKey(prompts[i]),
                      children: [
                        field('Prompt ${i + 1}', prompts[i], multiline: true),
                        if (prompts.length > 1)
                          Wrap(
                            children: [
                              IconButton(
                                tooltip: 'Move up',
                                onPressed: i == 0
                                    ? null
                                    : () => setState(
                                        () => prompts.insert(
                                          i - 1,
                                          prompts.removeAt(i),
                                        ),
                                      ),
                                icon: const Icon(CupertinoIcons.arrow_up),
                              ),
                              IconButton(
                                tooltip: 'Move down',
                                onPressed: i == prompts.length - 1
                                    ? null
                                    : () => setState(
                                        () => prompts.insert(
                                          i + 1,
                                          prompts.removeAt(i),
                                        ),
                                      ),
                                icon: const Icon(CupertinoIcons.arrow_down),
                              ),
                              IconButton(
                                tooltip: 'Remove prompt',
                                onPressed: () => setState(
                                  () => prompts.removeAt(i).dispose(),
                                ),
                                icon: const Icon(CupertinoIcons.minus_circle),
                              ),
                            ],
                          ),
                      ],
                    ),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => prompts.add(TextEditingController())),
                    icon: const Icon(CupertinoIcons.add),
                    label: const Text('Add prompt'),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: review,
                    child: const Text('Review pack'),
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
