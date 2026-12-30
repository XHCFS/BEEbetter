import 'dart:async';
import 'dart:io';

import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/features/capture/recorder.dart';
import 'package:beebetter/features/capture/voice_entry.dart';
import 'package:beebetter/features/capture/writing.dart';
import 'package:beebetter/features/insights/insights.dart';
import 'package:beebetter/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class SlowStore extends PreviewStore {
  @override
  Future<List<File>> voicesOf(EntryId id) => Future.delayed(const Duration(milliseconds: 50), () => const []);
}

class FakePorts extends Preview {
  PreviewStore? slow;
  @override
  PreviewStore store(String journal) => slow ?? super.store(journal);
  bool allow = false;
  final calls = <String>[];
  Future<void>? hold;
  @override
  Future<DailySet> today(String journal) async {
    await hold;
    return super.today(journal);
  }

  @override
  Future<bool> authenticate() async => allow;
  @override
  Future<Routine> plan(String journal, Examination answers) {
    calls.add(journal);
    return super.plan(journal, answers);
  }
}

void main() {
  late FakePorts ports;
  setUp(() {
    ports = FakePorts();
  });
  tearDown(() => ports.dispose());
  Future<void> start(WidgetTester t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 900);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      ProviderScope(
        overrides: [portsProvider.overrideWithValue(ports)],
        child: const BeeBetter(),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    // long pages build lazily, so scroll until the label exists
    if (find.text(label).evaluate().isEmpty) {
      await t.scrollUntilVisible(find.text(label), 300, scrollable: find.byType(Scrollable).first);
    }
    final target = find.text(label).first;
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> stop(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  testWidgets(
    'Guided setup passes five ordered answers and preferences to the planner',
    (t) async {
      await start(t);
      await t.enterText(find.byType(TextField).first, 'Self');
      await tap(t, 'Continue');
      await tap(t, 'Feel calmer');
      await tap(t, 'Continue');
      for (final answer in [
        'Most of the time',
        'All of the time',
        'At no time',
        'Some of the time',
        'More than half of the time',
      ]) {
        await tap(t, answer);
        // answering moves on by itself
        await t.pump(const Duration(milliseconds: 300));
        await t.pumpAndSettle();
      }
      await tap(t, '15');
      await tap(t, 'Evening');
      await tap(t, 'Speaking');
      await tap(t, 'Open journal');
      final j = (await ports.watch().first).single;
      expect(ports.calls, [j.id]);
      expect(j.settings.answers.baseline, [4, 5, 0, 1, 3]);
      expect(j.settings.answers.wellBeing, 52);
      expect(j.settings.answers.goals, {Goal.calm});
      expect(j.settings.answers.time, 'Evening');
      expect(j.settings.answers.mode, 'Speaking');
      expect(find.textContaining('15-minute'), findsOneWidget);
      await t.tap(find.byTooltip('Another prompt'));
      await t.pumpAndSettle();
      await tap(t, 'Write');
      await t.enterText(find.byType(TextField).last, 'Morning walk');
      await tap(t, 'Done');
      expect(find.textContaining('2 OF 5'), findsOneWidget);
      await stop(t);
    },
  );
  testWidgets('Skip, write and switch to an independent plain journal', (
    t,
  ) async {
    await start(t);
    await tap(t, 'Skip questions');
    await tap(t, 'Write freely');
    await t.enterText(find.byType(TextField).first, 'Private title');
    await t.enterText(find.byType(TextField).last, 'A thought');
    await tap(t, 'Done');
    await tap(t, 'My journal');
    await tap(t, 'New journal');
    await t.enterText(find.byType(TextField).first, 'Work');
    await tap(t, 'Just write, no prompts or streaks');
    expect(find.text('Write'), findsNothing);
    expect(ports.calls, hasLength(1));
    await tap(t, 'Journal');
    await tap(t, 'List');
    expect(find.text('Private title'), findsNothing);
    await tap(t, 'Work');
    await tap(t, 'My journal');
    await tap(t, 'Journal');
    await tap(t, 'List');
    await tap(t, 'Private title');
    expect(find.text('A thought'), findsOneWidget);
    await stop(t);
  });
  testWidgets('Locked journal gates the route stack on launch and resume', (
    t,
  ) async {
    await ports.create(const JournalSettings('Locked', locked: true));
    await start(t);
    await tap(t, 'Unlock');
    expect(find.text('Write'), findsNothing);
    ports.allow = true;
    await tap(t, 'Unlock');
    await tap(t, 'Write freely');
    await t.enterText(find.byType(TextField).last, 'Hidden');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(find.text('Hidden'), findsNothing);
    await tap(t, 'Unlock');
    expect(find.text('Hidden'), findsOneWidget);
    await stop(t);
  });

  testWidgets('A skipped prompt stays replaced after switching tabs', (
    t,
  ) async {
    final id = await ports.create(const JournalSettings('Routine'));
    await start(t);
    final original = await ports.today(id);
    await t.tap(find.byTooltip('Another prompt'));
    await t.pumpAndSettle();
    final changed = await ports.today(id);
    expect(changed.first.id, isNot(original.first.id));
    expect(changed.last, original.last);
    await tap(t, 'Journal');
    await tap(t, 'Today');
    expect(find.text(changed.first.content), findsOneWidget);
    await stop(t);
  });

  testWidgets('Honeycomb list and search open the same reflection', (
    t,
  ) async {
    final id = await ports.create(
      const JournalSettings('Archive', plain: true),
    );
    await ports.store(id).save((
      id: null,
      title: 'At the lake',
      body: 'Still water',
      prompt: null,
      step: null,
    ));
    await start(t);
    await tap(t, 'Journal');
    await tap(t, DateTime.now().day.toString());
    await tap(t, 'At the lake');
    expect(find.text('Still water'), findsOneWidget);
    await tap(t, 'Done');
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await tap(t, 'List');
    await tap(t, 'At the lake');
    // a written entry opens for reading
    await t.tap(find.byTooltip('Edit'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Autumn water');
    await tap(t, 'Done');
    await t.tap(find.byTooltip('Search journal'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'autumn');
    await t.pumpAndSettle();
    await tap(t, 'At the lake');
    expect(find.text('Autumn water'), findsOneWidget);
    await stop(t);
  });
  testWidgets('Plain mode suspends habits and restores individual choices', (
    t,
  ) async {
    await ports.create(const JournalSettings('Notes'));
    await start(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'streak');
    await t.pumpAndSettle();
    await tap(t, 'Journal streak');
    await t.enterText(find.byType(TextField), 'plain');
    await t.pumpAndSettle();
    await tap(t, 'Plain journal mode');
    final settings = (await ports.watch().first).single.settings;
    expect(Habit.values.any(settings.enabled), false);
    await tap(t, 'Plain journal mode');
    final after = (await ports.watch().first).single.settings;
    expect(after.enabled(Habit.prompts), true);
    expect(after.enabled(Habit.journal), false);
    await stop(t);
  });
  testWidgets('Create, review and activate a pack for only one journal', (
    t,
  ) async {
    final id = await ports.create(const JournalSettings('Notes'));
    final other = await ports.create(const JournalSettings('Separate'));
    await start(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await tap(t, 'Prompt packs');
    await tap(t, 'New pack');
    await t.enterText(find.byType(TextFormField).first, 'Slow down');
    await t.enterText(find.byType(TextFormField).last, 'What can wait?');
    await tap(t, 'Review pack');
    expect((await ports.packs().first).length, Goal.values.length);
    await tap(t, 'Save pack');
    await tap(t, 'Slow down');
    await tap(t, 'Use in this journal');
    expect((await ports.today(id)).first.content, 'What can wait?');
    expect((await ports.today(other)).first.content, isNot('What can wait?'));
    await stop(t);
  });
  testWidgets('Complete a short daily set and count both streaks', (t) async {
    await ports.create(
      const JournalSettings('Short', answers: Examination(minutes: 1)),
    );
    await start(t);
    await tap(t, 'Write');
    await t.enterText(find.byType(TextField).last, 'A little sun');
    await tap(t, 'Done');
    expect(find.text('Today’s set is complete'), findsOneWidget);
    expect(find.text('Set streak'), findsOneWidget);
    expect(find.text('Day streak'), findsOneWidget);
    expect(find.text('1'), findsNWidgets(2));
    await stop(t);
  });

  testWidgets('A prompt answered by voice stays a voice note and still counts', (t) async {
    final id = await ports.create(const JournalSettings('Mine', answers: Examination(minutes: 15)));
    final take = File('${Directory.systemTemp.createTempSync('bee-take').path}/take.wav')..writeAsBytesSync(List.filled(44 + 32000, 0));
    addTearDown(() => take.parent.deleteSync(recursive: true));
    // stands in for a finished recording
    Future<void> record() async {
      Navigator.of(t.element(find.byType(VoiceRecorder))).pop(take);
      await t.pumpAndSettle();
    }

    Future<List<EntrySummary>> entries() => ports.store(id).watch((text: '')).first;
    await start(t);
    final prompts = await ports.today(id);
    await tap(t, 'Speak');
    expect(find.descendant(of: find.byType(VoiceRecorder), matching: find.text(prompts[0].content)), findsOneWidget);
    await record();
    var all = await entries();
    expect([all.single.type, all.single.prompt, all.single.step], ['Voice', prompts[0].content, prompts[0].step]);
    expect(find.textContaining('2 OF'), findsOneWidget);
    // it opens as a voice note under its question, not as Markdown
    await tap(t, prompts[0].content);
    expect(find.byType(VoiceEntry), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    // the page of a prompt gives way to the voice while nothing is written on it
    await tap(t, 'Write');
    await t.tap(find.widgetWithText(FilledButton, 'Voice note'));
    await t.pumpAndSettle();
    await record();
    all = await entries();
    expect([all.first.type, all.first.step], ['Voice', prompts[1].step]);
    expect(find.byType(Writing), findsNothing);
    // and keeps the note among the words once there are some
    await tap(t, 'Write');
    await t.enterText(find.byType(TextField).last, 'Typed first');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Voice note'));
    await t.pumpAndSettle();
    await record();
    expect(find.byType(Writing), findsOneWidget);
    await tap(t, 'Done');
    all = await entries();
    expect(all, hasLength(3));
    expect(all.first.type, 'Text');
    expect(all.first.body, allOf(contains('Typed first'), contains('![Voice note](')));
    await stop(t);
  });

  testWidgets('Leaving while an unlocked journal is still being read keeps it locked', (t) async {
    ports.allow = true;
    await ports.journals.create(const JournalSettings('Private', habits: {Habit.daily}, locked: true));
    await start(t);
    final reading = Completer<void>();
    ports.hold = reading.future;
    await t.tap(find.text('Unlock'));
    await t.pump();
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    reading.complete();
    await t.pump();
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.text('Private is locked'), findsOneWidget);
    expect(find.text('Write freely'), findsNothing);
    // the next unlock opens it with the prompt already there
    await t.tap(find.text('Unlock'));
    await t.pumpAndSettle();
    expect(find.text('Write'), findsOneWidget);
    await stop(t);
  });

  testWidgets('Device unlock turns on only once confirmed and then covers open pages', (t) async {
    await ports.journals.create(const JournalSettings('Private', plain: true));
    await start(t);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    Future<bool> saved() async => (await ports.journals.watch().first).single.settings.locked;
    await tap(t, 'Device unlock');
    expect(await saved(), isFalse);
    expect(find.textContaining('confirm it’s you'), findsOneWidget);

    ports.allow = true;
    await tap(t, 'Device unlock');
    expect(await saved(), isTrue);
    expect(find.text('Private is locked'), findsNothing);

    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.text('Private is locked'), findsOneWidget);
    expect(find.text('Device unlock'), findsNothing);
    await stop(t);
  });

  testWidgets('A day left open behind the lock still opens its entries afterwards', (t) async {
    ports.allow = true;
    final id = await ports.journals.create(const JournalSettings('Private', plain: true, locked: true));
    await ports.store(id).save((id: null, title: 'Kept safe', body: 'words', prompt: null, step: null));
    await start(t);
    // nothing of a locked journal is built before the first unlock
    expect(find.text('Write freely', skipOffstage: false), findsNothing);
    await tap(t, 'Unlock');
    await t.tap(find.text('Journal').last);
    await t.pumpAndSettle();
    await t.tap(find.text('TODAY'));
    await t.pumpAndSettle();
    expect(find.text('Kept safe'), findsOneWidget);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
        AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.text('Kept safe'), findsNothing);
    await tap(t, 'Unlock');
    await t.tap(find.text('Kept safe'));
    await t.pumpAndSettle();
    expect(find.text('Done'), findsOneWidget);
    await stop(t);
  });

  testWidgets('Two settings changed at once are both kept', (t) async {
    await ports.journals.create(const JournalSettings('Mine', habits: {}));
    await start(t);
    t.view.physicalSize = const Size(390, 1600);
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(SwitchListTile, Habit.journal.title));
    await t.tap(find.widgetWithText(SwitchListTile, Habit.daily.title));
    await t.pumpAndSettle();
    expect((await ports.journals.watch().first).single.settings.habits, {Habit.journal, Habit.daily});
    await stop(t);
  });

  testWidgets('A double tap opens an entry once', (t) async {
    await ports.journals.create(const JournalSettings('Mine', habits: {}));
    await (ports.slow = SlowStore()).save((id: null, title: 'Walk', body: 'by the river', prompt: null, step: null));
    await start(t);
    await tap(t, 'Journal');
    await tap(t, 'List');
    await t.tap(find.text('Walk'));
    await t.tap(find.text('Walk'));
    await t.pumpAndSettle();
    expect(find.text('Done', skipOffstage: false), findsOneWidget);
    await stop(t);
  });

  testWidgets('The keyboard waits for the editor to finish opening', (t) async {
    await ports.journals.create(const JournalSettings('Mine'));
    await start(t);
    await t.tap(find.text('Write freely'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('What’s on your mind?'), findsOneWidget);
    expect(t.testTextInput.isVisible, isFalse);
    await t.pump(const Duration(milliseconds: 500));
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
    await stop(t);
  });

  testWidgets('Tabs and settings change without a flash of loading or greying', (t) async {
    await ports.journals.create(const JournalSettings('Mine', habits: {Habit.daily, Habit.journal}));
    await start(t);
    void steady() {
      expect(find.byType(LinearProgressIndicator).hitTestable(), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    expect(find.byTooltip('Another prompt'), findsOneWidget);
    // the other tabs are built before anyone taps them
    expect(find.byType(Insights, skipOffstage: false), findsOneWidget);
    for (final tab in ['Journal', 'Insights', 'Today']) {
      await t.tap(find.text(tab).last);
      await t.pump();
      steady();
    }
    // the very first frame back on Today has its prompt in place
    expect(find.byTooltip('Another prompt'), findsOneWidget);
    await t.tap(find.byTooltip('Another prompt'));
    await t.pump();
    steady();
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Write')).enabled, isTrue);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Settings'));
    await t.pumpAndSettle();
    // some switches are off limits for good, the rest never grey out while one is saved
    List<bool> open() => [for (final s in t.widgetList<Switch>(find.byType(Switch))) s.onChanged != null];
    final before = open();
    await t.tap(find.widgetWithText(SwitchListTile, Habit.journal.title));
    await t.pump();
    expect(open(), before);
    await t.pumpAndSettle();
    await stop(t);
  });
}
