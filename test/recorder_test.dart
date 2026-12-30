import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:beebetter/core/files.dart' show asHeard;
import 'package:beebetter/features/capture/draft.dart';
import 'package:beebetter/features/capture/recorder.dart';
import 'package:beebetter/features/capture/seek_bar.dart';
import 'package:beebetter/features/capture/voice_disc.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';

/// A microphone that hears one steady value.
class Mic extends RecordPlatform {
  File? file;
  int value = 0, samples = 0;
  bool broken = false;
  // in decibels, asked for one report at a time
  double Function() loudness = () => -10;
  // holds back the end of a recording
  Future<void>? slow;
  final states = StreamController<RecordState>.broadcast();

  @override
  Future<void> start(String recorderId, RecordConfig config, {required String path}) async {
    file = await joinWav([], File(path));
    file!.writeAsBytesSync(Int16List.fromList(List.filled(samples, value)).buffer.asUint8List(), mode: FileMode.append);
  }

  @override
  Future<String?> stop(String recorderId) async {
    final path = file?.path;
    file = null;
    await slow;
    states.add(RecordState.stop);
    if (broken) throw PlatformException(code: 'record');
    return path;
  }

  @override
  Future<bool> isRecording(String recorderId) async => file != null;
  @override
  Future<bool> hasPermission(String recorderId, {bool request = true}) async => true;
  @override
  Future<Amplitude> getAmplitude(String recorderId) async => Amplitude(current: loudness(), max: 0);
  @override
  Stream<RecordState> onStateChanged(String recorderId) => states.stream;
  @override
  Future<void> create(String recorderId) async {}
  @override
  Future<void> dispose(String recorderId) async {}
  @override
  Future<void> cancel(String recorderId) async {
    file?.deleteSync();
    file = null;
    states.add(RecordState.stop);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

bool shown(Object what) => (what is IconData ? find.byIcon(what) : find.text(what as String)).evaluate().isNotEmpty;

// files are read and written in real time
Future<void> until(WidgetTester t, bool Function() done) async {
  var i = 0;
  do {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
    await t.pump(const Duration(milliseconds: 20));
  } while (!done() && ++i < 500);
  expect(done(), isTrue);
  // the disc catches up, and never rests while it records
  for (i = 0; i < 25; i++) {
    await t.pump(const Duration(milliseconds: 40));
  }
}

Future<void> tapOn(WidgetTester t, Object what, Object then) async {
  await t.tap(what is IconData ? find.byIcon(what) : find.text(what as String));
  await until(t, () => shown(then));
}

void upright(WidgetTester t) {
  addTearDown(t.view.reset);
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(390, 844);
}

// turns the disc by some seconds, a little at a time, and lets go of it at rest or throws it
Future<void> turn(WidgetTester t, double seconds, {bool thrown = false}) async {
  const frame = Duration(milliseconds: 16);
  final middle = t.getCenter(find.byType(VoiceDisc)), by = seconds / VoiceDisc.turn * 6.2831853;
  final g = await t.startGesture(middle + Offset.fromDirection(0, 120));
  for (var i = 1; i <= 20; i++) {
    await g.moveTo(middle + Offset.fromDirection(by * i / 20, 120), timeStamp: frame * i);
    await t.pump(frame);
  }
  if (thrown) return g.up(timeStamp: frame * 20);
  // held still before it lifts
  await t.pump(const Duration(milliseconds: 60));
  await g.up(timeStamp: const Duration(seconds: 9));
  await t.pumpAndSettle();
}

// a phone that plays what it is told to, and what it was told
List<String> speaker() {
  const name = 'xyz.luan/audioplayers';
  final told = <String>[], phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  MockStreamHandlerEventSink? events;
  phone
    ..setMockMethodCallHandler(const MethodChannel('$name.global'), (_) async => null)
    ..setMockStreamHandler(const EventChannel('$name.global/events'), MockStreamHandler.inline(onListen: (_, _) {}))
    ..setMockMethodCallHandler(const MethodChannel(name), (c) async {
      told.add(c.method);
      if (c.method == 'create') {
        final player = EventChannel('$name/events/${(c.arguments as Map)['playerId']}');
        phone.setMockStreamHandler(
          player,
          MockStreamHandler.inline(
            onListen: (_, to) {
              events = to;
            },
          ),
        );
      } else if (c.method == 'setSourceUrl') {
        events!.success({'event': 'audio.onPrepared', 'value': true});
      } else if (c.method == 'seek') {
        events!.success({'event': 'audio.onSeekComplete'});
      }
      return null;
    });
  return told;
}

// all recorders share one lock, which the next test waits for forever if this one is still being put away
Future<void> gone(WidgetTester t) => until(t, () => !shown('Voice note'));

void main() {
  late Directory dir;
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('takes');
    messenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Future<File> wav(String name, int value, int samples) async {
    final out = await joinWav([], File('${dir.path}/$name.wav'));
    return out..writeAsBytesSync(Int16List.fromList(List.filled(samples, value)).buffer.asUint8List(), mode: FileMode.append);
  }

  Int16List sound(File f) => Int16List.sublistView(f.readAsBytesSync(), 44);

  test('parts of takes join into one playable wav without a click', () async {
    final a = await wav('a', 1000, 16000), b = await wav('b', 2000, 8000);
    final joined = await joinWav([(file: a, from: 4000, to: 16000), (file: b, from: 0, to: 8000)], File('${dir.path}/all.wav'));
    final head = ByteData.sublistView(joined.readAsBytesSync());
    expect(head.lengthInBytes, 44 + 40000);
    expect(head.getUint32(40, Endian.little), 40000);
    expect(head.getUint32(4, Endian.little), 36 + 40000);
    final s = sound(joined);
    expect((s.first, s[6000], s[11999], s[12000], s[16000], s.last), (0, 1000, 0, 0, 2000, 0));
    for (var i = 1; i < s.length; i++) {
      expect((s[i] - s[i - 1]).abs(), lessThan(30));
    }
  });

  group('a draft is like a tape', () {
    Take take(int samples, double loud) => Take(File('$loud'), File('$loud'), samples, List.filled((samples / beat).ceil(), loud));
    List<(double, int, int)> parts(Draft d) => [for (final p in d.parts) (p.take.bars.first, p.from, p.to)];
    final first = Draft().over(0, take(100000, .1));

    test('recording carries on at the end', () {
      expect(parts(first.over(100000, take(50000, .2))), [(.1, 0, 100000), (.2, 0, 50000)]);
    });
    test('recording over something keeps what comes after', () {
      final d = first.over(30000, take(20000, .2));
      expect(parts(d), [(.1, 0, 30000), (.2, 0, 20000), (.1, 50000, 100000)]);
      expect(d.samples, 100000);
      // and again across all three
      final e = d.over(20000, take(40000, .3));
      expect(parts(e), [(.1, 0, 20000), (.3, 0, 40000), (.1, 60000, 100000)]);
    });
    test('recording past the end makes it longer', () {
      expect(parts(first.over(90000, take(20000, .2))), [(.1, 0, 90000), (.2, 0, 20000)]);
    });
    test('the rest can be cut off', () {
      expect(parts(first.over(30000, take(20000, .2)).upTo(40000)), [(.1, 0, 30000), (.2, 0, 10000)]);
      expect(first.upTo(0).parts, isEmpty);
    });
    test('its loudness stays in step however often it was changed', () {
      var d = Draft().over(0, take(60 * rate, .1));
      for (var i = 1; i < 40; i++) {
        d = d.over(i * 20011, take(501, .5));
      }
      expect(d.bars.length, (60 * rate / beat).ceil());
      expect(d.bars.last, .1);
    });
  });

  testWidgets('what a closed app left behind goes, and nothing else', (t) async {
    for (final name in ['bee-take-1.wav', 'bee-take-1.wav.clean', 'bee-draft-2.wav', 'other.wav']) {
      File('${dir.path}/$name').writeAsBytesSync([1]);
    }
    asHeard(File('3.wav'), dir).writeAsBytesSync([1]);
    await t.runAsync(clearTakes);
    expect([for (final f in dir.listSync()) f.uri.pathSegments.last], ['other.wav']);
  });

  testWidgets('the recorder fits small phones, large text and a phone on its side', (t) async {
    RecordPlatform.instance = Mic()..samples = 4 * rate;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.devicePixelRatio = 1;
    for (final (size, text) in const [(Size(320, 480), 1.0), (Size(360, 640), 2.0), (Size(844, 390), 1.0), (Size(568, 320), 1.5)]) {
      t.view.physicalSize = size;
      t.platformDispatcher.textScaleFactorTestValue = text;
      const prompt = 'Imagine it is a year from now and the decision went badly. What most likely went wrong?';
      await t.pumpWidget(const MaterialApp(home: VoiceRecorder(prompt: prompt)));
      expect(find.text(prompt), findsOneWidget);
      await until(t, () => shown('Recording'));
      await t.ensureVisible(find.byIcon(CupertinoIcons.pause_fill));
      await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
      expect(t.getSize(find.byType(VoiceDisc)).shortestSide, greaterThan(80), reason: '$size');
      await t.pumpWidget(const SizedBox());
      await gone(t);
    }
  });

  testWidgets('a call ends the recording and keeps it', (t) async {
    upright(t);
    final mic = RecordPlatform.instance = Mic()..samples = 4 * rate;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => shown('Recording'));
    mic.states.add(RecordState.pause);
    await until(t, () => shown(CupertinoIcons.scissors));
    expect(shown('Interrupted. What you said so far is kept.') && shown('0:04'), isTrue);
    // and says so only until something else is done
    await tapOn(t, CupertinoIcons.mic_fill, 'Recording');
    await tapOn(t, CupertinoIcons.pause_fill, 'Paused');
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('a recording that is thrown away leaves nothing behind', (t) async {
    upright(t);
    RecordPlatform.instance = Mic()..samples = rate;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (c) => TextButton(onPressed: () => recordVoice(c), child: const Text('Open'))),
      ),
    ));
    await tapOn(t, 'Open', 'Recording');
    await tapOn(t, CupertinoIcons.xmark, 'Discard');
    await t.tap(find.text('Discard'));
    await until(t, () => !shown('Voice note') && dir.listSync().isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    await gone(t);
  });

