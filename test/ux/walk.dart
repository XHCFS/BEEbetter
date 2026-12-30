// Walks the real app (files on disk, real guide) like a first-time user on a phone-sized screen.
// Run: flutter test test/ux/walk.dart   (1080 x 1920 screenshots land in test/ux/shots/)
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:beebetter/app/local.dart';
import 'package:beebetter/app/ports.dart';
import 'package:beebetter/design/tokens.dart';
import 'package:beebetter/features/insights/insights.dart';
import 'package:beebetter/main.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final frame = GlobalKey();
var step = 0;

Future<void> fonts() async {
  Future<void> load(String family, List<Future<ByteData>> files) async {
    final loader = FontLoader(family);
    files.forEach(loader.addFont);
    await loader.load();
  }

  final cache = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> file(String path) => File(path).readAsBytes().then((b) => ByteData.view(b.buffer));
  await load('Noto Sans', [for (final w in ['Regular', 'Medium', 'Bold']) rootBundle.load('assets/fonts/NotoSans-$w.ttf')]);
  await load('Inter', [for (final w in [400, 500, 600, 700]) rootBundle.load('assets/fonts/Inter-$w.ttf')]);
  await load('packages/cupertino_icons/CupertinoIcons', [rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')]);
  await load('MaterialIcons', [file('$cache/MaterialIcons-Regular.otf')]);
}

void main() {
  setUpAll(fonts);

  Future<void> settle(WidgetTester t, {int rounds = 40}) async {
    for (var i = 0; i < rounds; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> shot(WidgetTester t, String name) async {
    step++;
    final view = t.renderObject<RenderRepaintBoundary>(find.byKey(frame));
    await t.runAsync(() async {
      final image = await view.toImage(pixelRatio: t.view.devicePixelRatio);
      final png = await image.toByteData(format: ImageByteFormat.png);
      File('test/ux/shots/${step.toString().padLeft(2, '0')}-$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<void> start(WidgetTester t, {ThemeMode mode = ThemeMode.light, double text = 1}) async {
    t.view.physicalSize = const Size(1080, 1920);
    t.view.devicePixelRatio = 1080 / 412;
    t.platformDispatcher.platformBrightnessTestValue = mode == ThemeMode.dark ? Brightness.dark : Brightness.light;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final root = (await t.runAsync(() => Directory.systemTemp.createTemp('bee-walk')))!;
    addTearDown(() => root.delete(recursive: true));
    final ports = (await t.runAsync(() => LocalPorts.open(root)))!;
    await t.pumpWidget(RepaintBoundary(
      key: frame,
      child: ProviderScope(overrides: [portsProvider.overrideWithValue(ports)], child: const BeeBetter()),
    ));
    await settle(t);
  }

  Future<void> act(WidgetTester t, String name, Future<void> Function() action) async {
    try {
      await action();
      await settle(t);
      await shot(t, name);
    } catch (e) {
      // ignore: avoid_print
      print('STEP $name FAILED: ${e.toString().split('\n').first}');
    }
  }

  Future<void> tap(WidgetTester t, String label) async {
    final target = find.text(label).first;
    await t.ensureVisible(target);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(target);
  }

  testWidgets('first-time user, guided', (t) async {
    await start(t);
    await shot(t, 'setup-1');
    await act(t, 'setup-name', () => t.enterText(find.byType(TextField).first, 'Me'));
    await act(t, 'setup-2', () => tap(t, 'Continue'));
    await act(t, 'setup-goals', () => tap(t, 'Get through something hard'));
    await act(t, 'setup-3', () => tap(t, 'Continue'));
    for (final (i, answer) in ['Most of the time', 'More than half of the time', 'Less than half of the time', 'Some of the time', 'Most of the time'].indexed) {
      await act(t, 'who5-${i + 1}', () async {
        await tap(t, answer);
        await settle(t);
        await tap(t, 'Continue');
      });
    }
    await act(t, 'setup-time', () async {
      await tap(t, '5');
      await settle(t);
      await tap(t, 'Evening');
    });
    await act(t, 'today', () async {
      await tap(t, 'Open journal');
      await settle(t, rounds: 200);
    });
    await act(t, 'reflect', () => tap(t, 'Reflect'));
    await act(t, 'typed', () => t.enterText(find.byType(TextField).last,
        'Long day. The meeting went badly and I kept replaying it on the walk home. Dinner with Omar helped.'));
    await act(t, 'done', () => tap(t, 'Done'));
    await act(t, 'journal', () => tap(t, 'Journal'));
    await act(t, 'timeline', () => tap(t, 'List'));
    await act(t, 'insights', () => tap(t, 'Insights'));
    await act(t, 'settings', () => t.tap(find.byTooltip('Settings')));
  });

  testWidgets('dark mode at 200% text, skipping questions', (t) async {
    await start(t, mode: ThemeMode.dark, text: 2);
    await shot(t, 'dark-setup');
    await act(t, 'dark-today', () async {
      await tap(t, 'Skip questions');
    });
  });

  testWidgets('insights after a month of entries', (t) async {
    t.view.physicalSize = const Size(1080, 4000);
    t.view.devicePixelRatio = 1080 / 412;
    addTearDown(t.view.reset);
    final now = DateTime(2026, 12, 29, 20);
    const moods = ['calm', 'happy', 'anxious', 'sad', 'calm', 'happy', 'neutral'];
    final rows = [
      for (var d = 0; d < 28; d++)
        if (d % 3 != 1)
          EntrySummary(
            id: '$d',
            createdAt: DateTime(2026, 12, 29 - d, d.isEven ? 21 : 8),
            title: '',
            body: d.isEven && d % 4 == 0 ? 'The deadline at work kept me awake' : 'A walk in the garden with my sister',
            chosenMood: d.isEven && d % 4 == 0 ? 'anxious' : moods[d % 7],
          ),
    ];
    for (final look in Brightness.values) {
      await t.pumpWidget(RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: BeeTheme.theme(look),
          home: Scaffold(
            body: SafeArea(
              child: Insights(rows: rows, now: now, open: (_, _) async => false, reminder: 8 * 60, remindAt: (_) {}, fit: (
                depth: 4,
                deeperIn: 3,
                gentle: false,
                answered: const {'Gratitude journaling': 9, 'Values clarification': 5, 'Self-compassion writing': 4},
                favourite: 'Gratitude journaling',
                resting: const {'Thought record'},
              )),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      await shot(t, 'insights-month-${look.name}');
    }
  });
}

