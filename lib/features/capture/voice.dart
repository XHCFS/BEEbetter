import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../design/tokens.dart';

String clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// The microphone button, and while recording a bar with the time, a live level and stop.
/// Records 16 kHz mono WAV, the format the on-device mood and transcription models read.
class RecordBar extends StatefulWidget {
  const RecordBar({super.key, required this.done, required this.idle, this.autoStart = false});
  final Future<void> Function(File recording) done;
  final Widget idle;

  /// Starts recording as soon as the bar appears, for entries begun by voice.
  final bool autoStart;
  @override
  State<RecordBar> createState() => _RecordBarState();
}

class _RecordBarState extends State<RecordBar> {
  // made on the first tap, so opening the editor never touches the microphone
  AudioRecorder? recorder;
  StreamSubscription<Amplitude>? levels;
  Timer? ticker;
  DateTime? started;
  double level = 0;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    // wait for the opening animation so the permission prompt doesn't land mid-flight
    if (widget.autoStart) Future.delayed(const Duration(milliseconds: 450), () => mounted ? start() : null);
  }

  Future<void> start() async {
    final recorder = this.recorder ??= AudioRecorder();
    if (!await recorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone access is off. You can turn it on in system settings.')),
        );
      }
      return;
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/bee-${DateTime.now().microsecondsSinceEpoch}.wav';
    await recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: path);
    levels = recorder.onAmplitudeChanged(const Duration(milliseconds: 80)).listen(
      // decibels from about -50 (quiet room) to 0 (loud) mapped to 0 to 1
      (a) => setState(() => level = ((a.current + 50) / 50).clamp(0, 1)),
    );
    ticker = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    setState(() => started = DateTime.now());
  }

  Future<void> stop({bool keep = true}) async {
    levels?.cancel();
    ticker?.cancel();
    setState(() => saving = keep);
    try {
      if (!keep) {
        await recorder!.cancel();
        return;
      }
      final path = await recorder!.stop();
      if (path != null) await widget.done(File(path));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Couldn’t save the recording. Try again.')));
      }
    } finally {
      if (mounted) {
        setState(() {
          started = null;
          saving = false;
        });
      }
    }
  }

  @override
  void dispose() {
    levels?.cancel();
    ticker?.cancel();
    recorder?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final on = started != null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: !on
          ? Row(
              key: const ValueKey('idle'),
              children: [
                Expanded(child: widget.idle),
                const SizedBox(width: 8),
                // voice is a first-class way to journal, so it gets the one honey button on the bar
                FilledButton.icon(
                  onPressed: start,
                  style: FilledButton.styleFrom(
                    backgroundColor: BeeTheme.honey,
                    foregroundColor: BeeTheme.ink,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  icon: const Icon(CupertinoIcons.mic_fill, size: 18),
                  label: const Text('Voice note'),
                ),
              ],
            )
          : Row(
              key: const ValueKey('recording'),
              children: [
                IconButton(
                  tooltip: 'Discard recording',
                  onPressed: saving ? null : () => stop(keep: false),
                  icon: const Icon(CupertinoIcons.trash),
                ),
                const Icon(CupertinoIcons.circle_fill, size: 10, color: Color(0xffff3b30)),
                const SizedBox(width: 8),
                Text(
                  clock(DateTime.now().difference(started!)),
                  style: type.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Semantics(
                    label: 'Recording level',
                    child: Row(
                      children: [
                        for (var i = 0; i < 12; i++)
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 80),
                              margin: const EdgeInsets.symmetric(horizontal: 1.5),
                              height: 4 + 24 * level * (1 - (i - 5.5).abs() / 8),
                              decoration: BoxDecoration(color: BeeTheme.honey, borderRadius: BorderRadius.circular(2)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.filled(
                  tooltip: 'Stop recording',
                  style: IconButton.styleFrom(backgroundColor: const Color(0xffff3b30), foregroundColor: Colors.white),
                  onPressed: saving ? null : stop,
                  icon: saving
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(CupertinoIcons.stop_fill, size: 18),
                ),
              ],
            ),
    );
  }
}

/// Plays an entry's voice note: one button, a progress line and the time left.
class VoicePlayer extends StatefulWidget {
  const VoicePlayer({super.key, required this.file});
  final File file;
  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  AudioPlayer? player;
  final subs = <StreamSubscription<Object?>>[];
  // 16 kHz mono 16-bit audio is 32,000 bytes a second after the 44-byte header
  late Duration length = Duration(
    milliseconds: widget.file.existsSync() ? ((widget.file.lengthSync() - 44).clamp(0, 1 << 40) / 32).round() : 0,
  );
  Duration at = Duration.zero;
  bool playing = false;

  // the player starts on the first tap, so showing a voice note costs nothing
  Future<void> toggle() async {
    if (player case final p?) return playing ? p.pause() : p.resume();
    final p = player = AudioPlayer();
    subs
      ..add(p.onPositionChanged.listen((d) => setState(() => at = d)))
      ..add(p.onDurationChanged.listen((d) => setState(() => length = d)))
      ..add(p.onPlayerStateChanged.listen((s) => setState(() => playing = s == PlayerState.playing)))
      ..add(p.onPlayerComplete.listen((_) => setState(() => at = Duration.zero)));
    await p.play(DeviceFileSource(widget.file.path));
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
        child: Row(
          children: [
            IconButton(
              tooltip: playing ? 'Pause' : 'Play voice note',
              onPressed: toggle,
              icon: Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: scheme.onSurface),
            ),
            Expanded(
              child: LinearProgressIndicator(
                value: length.inMilliseconds == 0 ? 0 : at.inMilliseconds / length.inMilliseconds,
                semanticsLabel: 'Voice note position',
                // the track has to show against the card before anything has played
                color: BeeTheme.honey,
                backgroundColor: scheme.onSurface.withValues(alpha: .14),
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              clock(length - at),
              style: type.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          ],
        ),
      ),
    );
  }
}
