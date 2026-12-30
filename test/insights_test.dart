import 'package:beebetter/app/ports.dart';
import 'package:beebetter/design/comb.dart';
import 'package:beebetter/design/tokens.dart';
import 'package:beebetter/features/insights/findings.dart';
import 'package:beebetter/features/insights/insights.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

EntrySummary e(DateTime t, String? mood, [String body = 'two words']) =>
    EntrySummary(id: '$t', createdAt: t, title: '', body: body, chosenMood: mood);

List<String> words(Findings f, bool heavier) => [for (final w in f.wordsWith(heavier: heavier)) w.key];

void main() {
  final now = DateTime(2026, 12, 29, 20);
  test('too few entries shows nothing to conclude', () {
    final f = Findings([e(now, 'sad'), e(now, 'sad')], now);
    expect(f.enough, isFalse);
    expect(f.monthTakeaway, isNull);
  });

  test('a voice note link is not counted as words', () {
    expect(Findings([e(now, null, '![Voice note](voice/1.wav)\n\nwalked home')], now).words, 2);
  });

  test('counts the last week and names lighter mornings', () {
    final rows = [
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 28 - d, 21), 'anxious'),
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 28 - d, 8), 'calm'),
      e(DateTime(2026, 11, 1, 8), 'happy'),
    ];
    final f = Findings(rows, now);
    expect(f.weekDays, hasLength(4));
    expect(f.words, 16);
    expect(f.partTakeaway, 'Morning entries tend to be lighter than evening ones.');
    expect(f.month.last, isNull);
    expect(f.month[28], isNotNull);
    expect(f.monthTakeaway, startsWith('More heavy days than light ones'));
    final mixed = Findings([...rows, for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 10 + d, 9), 'happy')], now);
    expect(mixed.monthTakeaway, 'Mostly lighter days this month, with 4 heavier ones.');
    // three Sundays against two of the others is chance
    expect(f.weekdayTakeaway, isNull);
  });

  test('feelings are counted and what changed is named', () {
    final f = Findings([
      for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 28 - d, 21), 'calm', 'A walk with my sister'),
      e(DateTime(2026, 12, 20, 21), 'sad', 'x'),
      for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 13 - d, 21), 'anxious', 'The deadline at work'),
    ], now);
    expect([for (final m in f.feelings(Span.month)) (m.key, m.value.length)].take(3), unorderedEquals([('calm', 5), ('anxious', 5), ('sad', 1)]));
    expect(f.changed, 'The last two weeks felt lighter than the two before.');
    expect(words(f, false), containsAll(['walk', 'sister']));
    expect(words(f, true), containsAll(['deadline', 'work']));
    // small words and feelings say nothing about what an entry is about
    expect(words(f, false), isNot(contains('with')));
    expect(f.usualHour, 21);
  });

  test('nothing is claimed from thin or even history', () {
    final f = Findings([for (var d = 0; d < 6; d++) e(DateTime(2026, 12, 28 - d, 6 + d * 3), 'calm', 'garden')], now);
    expect(f.changed, isNull);
    expect(words(f, false), isEmpty);
    expect(f.usualHour, isNull);
  });

  test('an entry with several feelings counts for each of them', () {
    final f = Findings([e(now, 'joyful, trusting'), e(now, 'joyful')], now);
    expect({for (final m in f.feelings(Span.month)) m.key: m.value.length}, {'joyful': 2, 'trusting': 1});
  });

  test('a weekday is named only when it clearly stands out', () {
    final even = [for (var i = 0; i < 600; i++) e(DateTime(2026, 12, 29 - i, 9), null)];
    expect(Findings(even, now).weekdayTakeaway, isNull);
    // three entries on a first day, or many on one day, are not a habit
    expect(Findings([for (var h = 9; h < 12; h++) e(DateTime(2026, 12, 29, h), null)], now).weekdayTakeaway, isNull);
    expect(Findings([...even.take(20), for (var h = 0; h < 20; h++) e(DateTime(2026, 12, 23, h), null)], now).weekdayTakeaway, isNull);
    final weekends = [for (final x in even.take(100)) if (x.createdAt.weekday > 5 || x.createdAt.day == 1) x];
    expect(Findings(weekends, now).weekdayTakeaway, 'You write most on Saturdays and Sundays.');
  });

  test('a word is named only when chance would not explain it', () {
    // three light entries with a word, among twelve light ones and eight heavy
    final few = [for (var d = 0; d < 20; d++) e(DateTime(2026, 12, 28 - d), d < 12 ? 'calm' : 'sad', d < 3 ? 'train' : 'x')];
    expect(words(Findings(few, now), false), isEmpty);
    // one heavy entry in forty does not make its words heavy
    final one = [for (var d = 0; d < 40; d++) e(DateTime(2026, 12, 28 - d), d == 0 ? 'sad' : 'calm', d < 3 ? 'train' : 'x')];
    expect(words(Findings(one, now), true), isEmpty);
    final clear = [for (var d = 0; d < 20; d++) e(DateTime(2026, 12, 28 - d), d < 12 ? 'calm' : 'sad', d < 10 ? 'train' : 'x')];
    expect(words(Findings(clear, now), false), ['train']);
  });

  test('one heavy entry more is not called a heavier stretch', () {
    final f = Findings([
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 28 - d), d < 2 ? 'sad' : 'calm'),
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 13 - d), d < 1 ? 'sad' : 'calm'),
    ], now);
    expect(f.changed, isNull);
  });

  test('the week is told in sentences', () {
    expect(Findings([e(DateTime(2026, 12, 1), 'sad')], now).weekStory, ['A quiet week. Your journal is here when you want it.']);
    final f = Findings([
      e(DateTime(2026, 12, 24, 9), 'calm', 'The garden was quiet'),
      e(DateTime(2026, 12, 26, 9), 'sad', 'Rain on the garden'),
      e(DateTime(2026, 12, 28, 9), 'calm', 'Tea'),
    ], now);
    expect(f.weekStory, [
      'You journaled on 3 of the last 7 days.',
      'That came to 9 words.',
      'Calm came up most.',
      'Saturday was heavy, and a lighter day came after it.',
      'On your mind: garden.',
    ]);
    expect(f.hardWeek, isFalse);
    final hard = Findings([for (var d = 0; d < 3; d++) e(DateTime(2026, 12, 28 - d), 'hopeless')], now);
    expect(hard.weekStory, contains('It has been a heavy week. Go gently.'));
    expect(hard.hardWeek, isTrue);
  });

  test('a week or month with crisis words is never called light', () {
    final rows = [for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 28 - d), 'calm', d == 1 ? 'I want to die' : 'tea')];
    final f = Findings([...rows, for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 13 - d), 'sad')], now);
    expect(f.weekStory.join(), isNot(contains('heavy')));
    expect(f.hardWeek, isTrue);
    expect(f.changed, isNull);
    expect(Findings(rows, now).monthTakeaway, isNull);
  });

  test('a heavy morning counts even when the evening was light', () {
    final f = Findings([
      for (var d = 0; d < 3; d++) ...[e(DateTime(2026, 12, 28 - d, 8), 'sad'), e(DateTime(2026, 12, 28 - d, 21), 'calm')],
    ], now);
    expect(f.weekStory.join(), isNot(contains('None of the days')));
    expect(f.monthTakeaway, 'Mostly lighter days this month.');
  });

  test('crisis words count as heavy whatever the mood says', () {
    final f = Findings([
      for (var d = 1; d < 11; d++) e(DateTime(2026, 12, d, 9), 'calm', d == 5 ? 'I want to die' : 'tea'),
      for (var d = 1; d < 11; d++) e(DateTime(2026, 10, d, 9), 'sad'),
    ], now);
    expect(f.monthsTakeaway(Span.half), 'October was the heaviest month.');
    expect(f.heavy[0], 11);
    final calm = Findings([for (var d = 1; d < 11; d++) e(DateTime(2026, 11, d), 'calm', d == 5 ? 'I want to die' : 'tea')], now);
    expect(calm.monthsTakeaway(Span.half), isNot(contains('None')));
    // a heavy day followed only by such an entry did not ease
    final after = [for (var i = 0; i < 5; i++) ...[e(DateTime(2026, 12, 20 - i * 7), 'sad'), e(DateTime(2026, 12, 22 - i * 7), 'calm', 'I want to die')]];
    expect(Findings(after, now).eased, isNull);
  });

  test('a month with few moods can still stop another from being named', () {
    final f = Findings([
      for (var d = 1; d < 5; d++) e(DateTime(2026, 11, d), 'sad'),
      for (var d = 1; d < 11; d++) e(DateTime(2026, 10, d), d < 9 ? 'sad' : 'calm'),
      for (var d = 1; d < 11; d++) e(DateTime(2026, 8, d), 'calm'),
    ], now);
    expect(f.monthsTakeaway(Span.half), 'August was the lightest month.');
  });

  test('web addresses and halves of short forms are not topics', () {
    final f = Findings([for (var d = 0; d < 2; d++) e(DateTime(2026, 12, 28 - d), 'calm', 'I couldn’t find https://youtube.com/abcd or www.example.org')], now);
    expect(f.weekStory.join(), isNot(contains('On your mind')));
  });

  test('months that tie are not named', () {
    List<EntrySummary> month(int m, int heavy) => [for (var d = 1; d < 11; d++) e(DateTime(2026, m, d), d <= heavy ? 'sad' : 'calm')];
    String? said(List<EntrySummary> rows) => Findings(rows, now).monthsTakeaway(Span.half);
    expect(said([...month(10, 8), ...month(9, 0), ...month(8, 0)]), 'October was the heaviest month.');
    expect(said([...month(10, 8), ...month(9, 8), ...month(8, 0)]), 'August was the lightest month.');
    expect(said([...month(10, 8), ...month(9, 8), ...month(8, 0), ...month(7, 0)]), '16 of the 40 moods you logged were heavy.');
  });

  test('months are counted by the calendar, a year back at most', () {
    final f = Findings([
      e(now, 'calm'),
      e(DateTime(2026, 7), 'sad'),
      e(DateTime(2026, 6, 30), 'sad'),
      e(DateTime(2026), 'sad'),
      e(DateTime(2025, 12, 31), 'sad'),
    ], now);
    expect(f.older, isTrue);
    expect([for (final (m, l) in f.months(Span.half)) (m.month, l.length)], [(7, 1), (8, 0), (9, 0), (10, 0), (11, 0), (12, 1)]);
    expect(f.months(Span.year).first.$1, DateTime(2026));
    expect(f.months(Span.year).fold(0, (n, m) => n + m.$2.length), 4);
    expect(f.feelings(Span.year).first.value, hasLength(3));
    expect(f.monthsTakeaway(Span.year), '3 of the 4 moods you logged were heavy.');
  });

  test('the heaviest and lightest month are named when they are clearly apart', () {
    final f = Findings([
      for (var d = 1; d < 13; d++) e(DateTime(2026, 10, d), d < 11 ? 'sad' : 'calm'),
      for (var d = 1; d < 13; d++) e(DateTime(2026, 8, d), d < 3 ? 'sad' : 'calm'),
    ], now);
    expect(f.monthsTakeaway(Span.half), 'October was the heaviest month, and August the lightest.');
  });

  test('heavy days that eased are counted only when that was usual', () {
    List<EntrySummary> pairs(String after) => [
      for (var i = 0; i < 5; i++) ...[e(DateTime(2026, 12, 20 - i * 7), 'sad'), e(DateTime(2026, 12, 22 - i * 7), after)],
    ];
    expect(Findings(pairs('calm'), now).eased, List.filled(5, true));
    expect(Findings(pairs('sad'), now).eased, isNull);
    expect(Findings(pairs('calm').take(4).toList(), now).eased, isNull);
  });

  test('a day to revisit is light, old enough and never one that sounds like a crisis', () {
    const long = 'We walked along the river until the street lights came on';
    expect(
      Findings([
        e(DateTime(2026, 12, 20), 'calm', long),
        e(DateTime(2026, 9, 1), 'sad', long),
        e(DateTime(2026, 9, 2), 'calm', 'I felt calm after I decided to end my life and told nobody'),
        e(DateTime(2026, 9, 3), 'calm', 'short'),
        e(DateTime(2026, 9, 4), 'calm', 'I decided I want to **die** and I feel at peace with it now'),
      ], now).revisit,
      isNull,
    );
    expect(Findings([e(DateTime(2026, 11, 24), 'calm', long)], now).revisit!.$2, '5 weeks ago');
    expect(Findings([e(DateTime(2026, 11, 24), 'calm', long), e(DateTime(2025, 12, 29), 'happy', long)], now).revisit!.$2, 'A year ago today');
  });

  test('words from an entry that sounds like a crisis are never shown back', () {
    final f = Findings([for (var d = 0; d < 9; d++) e(DateTime(2026, 12, 28 - d), d.isEven ? 'sad' : 'calm', d.isEven ? 'I want to die on the bridge' : 'tea')], now);
    expect(words(f, true), isEmpty);
    expect(f.weekStory.join(), isNot(contains('bridge')));
  });

  test('an entry dated ahead of the clock counts as today', () {
    final week = [for (var d = 0; d < 7; d++) e(DateTime(2026, 12, 29 - d, 9), 'calm'), e(DateTime(2026, 12, 30, 9), 'calm')];
    expect(Findings(week, now).weekStory.first, 'You journaled on every one of the last 7 days.');
    expect(Findings([e(now.add(const Duration(days: 3)), 'calm')], now).month.last, 'calm');
  });

  testWidgets('honey rises once, not again when a card is scrolled back to', (t) async {
    final rows = [for (var d = 0; d < 80; d++) e(DateTime(2026, 12, 29 - d, 9), d % 3 == 0 ? 'sad' : 'calm', 'A slow morning in the garden with my sister and tea')];
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Insights(rows: rows, now: now, open: (_, _) async => false))));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView), const Offset(0, 3000));
    await t.pump();
    final week = find.descendant(of: find.byType(HexCell).first, matching: find.byType(FractionallySizedBox));
    expect(t.widget<FractionallySizedBox>(week.first).heightFactor, 1);
  });

  testWidgets('honey waits while its page is out of sight and rises once it is seen', (t) async {
    Widget cell(bool seen) => MaterialApp(home: TickerMode(enabled: seen, child: const Center(child: SizedBox.square(dimension: 40, child: HexCell(layers: HexCell.honey)))));
    double height() => t.widget<FractionallySizedBox>(find.byType(FractionallySizedBox)).heightFactor!;
    await t.pumpWidget(cell(false));
    await t.pump(const Duration(seconds: 3));
    expect(height(), 0);
    await t.pumpWidget(cell(true));
    await t.pumpAndSettle();
    expect(height(), 1);
  });

  test('reading ahead changes nothing that is found', () async {
    List<EntrySummary> rows() => [for (var d = 0; d < 20; d++) e(DateTime(2026, 12, 29 - d, 9), d.isEven ? 'sad' : 'calm', d == 3 ? 'I want to **die**' : 'The *garden* with [tea](https://a.b) number $d')];
    final ahead = rows();
    await readAhead(ahead);
    final (a, b) = (Findings(ahead, now), Findings(rows(), now));
    expect([a.weekStory, a.words, a.topics.keys, a.season, a.revisit?.$1.id], [b.weekStory, b.words, b.topics.keys, b.season, b.revisit?.$1.id]);
  });

  testWidgets('a cell opens with a keyboard', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Insights(rows: [for (var d = 0; d < 9; d++) e(DateTime(2026, 12, 29 - d, 9), 'calm')], now: now, open: (_, _) async => false))));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('Monday'), findsOneWidget);
  });

  testWidgets('a day, a month, a feeling and a word all open their entries', (t) async {
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 1080 / 412;
    addTearDown(t.view.reset);
    final rows = [for (var d = 0; d < 80; d++) e(DateTime(2026, 12, 29 - d, 9), d % 3 == 0 ? 'sad' : 'calm', d % 3 == 0 ? 'deadline' : 'A slow morning in the garden with my sister and tea')];
    await t.pumpWidget(MaterialApp(
      theme: BeeTheme.theme(Brightness.light),
      home: Scaffold(body: Insights(rows: rows, now: now, open: (_, _) async => false)),
    ));
    await t.pumpAndSettle();
    Future<void> opens(Finder what, String heading, int? count) async {
      await t.tap(what);
      await t.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
      expect(find.byType(ListTile), count == null ? findsWidgets : findsNWidgets(count));
      await t.pageBack();
      await t.pumpAndSettle();
    }

    await opens(find.bySemanticsLabel('December 28, calm'), 'Monday', 1);
    await opens(find.bySemanticsLabel('calm, 20 times'), 'Feeling calm', 20);
    await opens(find.textContaining('garden  5'), 'Garden', null);
    await t.tap(find.text('6 months'));
    await t.pumpAndSettle();
    expect(find.text('Mood, Last 6 months'.toUpperCase()), findsOneWidget);
    await opens(find.bySemanticsLabel('November 2026, 30 entries'), 'November', 30);
    expect(find.byType(HexCell), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
