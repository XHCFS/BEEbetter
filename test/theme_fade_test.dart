import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/design/appearance.dart';
import 'package:beebetter/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a new theme fades in under a picture of the old one', (t) async {
    final ports = Preview();
    addTearDown(ports.dispose);
    final scope = ProviderContainer(overrides: [portsProvider.overrideWithValue(ports)]);
    addTearDown(scope.dispose);
    await t.pumpWidget(UncontrolledProviderScope(container: scope, child: const BeeBetter()));
    await t.pumpAndSettle();
    Finder old() => find.descendant(of: find.byType(FadeTransition), matching: find.byWidgetPredicate((w) => w is RawImage && w.fit == BoxFit.fill));
    expect(old(), findsNothing);
    scope.read(appearanceProvider.notifier).select(ThemeMode.dark);
    await t.pump();
    expect(old(), findsOneWidget);
    expect(Theme.of(t.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
    // a second change halfway replaces the first
    await t.pump(const Duration(milliseconds: 100));
    scope.read(appearanceProvider.notifier).select(ThemeMode.light);
    await t.pumpAndSettle();
    expect(old(), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
