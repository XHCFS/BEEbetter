import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show HapticFeedback, MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../ai/clean_voice.dart';
import '../../core/files.dart' show asHeard;
import '../../design/motion.dart';
import '../../design/tokens.dart';
import 'draft.dart';
import 'playback.dart';
import 'seek_bar.dart';
import 'voice_disc.dart';

String clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

// Android turns the microphone off with the screen, so the screen stays on while recording
void _keepScreenOn(bool on) => const MethodChannel('beebetter/screen').invokeMethod<void>('keepOn', on).ignore();

// the sound under the needle while a hand turns the disc
// shortcut: only Android plays it, write the same for iPhone when the app is built for it
const _scrub = MethodChannel('beebetter/scrub');

/// Whether the recording studio is open.
var recorderOpen = false;

/// Opens the recording studio and returns the finished voice note, or null when it was discarded.
/// A [prompt] stays in sight while it is answered.
Future<File?> recordVoice(BuildContext context, {String? prompt}) =>
    Navigator.of(context).push<File>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => VoiceRecorder(prompt: prompt)));

/// Deletes recordings that were never kept because the app was closed over them. Run it only as the app starts.
Future<void> clearTakes() async {
  await for (final f in (await getTemporaryDirectory()).list()) {
    if (f is File && f.uri.pathSegments.last.startsWith('bee-')) await f.delete();
  }
}

/// A full screen for drafting a voice note on a disc: record, wind back, record over, listen, cut, undo and save.
class VoiceRecorder extends StatefulWidget {
  const VoiceRecorder({super.key, this.prompt});
  final String? prompt;
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  final recorder = AudioRecorder();
  Draft draft = Draft();
  // every take so far, and what the draft and the place in it were before each change
  final takes = <Take>[];
  final past = <(Draft, Duration)>[];

  // the needle while there is no note to ask, and the loudness of the take being recorded
  Duration here = Duration.zero, begun = Duration.zero;
  // where a take ends that is still being put away, as the draft doesn't have it yet
  Duration closing = Duration.zero;
  List<double> live = const [];
  // not the time of day, which the phone may correct meanwhile
  Stopwatch? since;
  StreamSubscription<Amplitude>? levels;
  late final StreamSubscription<RecordState> states;
  double level = 0;
  // the loudness of the room itself in decibels, which speech has to rise above
  double room = -50;
  VoiceCleaner? cleaner;
  bool recording = false, leaving = false, interrupted = false;
  // where a hand took hold of the disc, and whether that stopped the note
  Duration hold = Duration.zero;
  bool resume = false;
  // changes to the draft happen one at a time, in the order they were asked for
  Future<void> work = Future.value();
  late final AppLifecycleListener lifecycle;

  // the whole draft, ready to play while paused
  Playback? note;
  // moves the disc from one layout to the other, so it stays in the hand when the phone is put on its side
  final grip = GlobalKey<VoiceDiscState>();

  static int samplesIn(Duration d) => d.inMicroseconds * rate ~/ 1000000;
  static Duration lasting(int samples) => Duration(microseconds: samples * 1000000 ~/ rate);

  Duration get at => since == null ? note?.at ?? here : begun + since!.elapsed;
  bool get empty => draft.parts.isEmpty && live.isEmpty && !recording;
  // a needle that rests just before the end was meant to be at the end
  bool get ended => lasting(draft.samples) - at < const Duration(milliseconds: 200);

  // the beat the take being recorded starts at
  int get first => (samplesIn(begun) + beat - 1) ~/ beat;

  /// How loud the draft is at beat [i], with the take being recorded already in it.
  double? loud(int i) {
    final k = i - first;
    if (k >= 0 && k < live.length) return live[k];
    return i < draft.bars.length ? draft.bars[i] : null;
  }

  @override
  void initState() {
    super.initState();
    recorderOpen = true;
    // another app or a call can take the microphone, so what was said so far is closed safely
    lifecycle = AppLifecycleListener(onHide: pause);
    states = recorder.onStateChanged().listen((s) => s == RecordState.record ? null : silenced(), onError: (_) => silenced());
    // waits for the page to arrive so the permission prompt doesn't land mid-flight
    Future.delayed(Motion.page, () => mounted ? record() : null);
  }

  // a ringing call or a failing microphone stops the sound but not the page, so the take is closed here
  void silenced() {
    // being thrown away ends it too
    if (!recording || leaving) return;
    pause();
    interrupted = true;
  }

