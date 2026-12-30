import 'package:beebetter/app/preview.dart';
import 'package:beebetter/features/capture/writing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('list and bold buttons change only the lines they should', (t) async {
    await t.pumpWidget(MaterialApp(home: Writing(store: PreviewStore())));
    await t.pump(const Duration(milliseconds: 500));
    final body = find.byType(TextField).last;
    await t.enterText(body, '\nfirst\nsecond');
    TextField field() => t.widget<TextField>(body);
    // the cursor on the empty first line
    field().controller!.selection = const TextSelection.collapsed(offset: 0);
    await t.tap(find.byTooltip('List'));
    await t.pump();
    expect(field().controller!.text, '- \nfirst\nsecond');
    field().controller!.selection = const TextSelection.collapsed(offset: 4);
    await t.tap(find.byTooltip('List'));
    await t.pump();
    expect(field().controller!.text, '- \n- first\nsecond');
    await t.tap(find.byTooltip('List'));
    await t.pump();
    expect(field().controller!.text, '- \nfirst\nsecond');
    field().controller!.selection = const TextSelection(baseOffset: 9, extentOffset: 15);
    await t.tap(find.byTooltip('Bold'));
    await t.pump();
    expect(field().controller!.text, '- \nfirst\n**second**');
    await t.pump(const Duration(seconds: 1));
  });
  test('the words of a voice note go right under it', () {
    expect(afterLink('a\n\n![Voice note](voice/1.wav)\n\nb', '![Voice note](voice/1.wav)', 'hello'),
        'a\n\n![Voice note](voice/1.wav)\n\nhello\n\nb');
    expect(afterLink('', '![Voice note](voice/1.wav)', 'hello'), 'hello');
  });
}
