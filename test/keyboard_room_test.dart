import 'package:beebetter/design/keyboard_room.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a page makes room for the keyboard only while typing', (t) async {
    t.view.viewInsets = const FakeViewPadding(bottom: 600);
    addTearDown(t.view.reset);
    final typing = FocusNode();
    addTearDown(typing.dispose);
    await t.pumpWidget(MaterialApp(
      builder: (_, child) => KeyboardRoom(child: child!),
      home: Scaffold(
        body: Column(children: [TextField(focusNode: typing), const Expanded(child: SizedBox.expand(key: Key('rest')))]),
      ),
    ));
    double bottom() => t.getBottomLeft(find.byKey(const Key('rest'))).dy;
    final full = bottom();
    expect(full, t.view.physicalSize.height / t.view.devicePixelRatio);
    typing.requestFocus();
    await t.pump();
    await t.pump();
    expect(bottom(), full - 600 / t.view.devicePixelRatio);
    // the keyboard is still sliding away here
    typing.unfocus();
    await t.pump();
    await t.pump();
    expect(bottom(), full);
  });
}
