import 'package:beebetter/design/entry_route.dart';
import 'package:beebetter/design/motion.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const target = Key('entry');
  const handle = Key('handle');

  Future<void> open(WidgetTester tester, {bool reduced = false}) async {
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xff000000),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        onGenerateRoute: (_) => PageRouteBuilder<void>(
          pageBuilder: (context, _, _) => Align(
            alignment: Alignment.topLeft,
            child: Builder(
              builder: (source) => GestureDetector(
                onTap: () => Navigator.of(source).push(
                  EntryRoute<void>(
                    source: source,
                    builder: (_) => const ColoredBox(
                      key: target,
                      color: Color(0xfffafafa),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: EntryHandle(child: Text('Title', key: handle)),
                      ),
                    ),
                  ),
                ),
                child: const SizedBox(
                  width: 240,
                  height: 96,
                  child: Text('Card'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Card'));
    await tester.pump();
  }

  testWidgets(
    'A short drag follows the finger and can reverse while settling',
    (tester) async {
      await open(tester);
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(const Offset(160, 22));
      await drag.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(target)).dy, closeTo(40, .5));
      await drag.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 35));
      final y = tester.getTopLeft(find.byKey(target)).dy;
      expect(y, inExclusiveRange(0, 40));
      final second = await tester.startGesture(Offset(160, y + 22));
      await second.moveBy(const Offset(0, 120));
      await tester.pump();
      await second.up();
      await tester.pumpAndSettle();
      expect(find.byKey(target), findsNothing);
    },
  );

  testWidgets('Reduced motion fades in place for 150 ms', (tester) async {
    await open(tester, reduced: true);
    await tester.pump(Motion.fadeIn ~/ 2);
    final entry = find.byKey(target);
    expect(tester.getTopLeft(entry), Offset.zero);
    final route = ModalRoute.of(tester.element(entry))!;
    expect(route.animation!.value, inExclusiveRange(0, 1));
    await tester.pump(Motion.fadeIn ~/ 2);
    expect(route.animation!.value, 1);
    expect(tester.getTopLeft(entry), Offset.zero);
  });
}