  testWidgets('a loud room is not drawn as speech', (t) async {
    upright(t);
    var reports = 0;
    RecordPlatform.instance = Mic()
      ..samples = rate
      ..loudness = () => reports++ == 0 ? -160 : -42;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => reports > 5);
    final loud = t.widget<VoiceDisc>(find.byType(VoiceDisc)).loud;
    // less than what is felt under a hand
    expect([for (var i = 0; loud(i) != null; i++) loud(i)], allOf(hasLength(greaterThan(3)), everyElement(lessThan(.3))));
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('a take that is only just starting is saved too', (t) async {
    upright(t);
    RecordPlatform.instance = Mic()..samples = rate;
    File? saved;
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () async => saved = await recordVoice(c), child: const Text('Open'))),
    ));
    await tapOn(t, 'Open', 'Recording');
    await tapOn(t, CupertinoIcons.pause_fill, 'Paused');
    await until(t, () => shown(CupertinoIcons.mic_fill) && t.widget<VoiceDisc>(find.byType(VoiceDisc)).length == 1);
    await t.tap(find.byIcon(CupertinoIcons.mic_fill));
    await t.tap(find.text('Save'));
    await until(t, () => saved != null);
    expect(saved!.lengthSync(), 44 + 2 * 2 * rate);
    await gone(t);
  });

  testWidgets('a tap plays and pauses, even when the finger slips a little', (t) async {
    upright(t);
    final told = speaker();
    RecordPlatform.instance = Mic()..samples = 4 * rate;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => shown('Recording'));
    await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
    Future<void> slip(double out, String then) async {
      told.clear();
      final g = await t.startGesture(t.getCenter(find.byType(VoiceDisc)) + Offset(out, 0));
      await g.moveBy(const Offset(0, -5));
      await g.up();
      await until(t, () => told.contains(then));
    }

    final note = t.widget<SeekBar>(find.byType(SeekBar)).note;
    // from the end it starts at the top, and close to the middle the same slip turns the disc further
    await slip(40, 'resume');
    expect((shown('Playing back'), note.at), (true, Duration.zero));
    // the note follows the sound again and not the hand
    note.heard(const Duration(milliseconds: 100));
    final before = note.at;
    expect(before, greaterThan(Duration.zero));

    await slip(120, 'pause');
    expect((shown('Paused'), told.contains('resume'), note.at), (true, false, before));
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('a hand left on the disc does not disturb the next recording', (t) async {
    upright(t);
    final scrub = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('beebetter/scrub'), (c) async => scrub.add(c.method));
    RecordPlatform.instance = Mic()..samples = 4 * rate;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => shown('Recording'));
    await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
    final hand = await t.startGesture(t.getCenter(find.byType(VoiceDisc)) + const Offset(120, 0));
    await hand.moveBy(const Offset(0, -40));
    expect(scrub.last, 'to');
    await tapOn(t, CupertinoIcons.mic_fill, 'Recording');
    await hand.moveBy(const Offset(0, -1));
    await hand.up();
    await until(t, () => true);
    expect((scrub.last, shown('Recording')), ('stop', true));
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('a button stops a disc that still spins', (t) async {
    upright(t);
    final scrub = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('beebetter/scrub'), (c) async => scrub.add(c.method));
    RecordPlatform.instance = Mic()..samples = 60 * rate;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => shown('Recording'));
    await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
    await turn(t, -4, thrown: true);
    await t.pump(const Duration(milliseconds: 50));
    expect(scrub.last, 'to');
    await t.tap(find.byIcon(CupertinoIcons.mic_fill));
    expect(scrub.last, 'stop');
    final heard = scrub.length;
    await until(t, () => shown('Recording'));
    expect(scrub.sublist(heard), everyElement('stop'));
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('the disc can be turned forth again while a take is put away', (t) async {
    upright(t);
    final slow = Completer<void>();
    RecordPlatform.instance = Mic()
      ..samples = rate
      ..slow = slow.future;
    await t.pumpWidget(const MaterialApp(home: VoiceRecorder()));
    await until(t, () => shown('Recording'));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    double at() => t.widget<VoiceDisc>(find.byType(VoiceDisc)).at();
    await turn(t, -.6);
    expect(shown('Paused') && !shown(CupertinoIcons.scissors), isTrue);
    final back = at();
    await turn(t, .2);
    expect(at(), closeTo(back + .2, .01));
    slow.complete();
    await until(t, () => shown(CupertinoIcons.scissors));
    await t.pumpWidget(const SizedBox());
    await gone(t);
  });

  testWidgets('a note is kept even when its untouched sound can’t be', (t) async {
    upright(t);
    RecordPlatform.instance = Mic()..samples = rate;
    File? saved;
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () async => saved = await recordVoice(c), child: const Text('Open'))),
    ));
    await tapOn(t, 'Open', 'Recording');
    await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
    dir.listSync().firstWhere((f) => f.path.contains('bee-take') && f.path.endsWith('.wav')).deleteSync();
    await t.tap(find.text('Save'));
    await until(t, () => saved != null);
    expect((saved!.lengthSync(), asHeard(saved!, dir).existsSync()), (44 + 2 * rate, false));
    await gone(t);
  });

  testWidgets('a voice note is wound back, recorded over, cut, undone and saved', (t) async {
    final mic = RecordPlatform.instance = Mic();
    final scrub = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('beebetter/scrub'), (c) async => scrub.add(c));
    upright(t);

    File? saved;
    mic
      ..samples = 4 * rate
      ..value = 1000;
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => TextButton(onPressed: () async => saved = await recordVoice(c), child: const Text('Open'))),
    ));
    await tapOn(t, 'Open', 'Recording');
    // the bar for the whole note shows once the take is put away
    await tapOn(t, CupertinoIcons.pause_fill, CupertinoIcons.scissors);
    expect(shown('Paused') && shown('0:04'), isTrue);

    // back to a little over two seconds, heard while it turns
    await turn(t, -1.8);
    expect(shown('of 0:04'), isTrue);
    expect(scrub.where((c) => c.method == 'to').length, greaterThan(10));
    expect((scrub.lastWhere((c) => c.method == 'to').arguments as Map)['at'], closeTo(2.2, .01));
    expect(scrub.last.method, 'stop');

    // one second said again, and even a recorder that fails while stopping loses nothing
    mic
      ..samples = rate
      ..value = 2000
      ..broken = true;
    await tapOn(t, CupertinoIcons.mic_fill, 'Recording');
    expect(shown(CupertinoIcons.scissors), isFalse);
    await tapOn(t, CupertinoIcons.pause_fill, '0:03');
    expect(shown('of 0:04'), isTrue);

    // the second tap changes nothing, so one undo brings it back
    await t.tap(find.byIcon(CupertinoIcons.scissors));
    await t.tap(find.byIcon(CupertinoIcons.scissors));
    await until(t, () => !shown('of 0:04'));
    await tapOn(t, CupertinoIcons.arrow_uturn_left, 'of 0:04');

    // a hand on the disc keeps it while the phone is put on its side
    final hand = await t.startGesture(t.getCenter(find.byType(VoiceDisc)) + const Offset(120, 0));
    await hand.moveBy(const Offset(0, 40));
    t.view.physicalSize = const Size(844, 390);
    await t.pump();
    expect(scrub.last.method, 'to');
    await t.pump(const Duration(milliseconds: 60));
    await hand.up();
    await t.pumpAndSettle();
    expect(scrub.last.method, 'stop');

    // it is too late to undo or discard once it is being saved
    await t.tap(find.text('Save'));
    await t.tap(find.byIcon(CupertinoIcons.arrow_uturn_left));
    await t.tap(find.byIcon(CupertinoIcons.xmark));
    await until(t, () => saved != null);
    final s = sound(saved!);
    expect(s.length, 4 * rate);
    expect((s[rate], s[5 * rate ~/ 2], s[7 * rate ~/ 2]), (1000, 2000, 1000));
    // what is left is the note, and its untouched sound for the words
    final kept = {saved!.path, asHeard(saved!, dir).path};
    await until(t, () => dir.listSync().length == kept.length);
    expect({for (final f in dir.listSync()) f.path}, kept);
    await gone(t);
  });
}
