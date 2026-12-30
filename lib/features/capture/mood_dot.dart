import 'package:material_ui/material_ui.dart';

import '../../core/emotions.dart';
import '../honeycomb/comb_index.dart' show moodTint;

/// The colour of a mood as a dot, split into slices when it holds several feelings.
class MoodDot extends StatelessWidget {
  const MoodDot(this.mood, {super.key, required this.radius, this.child});
  final String mood;
  final double radius;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final tints = {for (final f in feelingsOf(mood)) moodTint(f)}.toList();
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tints.first,
        gradient: tints.length == 1
            ? null
            : SweepGradient(
                // each colour starts exactly where the last one ends
                colors: [for (final t in tints) ...[t, t]],
                stops: [for (var i = 0; i < tints.length; i++) ...[i / tints.length, (i + 1) / tints.length]],
              ),
      ),
      child: child,
    );
  }
}
