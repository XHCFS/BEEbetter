import 'package:beebetter/data/database/app_database.dart';
import 'package:beebetter/data/database/tables.dart' as schema;
import 'package:beebetter/journal/journal.dart';
import 'package:beebetter/journal/profile.dart';
import 'package:beebetter/journal/setup.dart';
import 'package:beebetter/widgets/emotion_wheel.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Every mood can be picked without searching', () {
    expect([
      ...families.values.expand((values) => values),
      schema.Mood.neutral,
    ], unorderedEquals(schema.Mood.values));
  });

  testWidgets('Goals and optional details survive a return to the journal', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(db.close);
    final id = await db
        .into(db.user)
        .insert(UserCompanion.insert(name: 'User'));
    final journal = Journal(db, id);
    final guest = await journal.loadProfile();
    expect(guest.configured, isFalse);
    Profile? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Setup(
          journal: journal,
          initial: guest,
          onSaved: (p) => saved = p,
        ),
      ),
    );
    await tester.tap(find.text('Mindfulness'));
    await tester.enterText(find.byType(TextFormField).first, 'Sam');
    await tester.enterText(find.byType(TextFormField).last, '33');
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open my journal'));
    await tester.pumpAndSettle();
    expect(saved?.name, 'Sam');
    final profile = await Journal(db, id).loadProfile();
    expect(profile.age, 33);
    expect(profile.configured, isTrue);
    expect(profile.goals, contains('Mindfulness'));
  });

  for (final size in [const Size(320, 600), const Size(390, 844)]) {
    testWidgets('Pick a feeling at ${size.width} logical pixels', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      schema.Mood? selected;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(size.width < 350 ? 1.8 : 1),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () async {
                  selected = await showModalBottomSheet<schema.Mood>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => const EmotionWheel(),
                  );
                },
                child: const Text('Choose'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Joy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('cheerful'));
      await tester.pumpAndSettle();
      expect(selected, schema.Mood.cheerful);
    });
  }
}
