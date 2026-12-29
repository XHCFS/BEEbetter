import 'package:beebetter/app/ports.dart';
import 'package:beebetter/features/browser/browser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('word matches first, then entries related by meaning', (t) async {
    final now = DateTime(2026, 12, 29, 20);
    final rows = [
      EntrySummary(id: 'a', createdAt: now, title: 'Rent', body: 'Money is tight this month'),
      EntrySummary(id: 'b', createdAt: now, title: 'Night', body: 'Woke at 4am, heart racing'),
      EntrySummary(id: 'c', createdAt: now, title: 'Walk', body: 'Lovely walk by the lake'),
    ];
    final asked = <String>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Browser(
          entries: rows,
          today: now,
          open: (_, _) async => false,
          related: (q, among) async {
            asked.add(q);
            return ['b', 'a'];
          },
        ),
      ),
    ));
    await t.tap(find.byTooltip('Search journal'));
    await t.pump();
    await t.enterText(find.byType(TextField), 'money');
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
    expect(asked, ['money']);
    expect(find.text('RELATED BY MEANING'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Night'), findsOneWidget);
    expect(find.text('Walk'), findsNothing);
    expect(t.getTopLeft(find.text('Rent')).dy, lessThan(t.getTopLeft(find.text('Night')).dy));
  });
}
