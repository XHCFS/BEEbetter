import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'hexagon.dart';
import 'motion.dart';
import 'press.dart';
import 'tokens.dart';

class HexClip extends CustomClipper<Path> {
  const HexClip();
  @override
  Path getClip(Size size) => hexPath(size, 0);
  @override
  bool shouldReclip(HexClip old) => false;
}

/// One cell of a hive: layers of colour, the first one at the top, with [child] over them.
/// The honey rises when the cell first appears and whenever its level changes.
class HexCell extends StatelessWidget {
  const HexCell({super.key, this.layers = const [], this.level = 1, this.base, this.label, this.onTap, this.child});

  /// The colours and how much of the filled part each one takes.
  final List<(Color, int)> layers;

  /// How full the cell is, from 0 to 1.
  final double level;
  final Color? base;

  /// What a screen reader says in place of the child.
  final String? label;
  final void Function(BuildContext source)? onTap;
  final Widget? child;

  /// A cell of plain honey.
  static const honey = [(BeeTheme.honey, 1)];

  /// The layers with soft edges, as if they had settled.
  LinearGradient get _settled {
    final all = layers.fold(0, (n, l) => n + l.$2);
    final colors = <Color>[], stops = <double>[];
    var top = 0;
    for (final (color, share) in layers) {
      colors.addAll([color, color]);
      stops.addAll([(top + share * .3) / all, (top + share * .7) / all]);
      top += share;
    }
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors, stops: stops);
  }

  @override
  Widget build(BuildContext context) {
    Widget cell([BuildContext? source]) => ClipPath(
      clipper: const HexClip(),
      child: ColoredBox(
        color: base ?? Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (layers.isNotEmpty)
              TweenAnimationBuilder(
                // a page built out of sight waits with it until it is seen
                tween: Tween(begin: 0.0, end: TickerMode.valuesOf(context).enabled ? level : 0.0),
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.pour,
                curve: Curves.easeOutCubic,
                builder: (_, t, honey) => FractionallySizedBox(alignment: Alignment.bottomCenter, heightFactor: t, child: honey),
                child: DecoratedBox(decoration: BoxDecoration(gradient: _settled)),
              ),
            if (child != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                  child: FittedBox(fit: BoxFit.scaleDown, child: child),
                ),
              ),
            if (source != null) Material(type: MaterialType.transparency, child: InkWell(onTap: () => onTap!(source))),
          ],
        ),
      ),
    );
    if (onTap == null) return Semantics(label: label, excludeSemantics: label != null, child: cell());
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: label != null,
      onTap: () => onTap!(context),
      child: Press(builder: cell),
    );
  }
}

/// Rows of cells that interlock like a comb. Rows of one length shift by half a cell in turn,
/// and rows of different lengths are centred.
class Hive extends StatelessWidget {
  const Hive({super.key, required this.rows, this.widest = double.infinity, this.gap = 4});
  final List<List<Widget>> rows;

  /// The most one cell may grow to.
  final double widest;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, room) {
      final most = rows.map((r) => r.length).reduce(math.max);
      final shifted = rows.length > 1 && rows.every((r) => r.length == most);
      final across = most + (shifted ? .5 : 0);
      final w = math.min(widest, (room.maxWidth + gap) / across - gap);
      final h = w * 2 / math.sqrt(3), step = h * .75 + gap * .87;
      final left = (room.maxWidth - across * (w + gap) + gap) / 2;
      return SizedBox(
        height: step * (rows.length - 1) + h,
        // row by row, as the rows overlap and would otherwise be mixed
        child: FocusTraversalGroup(
          policy: WidgetOrderTraversalPolicy(),
          child: Stack(
            children: [
              for (final (y, row) in rows.indexed)
                for (final (x, cell) in row.indexed)
                  Positioned(
                    left: left + (x + (shifted ? y % 2 / 2 : (most - row.length) / 2)) * (w + gap),
                    top: y * step,
                    width: w,
                    height: h,
                    child: cell,
                  ),
            ],
          ),
        ),
      );
    },
  );
}
