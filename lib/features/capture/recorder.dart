import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../design/tokens.dart';

String clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Joins 16 kHz mono 16-bit WAV takes into one WAV, the format the on-device models read.
Future<File> joinWav(List<File> takes, File out) async {
  final pcm = BytesBuilder(copy: false);
  for (final take in takes) {
    final bytes = await take.readAsBytes();
    pcm.add(Uint8List.sublistView(bytes, _dataStart(bytes)));
  }
  final data = pcm.takeBytes();
  final header = ByteData(44)
    ..setUint32(0, 0x52494646) // RIFF
    ..setUint32(4, 36 + data.length, Endian.little)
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
    ..setUint32(40, data.length, Endian.little);
  await out.writeAsBytes([...header.buffer.asUint8List(), ...data], flush: true);
  return out;
}

// the samples start after the "data" chunk header, which is byte 44 in a plain WAV
int _dataStart(Uint8List b) {
  for (var i = 12; i + 8 <= b.length; i++) {
    if (b[i] == 0x64 && b[i + 1] == 0x61 && b[i + 2] == 0x74 && b[i + 3] == 0x61) return i + 8;
  }
  return math.min(44, b.length);
}

/// Opens the recording studio and returns the finished voice note, or null when it was discarded.
Future<File?> recordVoice(BuildContext context) =>
    Navigator.of(context).push<File>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const VoiceRecorder()));

/// A full screen for drafting a voice note: record, pause, play back, scrub, undo a take and save.
class VoiceRecorder extends StatefulWidget {
  const VoiceRecorder({super.key});
  @override
  State<VoiceRecorder> createState() => _VoiceRecorderState();
}

class _VoiceRecorderState extends State<VoiceRecorder> {
  final recorder = AudioRecorder();
  final takes = <File>[];
  // loudness bars from 0 to 1, and where each take's bars begin
  final bars = <double>[];
  final starts = <int>[];
  Duration kept = Duration.zero;
  DateTime? since;
  StreamSubscription<Amplitude>? levels;
  Timer? ticker;
  double level = 0;
  bool recording = false, busy = false;

  AudioPlayer? player;
  final subs = <StreamSubscription<Object?>>[];
  File? draft;
  Duration at = Duration.zero;
  bool playing = false;

  Duration get length => kept + (since == null ? Duration.zero : DateTime.now().difference(since!));

  @override
  void initState() {
    super.initState();
    // waits for the page to arrive so the permission prompt doesn't land mid-flight
    Future.delayed(const Duration(milliseconds: 450), () => mounted ? record() : null);
  }

