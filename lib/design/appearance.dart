import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/prefs.dart';
import 'motion.dart';

class Appearance extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final mode = ThemeMode.values.asNameMap()[ref.read(prefsProvider).read('theme')] ?? ThemeMode.system;
    // a choice made before Android was told about it
    if (mode != ThemeMode.system) _launchIn(mode);
    return mode;
  }

  // Android draws the launch screen before the app runs, so it has to know the choice itself
  void _launchIn(ThemeMode mode) =>
      unawaited(const MethodChannel('beebetter/screen').invokeMethod<void>('theme', mode.name).catchError((_) {}));

  void select(ThemeMode mode) {
    state = mode;
    _launchIn(mode);
    ref.read(prefsProvider).write('theme', mode.name);
  }
}

final appearanceProvider = NotifierProvider<Appearance, ThemeMode>(
  Appearance.new,
);

/// Fades a picture of the old theme away over the new one.
class ThemeFade extends ConsumerStatefulWidget {
  const ThemeFade({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<ThemeFade> createState() => _ThemeFadeState();
}

class _ThemeFadeState extends ConsumerState<ThemeFade> with SingleTickerProviderStateMixin {
  final page = GlobalKey();
  late final fade = AnimationController(vsync: this, duration: Motion.settle)
    ..addStatusListener((s) {
      if (s.isCompleted) setState(clear);
    });
  ui.Image? before;

  void clear() {
    before?.dispose();
    before = null;
  }

  @override
  void dispose() {
    fade.dispose();
    clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(appearanceProvider, (_, _) {
      final seen = page.currentContext?.findRenderObject();
      if (seen is! RenderRepaintBoundary) return;
      setState(() {
        clear();
        before = seen.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(context));
      });
      fade.forward(from: 0);
    });
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: page, child: widget.child),
        if (before case final old?)
          IgnorePointer(
            child: FadeTransition(opacity: ReverseAnimation(fade), child: RawImage(image: old, fit: BoxFit.fill)),
          ),
      ],
    );
  }
}
