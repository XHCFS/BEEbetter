import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback, MethodChannel;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../design/motion.dart';
import '../../design/tokens.dart';
import 'playback.dart';

String clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Joins 16 kHz mono 16-bit WAV takes into one WAV, the format the on-device models read.
/// Audio is copied straight from file to file, so a long note never sits in memory.
Future<File> joinWav(List<File> takes, File out) async {
  final parts = [for (final t in takes) (t, await _dataStart(t), await t.length())];
  final size = parts.fold(0, (sum, p) => sum + p.$3 - p.$2);
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + size, Endian.little)
    ..setUint32(8, 0x57415645) // WAVE
    ..setUint32(12, 0x666d7420) // fmt
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, 16000, Endian.little)
    ..setUint32(28, 32000, Endian.little) // bytes a second
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little)
    ..setUint32(36, 0x64617461) // data
    ..setUint32(40, size, Endian.little);
  final sink = out.openWrite()..add(header.buffer.asUint8List());
  try {
    for (final (take, start, _) in parts) {
      await sink.addStream(take.openRead(start));
    }
  } finally {
    await sink.close();
  }
  return out;
}

// the samples start after the "data" chunk header, which is byte 44 in a plain WAV
Future<int> _dataStart(File take) async {
  final b = [for (final part in await take.openRead(0, 512).toList()) ...part];
  for (var i = 12; i + 8 <= b.length; i++) {
    if (b[i] == 0x64 && b[i + 1] == 0x61 && b[i + 2] == 0x74 && b[i + 3] == 0x61) return i + 8;
  }
  return math.min(44, b.length);
}

// Android turns the microphone off with the screen, so the screen stays on while recording
void _keepScreenOn(bool on) =>
    unawaited(const MethodChannel('beebetter/screen').invokeMethod<void>('keepOn', on).catchError((_) {}));

/// Opens the recording studio and returns the finished voice note, or null when it was discarded.
Future<File?> recordVoice(BuildContext context) =>
    Navigator.of(context).push<File>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const VoiceRecorder()));

/// A full screen for drafting a voice note: record, pause, play back, scrub, undo a take and save.
class VoiceRecorder extends StatefulWidget {
  const VoiceRecorder({super.key});
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> with SingleTickerProviderStateMixin {
  final recorder = AudioRecorder();
  final takes = <File>[];
  // loudness bars from 0 to 1, and where each take's bars begin
  final bars = <double>[];
  final starts = <int>[];
  Duration kept = Duration.zero;
  DateTime? since;
  StreamSubscription<Amplitude>? levels;
  double level = 0;

  // how many bars have scrolled in, in fractions, so the wave glides between two measurements
  final scrolled = ValueNotifier(0.0);
  late final Ticker ticker = createTicker((now) {
    final step = (now - ticked).inMicroseconds / (_beat.inMicroseconds);
    ticked = now;
    final next = scrolled.value + step;
    scrolled.value = next + (bars.length - next) * .06;
  });
  Duration ticked = Duration.zero;
  static const _beat = Duration(milliseconds: 70);
  bool recording = false, leaving = false;
  // the one start, pause or undo in flight, which saving waits for
  Future<void>? work;
  late final AppLifecycleListener lifecycle;

  // the whole draft, ready to play while paused
  Playback? note;

  Duration get length => kept + (since == null ? Duration.zero : DateTime.now().difference(since!));

  @override
  void initState() {
    super.initState();
    // another app or a call can take the microphone, so what was said so far is closed safely
    lifecycle = AppLifecycleListener(onHide: () async {
      await work;
      await pause();
    });
    // waits for the page to arrive so the permission prompt doesn't land mid-flight
    Future.delayed(const Duration(milliseconds: 450), () => mounted ? record() : null);
  }

  Future<void> once(Future<void> Function() action) => work ??= () async {
    try {
      await action();
    } catch (_) {
      say('The microphone stopped unexpectedly. What you recorded so far is kept.');
    } finally {
      work = null;
      if (mounted) setState(() {});
    }
  }();

  void say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> record() => once(() async {
    if (recording) return;
    await playAlone(null);
    if (!await recorder.hasPermission()) {
      return say('Microphone access is off. You can turn it on in system settings.');
    }
    final dir = await getTemporaryDirectory();
    if (!mounted) return;
    final path = '${dir.path}/bee-take-${DateTime.now().microsecondsSinceEpoch}.wav';
    await recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: path);
    if (!mounted) return;
    _keepScreenOn(true);
    HapticFeedback.mediumImpact();
    starts.add(bars.length);
    levels = recorder.onAmplitudeChanged(_beat).listen((a) {
      // decibels from about -50 (quiet room) to 0 (loud) mapped to 0 to 1
      level = ((a.current + 50) / 50).clamp(0.0, 1.0);
      bars.add(level);
    });
    scrolled.value = bars.length.toDouble();
    ticked = Duration.zero;
    unawaited(ticker.start());
    recording = true;
    since = DateTime.now();
  });