  Future<void> record() async {
    if (busy) return;
    busy = true;
    try {
      await player?.pause();
      if (!await recorder.hasPermission()) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Microphone access is off. You can turn it on in system settings.')),
          );
        }
        return;
      }
      final dir = await getTemporaryDirectory();
      final path = '${dir.path}/bee-take-${DateTime.now().microsecondsSinceEpoch}.wav';
      await recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: path);
      HapticFeedback.mediumImpact();
      starts.add(bars.length);
      levels = recorder.onAmplitudeChanged(const Duration(milliseconds: 70)).listen((a) {
        // decibels from about -50 (quiet room) to 0 (loud) mapped to 0 to 1
        level = ((a.current + 50) / 50).clamp(0.0, 1.0);
        bars.add(level);
      });
      ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => setState(() {}));
      setState(() {
        recording = true;
        since = DateTime.now();
      });
    } finally {
      busy = false;
    }
  }

  // each pause closes a take, so the whole draft can always be played
  Future<void> pause() async {
    if (busy || !recording) return;
    busy = true;
    try {
      levels?.cancel();
      ticker?.cancel();
      final path = await recorder.stop();
      HapticFeedback.lightImpact();
      if (path != null) takes.add(File(path));
      kept = length;
      since = null;
      recording = false;
      level = 0;
      await rebuild();
    } finally {
      busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> rebuild() async {
    await player?.release();
    await draft?.delete().catchError((_) => File(''));
    if (takes.isEmpty) {
      draft = null;
      at = kept = Duration.zero;
      return;
    }
    final dir = await getTemporaryDirectory();
    draft = await joinWav(takes, File('${dir.path}/bee-draft-${DateTime.now().microsecondsSinceEpoch}.wav'));
    // 16 kHz mono 16-bit is 32,000 bytes a second after the 44-byte header
    kept = Duration(milliseconds: ((await draft!.length() - 44) / 32).round());
    if (at > kept) at = Duration.zero;
  }

  Future<void> play() async {
    if (draft == null || recording) return;
    final p = player ??= _player();
    if (playing) return p.pause();
    if (at >= kept - const Duration(milliseconds: 100)) at = Duration.zero;
    await p.play(DeviceFileSource(draft!.path), position: at);
  }

  AudioPlayer _player() {
    final p = AudioPlayer();
    subs
      ..add(p.onPositionChanged.listen((d) => setState(() => at = d)))
      ..add(p.onPlayerStateChanged.listen((s) => setState(() => playing = s == PlayerState.playing)))
      ..add(p.onPlayerComplete.listen((_) => setState(() => at = kept)));
    return p;
  }

  void seek(double fraction) {
    if (recording || draft == null) return;
    at = kept * fraction.clamp(0.0, 1.0);
    player?.seek(at);
    setState(() {});
  }

  Future<void> undo() async {
    if (busy || recording || takes.isEmpty) return;
    HapticFeedback.selectionClick();
    await takes.removeLast().delete().catchError((_) => File(''));
    bars.removeRange(starts.removeLast(), bars.length);
    await rebuild();
    if (mounted) setState(() {});
  }

  Future<void> save() async {
    if (recording) await pause();
    if (draft == null || !mounted) return;
    Navigator.pop(context, draft);
  }

  Future<void> close() async {
    if (takes.isNotEmpty || recording) {
      final drop = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Discard this voice note?'),
          content: const Text('The recording will be deleted.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep recording')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Discard')),
          ],
        ),
      );
      if (drop != true || !mounted) return;
      await draft?.delete().catchError((_) => File(''));
      draft = null;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    levels?.cancel();
    ticker?.cancel();
    for (final s in subs) {
      s.cancel();
    }
    player?.dispose();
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
    final reviewing = !recording && draft != null;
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
                onPressed: takes.isEmpty && !recording ? null : save,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                child: const Text('Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              children: [
                const Spacer(),
                Text(
                  recording ? 'Recording' : reviewing ? (playing ? 'Playing back' : 'Paused') : 'Getting ready',
                  style: type.labelMedium?.copyWith(color: recording ? const Color(0xffff3b30) : scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                Text(
                  clock(reviewing ? at : length),
                  style: type.displaySmall?.copyWith(fontSize: 56, fontWeight: FontWeight.w300, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                if (reviewing)
                  Text('of ${clock(kept)}', style: type.bodySmall),
                const SizedBox(height: 28),
                Semantics(
                  label: reviewing ? 'Voice note, drag to move through it' : 'Recording level',
                  child: LayoutBuilder(
                    builder: (_, box) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (d) => seek(d.localPosition.dx / box.maxWidth),
                    onHorizontalDragUpdate: (d) => seek(d.localPosition.dx / box.maxWidth),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _Wave(
                          bars,
                          live: recording,
                          played: reviewing && kept.inMilliseconds > 0 ? at.inMilliseconds / kept.inMilliseconds : null,
                          on: BeeTheme.honey,
                          off: scheme.onSurface.withValues(alpha: .16),
                          head: BeeTheme.honey,
                        ),
                      ),
                    ),
                  ),
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Side(
                      icon: CupertinoIcons.arrow_uturn_left,
                      label: 'Undo take',
                      onTap: reviewing && takes.isNotEmpty ? undo : null,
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
                          child: Container(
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
                      : takes.isEmpty
                      ? 'Tap the honey button to record.'
                      : 'Tap the honey button to add more.',
                  style: type.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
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

/// Loudness bars: the newest ones while recording, the whole note fitted to the width while reviewing.
class _Wave extends CustomPainter {
  _Wave(this.bars, {required this.live, required this.played, required this.on, required this.off, required this.head})
    : count = bars.length;
  final List<double> bars;
  final bool live;
  final double? played;
  final Color on, off, head;
  // the list grows in place, so its length when painted tells when there is something new to draw
  final int count;

  @override
  void paint(Canvas canvas, Size size) {
    const pitch = 5.0, width = 3.0;
    final slots = (size.width / pitch).floor();
    final List<double> shown;
    if (live || bars.length <= slots) {
      shown = bars.length > slots ? bars.sublist(bars.length - slots) : bars;
    } else {
      // fit the whole note: each slot shows the loudest moment it covers
      shown = [
        for (var i = 0; i < slots; i++)
          bars.sublist(i * bars.length ~/ slots, math.max(i * bars.length ~/ slots + 1, (i + 1) * bars.length ~/ slots)).reduce(math.max),
      ];
    }
    final mid = size.height / 2;
    final paint = Paint()
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    // live bars scroll in from the right, a finished note spreads across the whole width
    final step = live || shown.isEmpty ? pitch : size.width / shown.length;
    final left = live ? size.width - shown.length * pitch : 0.0;
    for (var i = 0; i < shown.length; i++) {
      final x = left + i * step + width / 2;
      final h = math.max(3.0, shown[i] * size.height * .9) / 2;
      paint.color = live || played == null || i / shown.length <= played! ? on : off;
      canvas.drawLine(Offset(x, mid - h), Offset(x, mid + h), paint);
    }
    if (played case final p? when !live) {
      final x = p * size.width;
      canvas.drawLine(Offset(x, 6), Offset(x, size.height - 6), Paint()..color = head..strokeWidth = 3..strokeCap = StrokeCap.round);
      canvas.drawCircle(Offset(x, 6), 6, Paint()..color = head);
    }
    if (bars.isEmpty) {
      canvas.drawLine(Offset(0, mid), Offset(size.width, mid), Paint()..color = off..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.count != bars.length || old.played != played || old.live != live || old.on != on;
}
