import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import 'recorder.dart';

export 'recorder.dart' show clock, playAlone, recordVoice;

/// The honey voice-note button beside [idle]; it opens the recording studio and hands back what was kept.
class RecordBar extends StatelessWidget {
  const RecordBar({super.key, required this.done, required this.idle});
  final Future<void> Function(File recording) done;
  final Widget idle;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: idle),
      const SizedBox(width: 8),
      // voice is a first-class way to journal, so it gets the one honey button on the bar
      FilledButton.icon(
        onPressed: () async {
          final file = await recordVoice(context);
          if (file == null) return;
          try {
            await done(file);
          } catch (_) {
            if (context.mounted) sayNotSaved(context);
          }
        },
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
  );
}

void sayNotSaved(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
  const SnackBar(content: Text('Couldn’t save the voice note. Check that this phone has free space.')),
);

/// Plays a voice note with pause and seeking, and unless [compact] ten-second skips and speed too.
class VoicePlayer extends StatefulWidget {
  const VoicePlayer({super.key, required this.file, this.compact = false});
  final File file;
  final bool compact;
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

  static const speeds = [1.0, 1.25, 1.5, 2.0];
  double speed = 1;

  // the player is made on first use, so showing a voice note costs nothing
  Future<AudioPlayer> ready() async {
    if (player case final p?) return p;
    // keeps the note loaded at its end, so it can be played again
    final p = player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
    subs
      ..add(p.onPositionChanged.listen((d) => setState(() => at = d)))
      ..add(p.onDurationChanged.listen((d) => setState(() => length = d)))
      ..add(p.onPlayerStateChanged.listen((s) => setState(() => playing = s == PlayerState.playing)))
      ..add(p.onPlayerComplete.listen((_) => setState(() => at = Duration.zero)));
    await p.setSource(DeviceFileSource(widget.file.path));
    await p.setPlaybackRate(speed);
    if (at > Duration.zero) await p.seek(at);
    return p;
  }

  Future<void> toggle() async {
    final p = await ready();
    if (playing) return p.pause();
    await playAlone(p);
    await p.resume();
  }

  Future<void> seek(Duration to) async {
    setState(() => at = to < Duration.zero ? Duration.zero : (to > length ? length : to));
    await player?.seek(at).catchError((_) {});
  }

  Future<void> faster() async {
    setState(() => speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length]);
    await player?.setPlaybackRate(speed);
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
    final time = type.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final total = length.inMilliseconds.toDouble();
    final play = IconButton(
      tooltip: playing ? 'Pause' : 'Play voice note',
      onPressed: toggle,
      icon: Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, color: scheme.onSurface),
    );
    final track = Expanded(
      child: SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 4,
          thumbColor: BeeTheme.honey,
          // the track has to show against the card before anything has played
          inactiveTrackColor: scheme.onSurface.withValues(alpha: .14),
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: widget.compact ? 5 : 7, elevation: 0, pressedElevation: 0),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        ),
        child: Slider(
          value: total == 0 ? 0 : at.inMilliseconds.clamp(0, total).toDouble(),
          max: total == 0 ? 1 : total,
          semanticFormatterCallback: (_) => '${clock(at)} of ${clock(length)}',
          onChanged: total == 0 ? null : (v) => seek(Duration(milliseconds: v.round())),
        ),
      ),
    );
    if (widget.compact) {
      return Row(
        children: [
          play,
          track,
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: Text(clock(at > Duration.zero ? at : length), style: time),
          ),
        ],
      );
    }
    Widget skip(String label, IconData icon, int seconds) => IconButton(
      tooltip: label,
      onPressed: () => seek(at + Duration(seconds: seconds)),
      icon: Icon(icon, size: 22, color: scheme.onSurface),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 8),
                Text(clock(at), style: time),
                track,
                Text(clock(length), style: time),
                const SizedBox(width: 8),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // the same width as the speed button keeps play in the middle
                const SizedBox(width: 56),
                const Spacer(),
                skip('Back 10 seconds', CupertinoIcons.gobackward_10, -10),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: playing ? 'Pause' : 'Play voice note',
                  onPressed: toggle,
                  style: IconButton.styleFrom(
                    backgroundColor: BeeTheme.honey,
                    foregroundColor: BeeTheme.ink,
                    minimumSize: const Size(52, 52),
                  ),
                  icon: Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 24),
                ),
                const SizedBox(width: 8),
                skip('Forward 10 seconds', CupertinoIcons.goforward_10, 10),
                const Spacer(),
                SizedBox(
                  width: 56,
                  child: TextButton(
                    onPressed: faster,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      foregroundColor: scheme.onSurface,
                      textStyle: type.titleSmall,
                    ),
                    child: Text('${speed == speed.roundToDouble() ? speed.round() : speed}×', semanticsLabel: 'Speed $speed times'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The voice notes of one entry, loaded once and played in place in a list.
class EntryVoices extends StatefulWidget {
  const EntryVoices({super.key, required this.load});
  final Future<List<File>> Function() load;
  @override
  State<EntryVoices> createState() => _EntryVoicesState();
}

class _EntryVoicesState extends State<EntryVoices> {
  late final files = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<File>>(
    future: files,
    builder: (_, got) => Column(
      children: [for (final f in got.data ?? const <File>[]) VoicePlayer(key: ValueKey(f.path), file: f, compact: true)],
    ),
  );
}
