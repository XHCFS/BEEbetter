import 'dart:io';

import 'package:beebetter/app/ports.dart';
import 'package:beebetter/features/browser/browser.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a voice-only entry plays right in the list', (t) async {
    final root = Directory.systemTemp.createTempSync('bee-voice-entry');
    addTearDown(() => root.deleteSync(recursive: true));
    final wav = File('${root.path}/1.wav')..writeAsBytesSync(List.filled(44 + 32000, 0));
    final now = DateTime(2026, 12, 30, 9);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Browser(
          today: now,
          entries: [
            EntrySummary(id: 'v', createdAt: now, title: '', body: '![Voice note](voice/1.wav)\n\nwalked home', type: 'Voice'),
            EntrySummary(id: 't', createdAt: now, title: 'Typed', body: 'words'),
          ],
          open: (_, _) async => false,
          voices: (id) async => id == 'v' ? [wav] : [],
        ),
      ),
    ));
    await t.tap(find.text('List'));
    await t.pumpAndSettle();
    expect(find.text('Voice note'), findsOneWidget);
    expect(find.textContaining('walked home'), findsOneWidget);
    expect(find.byTooltip('Play voice note'), findsOneWidget);
  });
}
