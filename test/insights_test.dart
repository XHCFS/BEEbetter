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
}
