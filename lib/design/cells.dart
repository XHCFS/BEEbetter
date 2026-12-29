import 'package:material_ui/material_ui.dart';

import 'hexagon.dart';
import 'tokens.dart';

/// Three cells that fill one by one as the first entries are written.
class HoneyCells extends StatelessWidget {
  const HoneyCells({super.key, required this.filled});
  final int filled;
  @override
  Widget build(BuildContext context) {
    Widget cell(int i) => ClipPath(
      clipper: const _HexClip(),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutBack,
        width: 34,
        height: 38,
        color: BeeTheme.honey.withValues(alpha: i < filled ? 1 : 0.18),
      ),
    );
    return Column(
      children: [
        cell(0),
        Transform.translate(
          offset: const Offset(0, -8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [cell(1), const SizedBox(width: 4), cell(2)]),
        ),
      ],
    );
  }
}

class _HexClip extends CustomClipper<Path> {
  const _HexClip();
  @override
  Path getClip(Size size) => hexPath(size, 0);
  @override
  bool shouldReclip(_HexClip old) => false;
}