  // everything happens at the needle, so a disc that still spins stops first
  void still() {
    interrupted = resume = false;
    grip.currentState?.halt();
  }

  Future<void> next(Future<void> Function() change) {
    still();
    return work = work.then((_) async {
      try {
        await change();
      } catch (_) {
        say('The microphone stopped unexpectedly. What you recorded so far is kept.');
      } finally {
        if (mounted) setState(() {});
      }
    });
  }

  void say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // from the needle on, over whatever is already there
  Future<void> record() => next(() async {
    if (recording || leaving) return;
    await playAlone(null);
    if (!await recorder.hasPermission()) {
      return say('Microphone access is off. You can turn it on in system settings.');
    }
    final dir = await getTemporaryDirectory();
    if (!mounted) return;
    final path = '${dir.path}/bee-take-${DateTime.now().microsecondsSinceEpoch}.wav';
    final clean = await joinWav([], File('$path.clean'));
    await recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: rate, numChannels: 1), path: path);
    if (!mounted) return;
    _keepScreenOn(true);
    HapticFeedback.mediumImpact();
    begun = ended ? lasting(draft.samples) : at;
    letGo();
    final bars = live = <double>[];
    levels = recorder.onAmplitudeChanged(const Duration(milliseconds: beat * 1000 ~/ rate)).listen((a) {
      // the room is as loud as the quietest moments, and is followed up slowly when it gets louder
      // before the microphone hears anything it reports far less than any room
      if (a.current > -100) room = math.min(room + .1, math.max(a.current, -60));
      level = ((a.current - room - 4) / 30).clamp(0.0, 1.0);
      // reports come late or not at all, so the clock says how many beats have passed
      final passed = samplesIn(at - begun) ~/ beat;
      while (bars.length <= passed) {
        bars.add(level);
        // about every two seconds
        if (bars.length % 30 == 0) cleaner?.advance().ignore();
      }
      setState(() {});
    });
    cleaner = VoiceCleaner(File(path), clean);
    recording = true;
    since = Stopwatch()..start();
  });

  // each pause closes a take, so the whole draft can always be played
  Future<void> pause() => next(() async {
    if (!recording) return;
    final stopped = here = closing = at;
    since = null;
    recording = false;
    level = 0;
    levels?.cancel();
    _keepScreenOn(false);
    if (mounted) setState(() {});
    try {
      // even if the recorder failed, what it heard until then is in the file
      await recorder.stop().catchError((_) => null);
      HapticFeedback.lightImpact();
      final raw = cleaner!.take, samples = (await raw.length() - await dataStart(raw)) ~/ 2;
      if (samples <= 0) return;
      takes.add(Take(await cleaned(raw), raw, samples, live));
      past.add((draft, begun));
      draft = draft.over(samplesIn(begun), takes.last);
      // the clock and the sound differ by a few milliseconds
      if (here == stopped) here = begun + lasting(samples);
    } finally {
      live = const [];
      closing = Duration.zero;
      await rebuild();
    }
  });

  // the take with its background turned down, or just as it was recorded if that fails
  Future<File> cleaned(File take) async {
    final c = cleaner;
    cleaner = null;
    try {
      await c!.advance(last: true);
      // nothing said may go missing
      if (await c.out.length() != await take.length()) throw StateError('incomplete');
      return c.out;
    } catch (_) {
      c?.drop().ignore();
      return take;
    }
  }

  // drops the joined draft but not the place in it
  void letGo() {
    // a hand may still be winding through it
    _scrub.invokeMethod<void>('stop').ignore();
    here = at;
    final old = note;
    note = null;
    old?.dispose();
    old?.file.delete().ignore();
  }

  Future<void> rebuild() async {
    // let go first, so a full phone can't leave the old draft playing
    letGo();
    if (draft.parts.isEmpty) {
      here = Duration.zero;
    } else {
      final dir = await getTemporaryDirectory();
      final next = await joinWav(
        [for (final p in draft.parts) (file: p.take.clean, from: p.from, to: p.to)],
        File('${dir.path}/bee-draft-${DateTime.now().microsecondsSinceEpoch}.wav'),
      );
      final length = lasting(draft.samples);
      // rests at the end like the recording just did, and playing from there starts at the top
      note = Playback(next, length, at: here < length ? here : length, restAtEnd: true);
    }
  }

  // the pause just tapped may still be closing its take
  Future<void> play() async {
    still();
    await work;
    if (!recording) await note?.toggle();
  }

  // back to before the last change, with whatever was recorded over or cut off
  Future<void> undo() => next(() async {
    if (recording || leaving || past.isEmpty) return;
    HapticFeedback.selectionClick();
    letGo();
    final (before, where) = past.removeLast();
    draft = before;
    here = where;
    await rebuild();
  });

  // ends the draft at the needle
  Future<void> cut() => next(() async {
    // a second tap finds nothing left to cut
    if (recording || leaving || ended) return;
    HapticFeedback.mediumImpact();
    past.add((draft, at));
    draft = draft.upTo(samplesIn(at));
    await rebuild();
  });

  void tap() {
    if (recording) {
      pause();
    } else {
      HapticFeedback.lightImpact();
      // even a tap can turn the disc a little
      here = hold;
      note?.drag(hold);
      drop();
      // a hand on a playing disc has already paused it
      if (!resume) play();
    }
    resume = false;
  }

  void grab() {
    hold = at;
    if (recording) {
      pause();
    } else if (note?.playing ?? false) {
      resume = true;
      note!.pause();
    }
  }

  void turn(double seconds) {
    here = Duration(microseconds: (seconds * 1e6).round());
    // until the last take is put away there is nothing to hear
    if (note == null) return setState(() {});
    note!.drag(here);
    _scrub.invokeMethod<void>('to', {'path': note!.file.path, 'at': seconds}).ignore();
  }

  // goes on from where the hand left it
  void drop() {
    _scrub.invokeMethod<void>('stop').ignore();
    note?.drop();
  }

  void rest() {
    drop();
    if (resume && note != null && !ended) note!.toggle();
    resume = false;
  }

  Future<void> save() async {
    if (leaving) return;
    leaving = true;
    // a take may just be starting
    await work;
    if (recording) await pause();
    // joining can fail on a full phone, and works again once there is room
    if (note == null && draft.parts.isNotEmpty) {
      try {
        await rebuild();
      } catch (_) {
        say('Couldn’t put the recording together. Free some space, then tap Save again.');
      }
    }
    if (note != null) {
      final heard = asHeard(note!.file, note!.file.parent);
      try {
        await joinWav([for (final p in draft.parts) (file: p.take.raw, from: p.from, to: p.to)], heard);
      } catch (_) {
        // the words can be read from the cleaned note, but half of this one would lose some
        await heard.delete().catchError((_) => heard);
      }
    }
    if (!mounted) return;
    if (note == null) {
      leaving = false;
    } else {
      Navigator.pop(context, note!.file);
    }
  }

  Future<void> close() async {
    if (leaving) return;
    if (!empty) {
      final drop = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (c) => AlertDialog(
          title: const Text('Discard this voice note?'),
          content: const Text('The recording will be deleted.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
          ],
        ),
      );
      if (drop != true || leaving || !mounted) return;
      leaving = true;
      await work;
      if (recording) await recorder.cancel().catchError((_) {});
      await note?.file.delete().catchError((_) => File(''));
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    recorderOpen = false;
    lifecycle.dispose();
    _keepScreenOn(false);
    _scrub.invokeMethod<void>('stop').ignore();
    levels?.cancel();
    states.cancel();
    cleaner?.drop().ignore();
    note?.dispose();
    recorder.dispose();
    // takes live on only inside the joined draft
    for (final t in takes) {
      for (final path in {t.clean.path, t.raw.path}) {
        File(path).delete().ignore();
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final reviewing = !recording && !empty;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: 'Discard', icon: const Icon(CupertinoIcons.xmark), onPressed: close),
          title: const Text('Voice note'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: empty ? null : save,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 28),
            child: ListenableBuilder(
              listenable: Listenable.merge([note]),
              builder: (_, _) {
                final at = this.at, playing = note?.playing ?? false, joined = lasting(draft.samples);
                final all = joined > closing ? joined : closing, end = all > at ? all : at, inside = end - at > const Duration(milliseconds: 200);
                Duration by(int seconds) => at + Duration(seconds: seconds);
                String place(Duration d) => '${clock(d < Duration.zero ? Duration.zero : d > end ? end : d)} of ${clock(end)}';
                final status = Semantics(
                  liveRegion: interrupted,
                  child: Text(
                    recording
                        ? 'Recording'
                        : playing
                        ? 'Playing back'
                        : interrupted
                        ? 'Interrupted. What you said so far is kept.'
                        : reviewing
                        ? 'Paused'
                        : 'Ready',
                    style: type.labelMedium?.copyWith(color: recording ? const Color(0xffff3b30) : scheme.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                );
                final heading = [
                  if (widget.prompt case final prompt?)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Text(prompt, maxLines: 3, overflow: TextOverflow.ellipsis, style: type.titleMedium, textAlign: TextAlign.center),
                    ),
                  status,
                  const SizedBox(height: 8),
                ];
                final disc = Semantics(
                  label: 'Recording',
                  value: place(at),
                  slider: reviewing,
                  increasedValue: reviewing ? place(by(5)) : null,
                  decreasedValue: reviewing ? place(by(-5)) : null,
                  onIncrease: reviewing ? () => note?.seek(by(5)) : null,
                  onDecrease: reviewing ? () => note?.seek(by(-5)) : null,
                  child: VoiceDisc(
                    key: grip,
                    loud: loud,
                    at: () => this.at.inMicroseconds / 1e6,
                    length: end.inMicroseconds / 1e6,
                    running: recording || playing,
                    level: recording ? level : null,
                    written: recording ? first + live.length : null,
                    onGrab: grab,
                    onTurn: empty ? null : turn,
                    onRest: rest,
                    onTap: tap,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          clock(at),
                          style: type.headlineMedium?.copyWith(fontWeight: FontWeight.w400, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                        // keeps its room, so the time doesn't jump
                        Text(reviewing && inside ? 'of ${clock(end)}' : '', style: type.bodySmall),
                      ],
                    ),
                  ),
                );
                final controls = [
                  // keeps its room while recording, so nothing jumps when it appears
                  SizedBox(
                    height: 48,
                    child: AnimatedSwitcher(
                      duration: Motion.fadeIn,
                      child: note == null
                          ? null
                          : Row(
                              children: [
                                // as wide as the button, so the bar stays under the middle of the disc
                                const SizedBox(width: 48),
                                Expanded(
                                  child: Listener(onPointerDown: (_) => still(), child: SeekBar(note!)),
                                ),
                                AnimatedOpacity(
                                  opacity: inside ? 1 : 0,
                                  duration: Motion.fadeIn,
                                  child: IconButton(
                                    tooltip: 'Cut off the rest',
                                    onPressed: inside && at > Duration.zero ? cut : null,
                                    icon: const Icon(CupertinoIcons.scissors, size: 22),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _Side(
                        icon: CupertinoIcons.arrow_uturn_left,
                        label: 'Undo',
                        onTap: reviewing && past.isNotEmpty ? undo : null,
                      ),
                      // the one big honey button, swelling a little with your voice while it records
                      Semantics(
                        button: true,
                        label: recording ? 'Pause recording' : 'Record',
                        child: GestureDetector(
                          onTap: recording ? pause : record,
                          child: AnimatedScale(
                            scale: recording ? 1 + .12 * level : 1,
                            duration: const Duration(milliseconds: 90),
                            child: AnimatedContainer(
                              duration: Motion.fadeIn,
                              width: 84,
                              height: 84,
                              decoration: BoxDecoration(
                                color: recording ? const Color(0xffff3b30) : BeeTheme.honey,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: (recording ? const Color(0xffff3b30) : BeeTheme.honey).withValues(alpha: .35),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                              child: Icon(
                                recording ? CupertinoIcons.pause_fill : CupertinoIcons.mic_fill,
                                size: 34,
                                color: recording ? Colors.white : BeeTheme.ink,
                              ),
                            ),
                          ),
                        ),
                      ),
                      _Side(
                        icon: playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                        label: playing ? 'Pause' : 'Play',
                        onTap: reviewing ? play : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    recording
                        ? 'Turn the disc back to say something again.'
                        : reviewing
                        ? inside
                              ? 'Recording now replaces what comes next.'
                              : 'Turn the disc to go back, or record more.'
                        : 'Tap the honey button to record.',
                    style: type.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ];
                return LayoutBuilder(
                  builder: (_, box) => box.maxWidth > box.maxHeight
                      ? Row(
                          children: [
                            Expanded(child: disc),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  child: Column(children: [...heading, ...controls]),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            ...heading,
                            Expanded(child: disc),
                            ...controls,
                          ],
                        ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton.filled(
          tooltip: label,
          onPressed: onTap,
          style: IconButton.styleFrom(
            backgroundColor: scheme.surfaceContainerHigh,
            foregroundColor: scheme.onSurface,
            minimumSize: const Size(56, 56),
          ),
          icon: Icon(icon, size: 22),
        ),
        const SizedBox(height: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
