import 'dart:async';

import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/app/warm.dart';
import 'package:beebetter/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the first frame already shows today and its prompt', (t) async {
    final ports = Preview();
    addTearDown(ports.dispose);
    await ports.journals.create(const JournalSettings('Mine', habits: {Habit.daily}));
    final scope = ProviderContainer(overrides: [portsProvider.overrideWithValue(ports)]);
    addTearDown(scope.dispose);
    await t.runAsync(() => warm(scope));
    await t.pumpWidget(UncontrolledProviderScope(container: scope, child: const BeeBetter()));
    expect(find.text('Write freely'), findsOneWidget);
    expect(find.text('Reflect'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });

  // asking settles the set for the day, so it would be the wrong one once daily prompts are turned on
  testWidgets('a journal without daily prompts is not asked for a set', (t) async {
    final ports = Preview();
    addTearDown(ports.dispose);
    await ports.journals.create(const JournalSettings('Mine', habits: {}));
    var asked = false;
    final scope = ProviderContainer(overrides: [
      portsProvider.overrideWithValue(ports),
      dailyProvider.overrideWith((ref, id) {
        asked = true;
        return ports.today(id);
      }),
    ]);
    addTearDown(scope.dispose);
    await t.runAsync(() => warm(scope));
    expect(asked, isFalse);
  });

  testWidgets('storage that never answers cannot hold the launch screen', (t) async {
    var asked = false;
    final late = StreamController<List<JournalInfo>>();
    addTearDown(late.close);
    final scope = ProviderContainer(
      overrides: [
        journalsProvider.overrideWith((_) => late.stream),
        entriesProvider.overrideWith((_, _) {
          asked = true;
          return const Stream.empty();
        }),
      ],
    );
    addTearDown(scope.dispose);
    var open = false;
    await t.runAsync(() => warm(scope, limit: const Duration(milliseconds: 50)).then((_) => open = true));
    expect(open, isTrue);
    // what arrives after the limit is left alone, or it would stay loaded for good
    late.add([(id: 'a', settings: const JournalSettings('Mine'))]);
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    expect(asked, isFalse);
  });
}
