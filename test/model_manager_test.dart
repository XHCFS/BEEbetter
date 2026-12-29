import 'package:beebetter/journal/model_manager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'A model download requires explicit confirmation, including on retry',
    (tester) async {
      int calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ModelManager(
            options: [
              TranscriptionOption(
                name: 'Small',
                size: '48 MB',
                installed: false,
                download: () async {
                  calls++;
                  if (calls == 1) throw StateError('Offline');
                },
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(downloadNotice), findsOneWidget);
      expect(calls, 0);
      Future<void> choose(String action) async {
        await tester.tap(find.text('Download model'));
        await tester.pumpAndSettle();
        expect(find.text('Download Small (48 MB)?'), findsOneWidget);
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();
      }

      await choose('Cancel');
      expect(calls, 0);
      await choose('Download');
      expect(calls, 1);
      await choose('Cancel');
      expect(calls, 1);
      await choose('Download');
      expect(calls, 2);
      expect(find.text('Installed'), findsOneWidget);
    },
  );
}
