import 'package:beebetter/data/database/app_database.dart';
import 'package:beebetter/journal/home.dart';
import 'package:beebetter/journal/journal.dart';
import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Write, reopen, protect unsaved edits and see real totals', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(
      DatabaseConnection(NativeDatabase.memory()),
    );
    addTearDown(db.close);
    final id = await db
        .into(db.user)
        .insert(UserCompanion.insert(name: 'Test'));
    await tester.pumpWidget(MaterialApp(home: Home(journal: Journal(db, id))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New entry'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'A walk');
    await tester.enterText(find.byType(TextField).last, 'A bright morning');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Journal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Timeline'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A walk'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Unfinished');
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(find.text('A walk'), findsOneWidget);
    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.text('1 entry across 1 day'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
