import 'package:beebetter/app/ports.dart';
import 'package:beebetter/habit/streaks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DateTime day(int n) => DateTime(2026, 1, n);
  List<DateTime> run(int n) => List.generate(n, (i) => day(i + 1));
  test('Earn a freeze weekly, hold two and leave today open', () {
    expect(streak(run(6), day(8)).days, 0);
    expect(streak(run(7), day(9)), (days: 7, freezes: 0, returning: true));
    expect(streak(run(21), day(22)).freezes, 2);
    expect(streak([...run(21), day(24), day(24)], day(24)).days, 22);
    expect(streak(run(21), day(25)).days, 0);
  });
  test('Only distinct steps of the same daily set count', () {
    EntrySummary row(int slot, String id, int d) => EntrySummary(
      id: '$slot',
      createdAt: day(d),
      title: '',
      body: 'x',
      step: (slot: slot, total: 2, setId: id),
    );
    final rows = [
      row(0, 'a', 1),
      row(0, 'a', 1),
      row(1, 'b', 1),
      row(1, 'a', 2),
    ];
    expect(completedDays(rows), isEmpty);
    expect(completedDays([...rows, row(1, 'a', 1)]), [day(1)]);
  });
}
