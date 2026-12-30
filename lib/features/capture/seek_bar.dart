import 'package:material_ui/material_ui.dart';

import '../../design/tokens.dart';
import 'playback.dart';
import 'recorder.dart' show clock;

/// Shows how far [note] has played, and moves through it.
class SeekBar extends StatelessWidget {
  const SeekBar(this.note, {super.key, this.compact = false});
  final Playback note;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: note,
    builder: (context, _) {
      final Playback(:at, :length) = note;
      final total = length.inMilliseconds.toDouble();
      return SliderTheme(
        data: SliderTheme.of(context).copyWith(
          trackHeight: 4,
          thumbColor: BeeTheme.honey,
          // the track has to show against the card before anything has played
          inactiveTrackColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: .14),
          thumbShape: RoundSliderThumbShape(enabledThumbRadius: compact ? 5 : 7, elevation: 0, pressedElevation: 0),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        ),
        child: Slider(
          value: total == 0 ? 0 : at.inMilliseconds.clamp(0, total).toDouble(),
          max: total == 0 ? 1 : total,
          semanticFormatterCallback: (_) => '${clock(at)} of ${clock(length)}',
          onChanged: total == 0 ? null : (v) => note.drag(Duration(milliseconds: v.round())),
          onChangeEnd: (_) => note.drop(),
        ),
      );
    },
  );
}
