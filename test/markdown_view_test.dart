import 'dart:io';

import 'package:beebetter/features/capture/markdown_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('renders feelings, cards, tables and links between entries', (t) async {
    final opened = <String>[];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: EntryMarkdown(
            text: '# Lake\n\nFelt :calm 6: by the water, like [[Monday walk]].\n\n'
                '> [!gratitude]\n> my **sister**\n\n| when | what |\n|---|---|\n| 9am | swim |\n\n- [x] walked',
            openEntry: opened.add,
          ),
        ),
      ),
    ));
    expect(find.text('Lake'), findsOneWidget);
    expect(find.textContaining('calm'), findsWidgets);
    expect(find.text('GRATEFUL FOR'), findsOneWidget);
    expect(find.textContaining('sister'), findsOneWidget);
    expect(find.text('swim'), findsOneWidget);
    expect(find.textContaining(':calm'), findsNothing);
    await t.tapOnText(find.textRange.ofSubstring('Monday walk'));
    expect(opened, ['Monday walk']);
  });

  testWidgets('pictures load only from the entry folder', (t) async {
    final root = Directory.systemTemp.createTempSync('bee-md');
    addTearDown(() => root.deleteSync(recursive: true));
    final folder = Directory('${root.path}/entry')..createSync();
    File('${root.path}/secret.png').writeAsBytesSync([1]);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: EntryMarkdown(
            text: '![](https://tracker.example/pixel.png)\n\n![](../secret.png)',
            folder: folder,
          ),
        ),
      ),
    ));
    expect(find.text('Online files are not loaded'), findsOneWidget);
    expect(find.text('Picture not found'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
  testWidgets('voice notes play inline from the entry folder only', (t) async {
    final root = Directory.systemTemp.createTempSync('bee-voice');
    addTearDown(() => root.deleteSync(recursive: true));
    final folder = Directory('${root.path}/entry')..createSync();
    Directory('${folder.path}/voice').createSync();
    for (final n in ['1', '2']) {
      File('${folder.path}/voice/$n.wav').writeAsBytesSync(List.filled(44 + 32000, 0));
    }
    File('${root.path}/other.wav').writeAsBytesSync([1]);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: EntryMarkdown(
            folder: folder,
            text: 'Morning\n\n![Voice note](voice/1.wav)\n\nfirst words\n\n![Voice note](voice/2.wav)\n\n![Voice note](../other.wav)',
          ),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Play voice note'), findsNWidgets(2));
    expect(find.text('first words'), findsOneWidget);
    expect(find.text('Voice note not found'), findsOneWidget);
  });
}
