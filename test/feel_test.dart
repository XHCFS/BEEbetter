import 'package:beebetter/design/bee.dart';
import 'package:beebetter/design/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<BuildContext> open(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(MaterialApp(theme: BeeTheme.theme(Brightness.light), home: Scaffold(body: ListView(children: [child]))));
    await tester.pumpAndSettle();
    return tester.element(find.byType(ListView));
  }

  testWidgets('A quick tap on a row lights it up at once and lets it fade', (tester) async {
    final context = await open(tester, ListTile(title: const Text('Row'), onTap: () {}));
    final page = find.descendant(of: find.byType(Scaffold), matching: find.byType(Material)).first;
    final color = Theme.of(context).splashColor;
    await tester.tap(find.text('Row'));
    await tester.pump();
    expect(tester.renderObject(page), paints..circle(color: color));
    await tester.pumpAndSettle();
    expect(tester.renderObject(page), isNot(paints..circle()));
  });

  testWidgets('A bee hovers once and rests when something opens over it', (tester) async {
    final context = await open(tester, const Bee('streak'));
    showModalBottomSheet<void>(context: context, builder: (_) => const SizedBox(height: 200));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.binding.transientCallbackCount, 0);
  });
}