  // each pause closes a take, so the whole draft can always be played
  Future<void> pause() => once(() async {
    if (!recording) return;
    final before = kept;
    kept = length;
    since = null;
    recording = false;
    level = 0;
    levels?.cancel();
    ticker.stop();
    _keepScreenOn(false);
    if (mounted) setState(() {});
    String? path;
    try {
      path = await recorder.stop();
    } finally {
      // without a take there is nothing to undo, play or save
      if (path == null) {
        bars.removeRange(starts.removeLast(), bars.length);
        kept = before;
      }
    }
    HapticFeedback.lightImpact();
    if (path != null) takes.add(File(path));
    await rebuild();
  });

  Future<void> rebuild() async {
    // let go first, so a full phone can't leave the old draft playing
    final old = note;
    note = null;
    old?.dispose();
    await old?.file.delete().catchError((_) => old.file);
    if (takes.isEmpty) {
      kept = Duration.zero;
    } else {
      final dir = await getTemporaryDirectory();
      final next = await joinWav(takes, File('${dir.path}/bee-draft-${DateTime.now().microsecondsSinceEpoch}.wav'));
      // 16 kHz mono 16-bit is 32,000 bytes a second after the 44-byte header
      kept = Duration(milliseconds: ((await next.length() - 44) / 32).round());
      // rests at the end like the recording just did, and playing from there starts at the top
      note = Playback(next, kept, at: kept, restAtEnd: true);
    }
  }

  // the pause just tapped may still be closing its take
  Future<void> play() async {
    await work;
    if (!recording) await note?.toggle();
  }

  Future<void> undo() => once(() async {
    if (recording || takes.isEmpty) return;
    HapticFeedback.selectionClick();
    final last = takes.removeLast();
    bars.removeRange(starts.removeLast(), bars.length);
    await rebuild();
    await last.delete().catchError((_) => last);
  });

