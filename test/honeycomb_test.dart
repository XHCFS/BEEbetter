import 'package:beebetter/features/honeycomb/comb_index.dart';
import 'package:beebetter/features/honeycomb/honeycomb.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final day = DateTime(2024, 2, 29);
  final entries = [
    CombEntry(
      id: 'a',
      createdAt: DateTime(2024, 2, 29, 8),
      title: 'Morning light',
      textMood: 'happy',
      voiceMood: 'sad',
    ),
    CombEntry(
      id: 'b',
      createdAt: DateTime(2024, 2, 29, 19),
      title: 'Late walk',
      chosenMood: 'calm',
      textMood: 'angry',
      voiceMood: 'sad',
    ),
    CombEntry(id: 'c', createdAt: DateTime(2024, 3, 1), title: 'Friday'),
  ];
  test('Leap days, cross-month Mondays and overrides share one index', () {
    final index = CombIndex(entries);
    expect(CombLevel.days.dates(day).length, 29);
    expect(index.at(CombLevel.days, day)!.entries.first.id, 'b');
    expect(index.at(CombLevel.weeks, DateTime(2024, 2, 26))!.entries.length, 3);
    expect(index.at(CombLevel.months, day)!.entries.length, 2);
    expect(index.at(CombLevel.years, day)!.entries.length, 3);
    expect(entries[1].tint, moodTint('calm'));
    // the words win over tone of voice
    expect(entries.first.tint, moodTint('happy'));
  });

  Future<void> mount(
    WidgetTester tester, {
    double scale = 1,
    bool calm = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: calm,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 360,
                child: Honeycomb(
                  entries: entries,
                  today: day,
                  onOpen: (_, id) async => false,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('A day unfolds into its entries newest first', (tester) async {
    await mount(tester);
    final target = find.text('29');
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Late walk')).dy,
      lessThan(tester.getTopLeft(find.text('Morning light')).dy),
    );
    expect(find.text('Friday'), findsNothing);
    expect(find.textContaining(' · happy'), findsOneWidget);
    expect(find.textContaining('Voice:'), findsNothing);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(target, findsOneWidget);
  });

  testWidgets('Two fingers merge days into weeks and can reverse', (
    tester,
  ) async {
    await mount(tester);
    var center = tester.getCenter(find.text('16'));
    Future<void> pinch(double from, double to) async {
      final a = await tester.startGesture(center - Offset(from, 0), pointer: 1);
      final b = await tester.startGesture(center + Offset(from, 0), pointer: 2);
      for (int i = 1; i <= 8; i++) {
        final delta = Offset(from + (to - from) * i / 8, 0);
        await a.moveTo(center - delta);
        await b.moveTo(center + delta);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await a.up();
      await b.up();
      await tester.pumpAndSettle();
    }

    await pinch(95, 44);
    expect(find.text('Jan – Mar 2024'), findsOneWidget);
    center = tester.getCenter(find.text('19 Feb'));
    await pinch(44, 95);
    expect(find.text('February 2024'), findsOneWidget);
    center = tester.getCenter(find.text('16'));
    await pinch(40, 110);
    expect(find.text('No entries on this day.'), findsOneWidget);
  });
  testWidgets('Labels work at 200% without gestures or motion', (tester) async {
    await mount(tester, scale: 2, calm: true);
    for (final label in ['Weeks', 'Months', 'Years', 'Days']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('February 2024'), findsOneWidget);
  });
  testWidgets('the comb starts at the first entry and ends at this year', (tester) async {
    await mount(tester);
    IconButton button(String tip) => tester.widget<IconButton>(find.widgetWithIcon(IconButton, tip == 'Previous period' ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right));
    expect(button('Previous period').onPressed, isNull);
    expect(button('Next period').onPressed, isNull);
    await tester.tap(find.text('Years'));
    await tester.pumpAndSettle();
    // the heading and the single cell
    expect(find.text('2024'), findsNWidgets(2));
    expect(find.text('2020'), findsNothing);
    expect(find.text('2025'), findsNothing);
  });
}
