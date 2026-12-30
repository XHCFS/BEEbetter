import 'package:beebetter/app/ports.dart';
import 'package:beebetter/features/insights/insights.dart';
import 'package:flutter_test/flutter_test.dart';

EntrySummary e(DateTime t, String? mood, [String body = 'two words']) =>
    EntrySummary(id: '$t', createdAt: t, title: '', body: body, chosenMood: mood);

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

  test('counts the last week and names heavy evenings', () {
    final rows = [
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 28 - d, 21), 'anxious'),
      for (var d = 0; d < 4; d++) e(DateTime(2026, 12, 28 - d, 8), 'calm'),
      e(DateTime(2026, 11, 1, 8), 'happy'),
    ];
    final f = Findings(rows, now);
    expect(f.week, 8);
    expect(f.weekDays, hasLength(4));
    expect(f.words, 16);
    expect(f.partTakeaway, 'Evening entries tend to be heavier than morning ones.');
    expect(f.month.last, isNull);
    expect(f.month[28], isNotNull);
    expect(f.monthTakeaway, startsWith('More heavy days than light ones'));
    final mixed = Findings([...rows, for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 10 + d, 9), 'happy')], now);
    expect(mixed.monthTakeaway, 'Mostly lighter days this month, with 4 heavier ones.');
    expect(f.weekdayTakeaway, 'You write most on Sundays.');
    expect(Findings([for (var i = 0; i < 6; i++) e(DateTime(2026, 12, 21 + i, 9), null)], now).weekdayTakeaway, 'You write across the whole week.');
  });

  test('feelings are counted and what changed is named', () {
    final f = Findings([
      for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 28 - d, 21), 'calm', 'A walk with my sister'),
      e(DateTime(2026, 12, 20, 21), 'sad', 'x'),
      for (var d = 0; d < 5; d++) e(DateTime(2026, 12, 13 - d, 21), 'anxious', 'The deadline at work'),
    ], now);
    expect([for (final m in f.feelings) (m.key, m.value.length)].take(3), unorderedEquals([('calm', 5), ('anxious', 5), ('sad', 1)]));
    expect(f.changed, 'The last two weeks felt lighter than the two before.');
    expect(f.wordsWith(heavier: false), containsAll(['walk', 'sister']));
    expect(f.wordsWith(heavier: true), containsAll(['deadline', 'work']));
    // small words and feelings say nothing about what an entry is about
    expect(f.wordsWith(heavier: false), isNot(contains('with')));
    expect(f.usualHour, 21);
  });

  test('nothing is claimed from thin or even history', () {
    final f = Findings([for (var d = 0; d < 6; d++) e(DateTime(2026, 12, 28 - d, 6 + d * 3), 'calm', 'garden')], now);
    expect(f.changed, isNull);
    expect(f.wordsWith(heavier: false), isEmpty);
    expect(f.usualHour, isNull);
  });

  test('an entry with several feelings counts for each of them', () {
    final f = Findings([e(now, 'joyful, trusting'), e(now, 'joyful')], now);
    expect({for (final m in f.feelings) m.key: m.value.length}, {'joyful': 2, 'trusting': 1});
  });
}