  Future<void> save() async {
    if (leaving) return;
    leaving = true;
    await work;
    await pause();
    // joining can fail on a full phone, and works again once there is room
    if (note == null && takes.isNotEmpty) {
      try {
        await rebuild();
      } catch (_) {
        say('Couldn’t put the recording together. Free some space, then tap Save again.');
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
    if (takes.isNotEmpty || recording) {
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
    lifecycle.dispose();
    _keepScreenOn(false);
    levels?.cancel();
    ticker.dispose();
    scrolled.dispose();
    note?.dispose();
    recorder.dispose();
    // takes live on only inside the joined draft
    for (final t in takes) {
      t.delete().catchError((_) => t);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = Theme.of(context).textTheme;
    final reviewing = !recording && starts.isNotEmpty;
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
                onPressed: starts.isEmpty ? null : save,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: ListenableBuilder(
              listenable: Listenable.merge([scrolled, note]),
              builder: (_, _) {
                final at = note?.at ?? kept, playing = note?.playing ?? false;
                return Column(
                  children: [
                    const Spacer(),
                    Text(
                      recording ? 'Recording' : reviewing ? (playing ? 'Playing back' : 'Paused') : 'Ready',
                      style: type.labelMedium?.copyWith(color: recording ? const Color(0xffff3b30) : scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      clock(reviewing ? at : length),
                      style: type.displaySmall?.copyWith(fontSize: 56, fontWeight: FontWeight.w300, fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                    // keeps its room at the end, so the page doesn't jump
                    Text(reviewing && at < kept ? 'of ${clock(kept)}' : '', style: type.bodySmall),
                    const SizedBox(height: 28),
                    Semantics(
                      label: reviewing ? 'Voice note, drag to move through it' : 'Recording level',
                      child: LayoutBuilder(
                        builder: (_, box) {
                          void drag(Offset to) => note?.drag(kept * (to.dx / box.maxWidth).clamp(0.0, 1.0));
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => drag(d.localPosition),
                            onTapUp: (_) => note?.drop(),
                            onTapCancel: () => note?.drop(),
                            onHorizontalDragUpdate: (d) => drag(d.localPosition),
                            onHorizontalDragEnd: (_) => note?.drop(),
                            child: SizedBox(
                              height: 150,
                              // the scrolling wave melts into the whole note once it is paused
                              child: AnimatedSwitcher(
                                duration: Motion.fadeIn,
                                child: CustomPaint(
                                  key: ValueKey(recording),
                                  size: Size.infinite,
                                  painter: _Wave(
                                    bars,
                                    scrolled: recording ? scrolled.value : null,
                                    played: reviewing && kept > Duration.zero ? at.inMicroseconds / kept.inMicroseconds : null,
                                    on: BeeTheme.honey,
                                    off: scheme.onSurface.withValues(alpha: .16),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const Spacer(),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        _Side(
                          icon: CupertinoIcons.arrow_uturn_left,
                          label: 'Undo take',
                          onTap: reviewing ? undo : null,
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
                          ? 'Tap to pause. You can listen back and carry on.'
                          : reviewing
                          ? 'Tap the honey button to add more.'
                          : 'Tap the honey button to record.',
                      style: type.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                  ],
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

/// Loudness bars: the newest ones gliding in from the right while recording, the whole note fitted to the width while reviewing.
class _Wave extends CustomPainter {
  _Wave(this.bars, {required this.scrolled, required this.played, required this.on, required this.off})
    : count = bars.length;
  final List<double> bars;

  /// How many bars have come in while recording, in fractions, null while reviewing.
  final double? scrolled;
  final double? played;
  final Color on, off;
  // the list grows in place, so its length when painted tells when there is something new to draw
  final int count;

  static const _pitch = 5.0, _width = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final paint = Paint()
      ..strokeWidth = _width
      ..strokeCap = StrokeCap.round;
    void bar(double x, double loud) {
      final h = math.max(3.0, loud * size.height * .9) / 2;
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
    }

    if (bars.isEmpty) {
      canvas.drawLine(Offset(0, mid), Offset(size.width, mid), Paint()..color = off..strokeWidth = 2);
      return;
    }
    if (scrolled case final now?) {
      canvas.clipRect(Offset.zero & size);
      paint.color = on;
      // the newest bar starts at the right edge
      for (var i = bars.length - 1; i >= 0; i--) {
        final x = size.width - (now - 1 - i) * _pitch;
        if (x < -_width) break;
        bar(x, bars[i]);
      }
      return;
    }
    // fit the whole note: each slot shows the loudest moment it covers
    final slots = math.min(bars.length, (size.width / _pitch).floor());
    final p = played ?? 1;
    for (var i = 0; i < slots; i++) {
      final from = i * bars.length ~/ slots, to = math.max(from + 1, (i + 1) * bars.length ~/ slots);
      // each bar fills as the line crosses it instead of switching at once
      paint.color = Color.lerp(off, on, (p * slots - i).clamp(0.0, 1.0))!;
      bar(i * size.width / slots + _width / 2, bars.sublist(from, to).reduce(math.max));
    }
    final x = p * size.width;
    final head = Paint()
      ..color = on
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x, 6), Offset(x, size.height - 6), head);
    canvas.drawCircle(Offset(x, 6), 6, head);
  }

  @override
  bool shouldRepaint(_Wave old) => old.count != bars.length || old.played != played || old.scrolled != scrolled || old.on != on;
}
