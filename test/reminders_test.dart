import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/reminders.dart';
import 'package:flutter_test/flutter_test.dart';

EntrySummary at(DateTime t) => EntrySummary(id: '$t', createdAt: t, title: '', body: '');

void main() {
  const on = JournalSettings('Me', reminder: 9 * 60, evening: 20 * 60, habits: {Habit.reminders, Habit.journal, Habit.daily});
  final now = DateTime(2026, 12, 29, 12);

  test('a week ahead, skipping today once written and times already past', () {
    final r = plan([((id: 'a', settings: on), [at(DateTime(2026, 12, 29, 8))])], now);
    expect(r.first.at, DateTime(2026, 12, 30, 9));
    expect(r, hasLength(12));
    expect(r.map((x) => x.id).toSet(), hasLength(12));
    final fresh = plan([((id: 'a', settings: on), <EntrySummary>[])], now);
    expect(fresh.first.at, DateTime(2026, 12, 29, 20));
    expect(fresh, hasLength(13));
  });

  test('plain journals and switched-off reminders stay quiet', () {
    expect(plan([((id: 'a', settings: const JournalSettings('P', plain: true, habits: {Habit.reminders})), <EntrySummary>[])], now), isEmpty);
    expect(plan([((id: 'a', settings: const JournalSettings('Q')), <EntrySummary>[])], now), isEmpty);
  });

  test('the wording follows the streak and eases off after a gap', () {
    String body(List<DateTime> days) => plan([((id: 'a', settings: on), [for (final d in days) at(d)])], now).first.body;
    expect(body([DateTime(2026, 12, 27, 9), DateTime(2026, 12, 28, 9)]), 'One sentence keeps your 2-day streak going.');
    expect(body([DateTime(2026, 12, 20, 9)]), 'No pressure. A few words whenever you’re ready.');
    expect(body([]), 'Today’s prompts are ready when you are.');
  });
}
