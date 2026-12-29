import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../data/database/tables.dart';

const families = {
  'Joy': [
    Mood.cheerful,
    Mood.content,
    Mood.proud,
    Mood.optimistic,
    Mood.excited,
    Mood.enthusiastic,
    Mood.playful,
    Mood.satisfied,
    Mood.grateful,
  ],
  'Trust': [
    Mood.secure,
    Mood.confident,
    Mood.supported,
    Mood.accepted,
    Mood.compassionate,
    Mood.affectionate,
    Mood.warm,
    Mood.sentimental,
    Mood.tender,
    Mood.caring,
    Mood.romantic,
    Mood.passionate,
    Mood.faithful,
    Mood.assured,
    Mood.reliable,
  ],
  'Fear': [
    Mood.afraid,
    Mood.anxious,
    Mood.insecure,
    Mood.scared,
    Mood.nervous,
    Mood.terrified,
    Mood.panicked,
    Mood.helpless,
    Mood.apprehensive,
  ],
  'Surprise': [
    Mood.surprised,
    Mood.amazed,
    Mood.astonished,
    Mood.confused,
    Mood.shocked,
    Mood.perplexed,
    Mood.disoriented,
    Mood.startled,
  ],
  'Sadness': [
    Mood.sad,
    Mood.lonely,
    Mood.disappointed,
    Mood.hurt,
    Mood.guilty,
    Mood.depressed,
    Mood.grief,
    Mood.isolated,
    Mood.hopeless,
  ],
  'Disgust': [Mood.disgusted, Mood.contemptuous, Mood.resentful],
  'Anger': [
    Mood.angry,
    Mood.frustrated,
    Mood.irritated,
    Mood.enraged,
    Mood.jealous,
    Mood.furious,
    Mood.annoyed,
  ],
  'Anticipation': [
    Mood.interested,
    Mood.curious,
    Mood.eager,
    Mood.hopeful,
    Mood.alert,
    Mood.expectant,
  ],
};

class EmotionWheel extends StatefulWidget {
  final Mood? selected;
  const EmotionWheel({super.key, this.selected});

  @override
  State<EmotionWheel> createState() => _WheelState();
}

class _WheelState extends State<EmotionWheel> {
  String query = '';
  String? family;
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget group(String name) {
    final colors = Theme.of(context).colorScheme;
    final selected = families[name]!.contains(widget.selected);
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        minimumSize: const Size(92, 52),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        backgroundColor: selected ? colors.primary : colors.primaryContainer,
        foregroundColor: selected
            ? colors.onPrimary
            : colors.onPrimaryContainer,
      ),
      onPressed: () => setState(() => family = name),
      child: Text(name),
    );
  }

  Widget wheel(BuildContext context, BoxConstraints bounds) {
    final names = families.keys.toList();
    if (bounds.maxWidth < 320 ||
        MediaQuery.textScalerOf(context).scale(14) > 15) {
      return Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: names.map(group).toList(),
      );
    }
    final width = math.min(bounds.maxWidth, 400.0);
    return Center(
      child: SizedBox(
        width: width,
        height: 300,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(
              Icons.hive_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.primary,
            ),
            for (int i = 0; i < names.length; i++)
              Positioned(
                left: (width - 96) * (1 + math.sin(i * math.pi / 4)) / 2,
                top: 124 * (1 - math.cos(i * math.pi / 4)),
                width: 96,
                child: group(names[i]),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final choices = query.isEmpty
        ? family == null
              ? null
              : families[family]
        : Mood.values.where((m) => m.name.contains(query)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            Row(
              children: [
                if (family != null)
                  IconButton(
                    tooltip: 'All feelings',
                    onPressed: () {
                      search.clear();
                      setState(() {
                        family = null;
                        query = '';
                      });
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: Text(
                    family ?? 'How did you feel?',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: search,
              onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
              decoration: const InputDecoration(
                labelText: 'Find a feeling',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 16),
            if (choices == null) ...[
              LayoutBuilder(builder: wheel),
              TextButton(
                onPressed: () => Navigator.pop(context, Mood.neutral),
                child: const Text('Neutral'),
              ),
            ] else if (choices.isEmpty)
              const Text('No matches. Try another word.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final mood in choices)
                    ChoiceChip(
                      label: Text(mood.name),
                      selected: widget.selected == mood,
                      onSelected: (_) => Navigator.pop(context, mood),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
