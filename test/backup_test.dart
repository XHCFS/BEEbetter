import 'dart:io';

import 'package:beebetter/app/ports.dart';
import 'package:beebetter/app/prefs.dart';
import 'package:beebetter/app/preview.dart';
import 'package:beebetter/core/backup.dart';
import 'package:beebetter/core/files.dart';
import 'package:beebetter/design/tokens.dart';
import 'package:beebetter/features/settings/backup.dart';
import 'package:beebetter/guide/guide.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('bee-backup'));
  tearDown(() => root.deleteSync(recursive: true));

  Directory dir(String name) => Directory('${root.path}/$name')..createSync(recursive: true);

  /// A journal with an entry that has a voice note, in a folder of its own.
  Future<(JournalId, EntryId)> fill(Directory app, {String name = 'Me', bool locked = false}) async {
    final journals = FileJournals(app);
    final id = await journals.create(JournalSettings(name, locked: locked, plain: true));
    final store = journals.store(id);
    final e = await store.save((id: null, title: 'Lake', body: 'Still water', prompt: null, step: null));
    await store.attachVoice(e, File('${app.path}/r.wav')..writeAsBytesSync([7]));
    return (id, e);
  }

  void copy(Directory from, Directory to) => Process.runSync('cp', ['-r', '${from.path}/.', to.path]);

  group('adopt', () {
    test('an empty phone gets everything, settings and voice notes too', () async {
      final old = dir('old'), now = dir('new'), backup = dir('backup');
      final (id, e) = await fill(old, locked: true);
      copy(old, backup);
      expect(await adopt(backup.path, now.path), (added: 1, here: 0, unreadable: 0));
      final journals = FileJournals(now);
      final j = (await journals.list()).single;
      expect((j.id, j.settings.name, j.settings.locked, j.settings.plain), (id, 'Me', true, true));
      final entry = await journals.store(id).load(e);
      expect((entry.title, entry.body), ('Lake', 'Still water'));
      expect((await journals.store(id).voicesOf(e)).single.readAsBytesSync(), [7]);
    });

    test('what is here stays as it is, and only the missing is added', () async {
      final app = dir('app'), backup = dir('backup');
      final (id, e) = await fill(app);
      copy(app, backup);
      final journals = FileJournals(app), store = journals.store(id);
      await store.save((id: e, title: 'Lake', body: 'Changed since', prompt: null, step: null));
      await journals.update(id, const JournalSettings('Renamed'));
      // an entry only the backup has, in a folder this phone uses for another one
      final lost = await FileJournals(backup).store(id).save((id: null, title: 'Lost', body: 'Found', prompt: null, step: null));
      final folder = (await FileJournals(backup).store(id).folderOf(lost))!.path.replaceFirst(backup.path, app.path);
      File('$folder/entry.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(formatEntry(EntrySummary(id: 'other', createdAt: DateTime(2026), title: '', body: 'Mine'), edited: DateTime(2026)));

      final again = dir('again');
      copy(backup, again);
      expect(await adopt(backup.path, app.path), (added: 2, here: 0, unreadable: 0));
      expect(await adopt(again.path, app.path), (added: 0, here: 2, unreadable: 0));
      final after = FileJournals(app);
      expect((await after.list()).single.settings.name, 'Renamed');
      // the version of the backup is next to the one here, with its voice note
      final twin = (await after.store(id).watch((text: 'Still water')).first).single;
      expect((twin.title, twin.id), ('Lake', '$e-2'));
      expect(await after.store(id).voicesOf(twin.id), hasLength(1));
      expect((await after.store(id).load(e)).body, 'Changed since');
      expect((await after.store(id).load('other')).body, 'Mine');
      expect((await after.store(id).load(lost)).body, 'Found');
    });

    test('only another version of an entry counts as one', () {
      EntrySummary e(String body, {String title = '', String? mood}) =>
          EntrySummary(id: 'a', createdAt: DateTime(2026), title: title, body: body, chosenMood: mood);
      // the app wrote down the words of the recording, and somebody went on writing
      expect(covers(e('![Voice note](voice/1.wav)\n\nSaid words\n\nMore', title: 'Lake', mood: 'calm'), e('![Voice note](voice/1.wav)\n\nMore')), isTrue);
      expect(covers(e('One'), e('One\nTwo')), isFalse);
      expect(covers(e('Two\nOne'), e('One\nTwo')), isFalse);
      expect(covers(e('One', title: 'A'), e('One', title: 'B')), isFalse);
      expect(covers(e('One', mood: 'calm'), e('One', mood: 'sad')), isFalse);
    });

    test('settings that can’t be read anywhere come back locked', () async {
      final app = dir('app'), backup = dir('backup');
      final (id, _) = await fill(app, locked: true);
      File('${app.path}/journals/$id/journal.json').writeAsStringSync('{');
      copy(app, backup);
      await adopt(backup.path, app.path);
      expect((await FileJournals(app).list()).single.settings.locked, isTrue);
    });

    test('a journal hidden by damaged settings comes back', () async {
      final app = dir('app'), backup = dir('backup');
      final (id, _) = await fill(app);
      copy(app, backup);
      File('${app.path}/journals/$id/journal.json').writeAsStringSync('{');
      expect(await FileJournals(app).list(), isEmpty);
      expect(await adopt(backup.path, app.path), (added: 0, here: 1, unreadable: 0));
      expect((await FileJournals(app).list()).single.settings.name, 'Me');
    });

    test('an old export finds its journal again, or gets a new one', () async {
      final app = dir('app'), backup = dir('backup');
      final (id, _) = await fill(app);
      Directory('${backup.path}/journals').createSync();
      copy(Directory('${app.path}/journals/$id'), dir('backup/journals/imported'));
      expect(await adopt(backup.path, app.path), (added: 0, here: 1, unreadable: 0));
      expect(await FileJournals(app).list(), hasLength(1));

      final empty = dir('empty');
      expect(await adopt(backup.path, empty.path), (added: 1, here: 0, unreadable: 0));
      final j = (await FileJournals(empty).list()).single;
      expect(j.settings.name, 'Me');
      expect(j.id, isNot('imported'));
    });

    test('damaged and dangerous entries are counted and left out', () async {
      final app = dir('app'), backup = dir('backup');
      final (id, _) = await fill(backup);
      void entry(String at, String text) => File('${backup.path}/journals/$id/$at/entry.md')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      entry('2026/01/01/a', 'no front matter');
      entry('2026/01/01/b', '---\nid: ../../../x\ncreated: 2026-01-01\n---\nhi');
      File('${backup.path}/journals/$id/journal.json').writeAsStringSync('{');
      dir('backup/packs');
      File('${backup.path}/packs/bad.beepack').writeAsStringSync('nope');
      expect(await adopt(backup.path, app.path), (added: 1, here: 0, unreadable: 3));
      expect((await FileJournals(app).list()).single.settings.name, 'Restored journal');
      expect(Directory('${app.path}/packs').existsSync(), isFalse);
    });
  });

  group('page', () {
    const channel = MethodChannel('beebetter/backup');
    late List<MethodCall> calls;

    /// Opens the page with a platform that answers from [answers].
    Future<void> open(WidgetTester tester, Map<String, Object? Function(MethodCall)> answers, {bool first = false}) async {
      calls = [];
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return answers[call.method]?.call(call);
      });
      final ports = Preview();
      final id = first ? null : await ports.create(const JournalSettings('Daily'));
      final journals = FileJournals(root);
      final backups = Backups(root, journals, LocalGuide(root, journals, const []));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [portsProvider.overrideWithValue(ports), prefsProvider.overrideWithValue(Prefs())],
          child: MaterialApp(theme: BeeTheme.theme(Brightness.light), home: BackupPage(backups: backups, journal: id)),
        ),
      );
      await tester.pumpAndSettle();
    }

    List<String> asked() => [for (final c in calls) if (c.method != 'server') c.method];
    Finder field(String label) => find.widgetWithText(TextField, label);

    testWidgets('A backup needs a password typed twice, and says when it is done', (tester) async {
      await open(tester, {'save': (_) => true});
      await tester.tap(find.text('Back up now'));
      await tester.pumpAndSettle();
      final go = find.widgetWithText(TextButton, 'Back up');
      Future<bool> ready(String one, String two) async {
        await tester.enterText(field('At least 8 characters'), one);
        await tester.enterText(field('Again'), two);
        await tester.pump();
        return tester.widget<TextButton>(go).enabled;
      }

      expect(await ready('short', 'short'), isFalse);
      expect(await ready('long enough', 'long enouhg'), isFalse);
      expect(await ready('long enough', 'long enough'), isTrue);
      await tester.tap(go);
      await tester.pumpAndSettle();
      final args = calls.last.arguments as Map;
      expect((args['password'], args['journals']), ('long enough', null));
      expect(args['name'], endsWith('.beebackup'));
      expect(find.text('Backup saved and checked.'), findsOneWidget);
      expect(find.textContaining('Last backup'), findsOneWidget);
    });

    testWidgets('A wrong password can be tried again, and stopping says nothing', (tester) async {
      var tries = 0;
      await open(tester, {
        'pick': (_) => true,
        'unpack': (_) => throw PlatformException(code: tries++ == 0 ? 'password' : 'stopped'),
      });
      await tester.tap(find.text('Restore a backup'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Password'), 'nope');
      await tester.pump();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('That password doesn’t open this backup.'), findsOneWidget);
      await tester.enterText(field('Password'), 'right');
      await tester.pump();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(asked(), ['pick', 'unpack', 'unpack']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('Another phone’s folder is only taken over after its journals are here', (tester) async {
      await open(tester, {
        'connect': (c) => (c.arguments as Map)['claim'] == true ? 'ok' : 'other',
        'fetch': (_) => {'path': (Directory('${root.path}/restore')..createSync()).path, 'whole': true},
      });
      await tester.tap(find.text('Save to your own server'));
      await tester.pumpAndSettle();
      final go = find.widgetWithText(FilledButton, 'Connect');
      await tester.enterText(field('Folder address'), 'http://bee.example/');
      await tester.enterText(field('At least 8 characters'), 'long enough');
      await tester.enterText(field('Again'), 'long enough');
      await tester.pump();
      expect(find.text('It has to start with https://'), findsOneWidget);
      expect(tester.widget<FilledButton>(go).enabled, isFalse);
      await tester.enterText(field('Folder address'), 'https://bee.example/');
      await tester.pump();
      await tester.tap(go);
      await tester.pumpAndSettle();
      expect(asked(), ['connect']);
      await tester.runAsync(() async {
        await tester.tap(find.text('Bring them here'));
        for (var i = 0; i < 50 && asked().length < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(asked(), ['connect', 'fetch', 'connect', 'send']);
      expect((calls.lastWhere((c) => c.method == 'send').arguments as Map)['claim'], isTrue);
    });

    testWidgets('A folder that can’t be read in full is only taken over when asked to', (tester) async {
      await open(tester, {
        'connect': (c) => (c.arguments as Map)['claim'] == true ? 'ok' : 'other',
        'fetch': (_) => {'path': (Directory('${root.path}/restore')..createSync()).path, 'whole': false},
      });
      await tester.tap(find.text('Save to your own server'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Folder address'), 'https://bee.example/');
      await tester.enterText(field('At least 8 characters'), 'long enough');
      await tester.enterText(field('Again'), 'long enough');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Connect'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('Bring them here'));
        for (var i = 0; i < 50 && find.text('Save there anyway').evaluate().isEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(asked(), ['connect', 'fetch']);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(asked(), ['connect', 'fetch']);
      expect(find.text('Folder address'), findsNothing);
    });

    testWidgets('The last failure of the server is shown', (tester) async {
      await open(tester, {
        'server': (_) => {'address': 'https://bee.example/notes/', 'user': 'me', 'wifi': true, 'saved': null, 'error': 'login'},
      });
      expect(find.text('bee.example'), findsOneWidget);
      expect(find.textContaining('didn’t accept the user name'), findsOneWidget);
    });
  });
}
