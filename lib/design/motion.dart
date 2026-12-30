import 'package:flutter/animation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:material_ui/material_ui.dart' show ChipAnimationStyle;

/// Unit mass. Responses target the first visually settled frame, not the
/// asymptotic end of the spring.
abstract final class Motion {
  /// Chips turn from dark to light in one step: faded, their label would vanish halfway.
  static final chip = ChipAnimationStyle(selectAnimation: const AnimationStyle(duration: Duration.zero));
  static final snappy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 900,
    ratio: .86,
  );
  static final smooth = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 576,
    ratio: 1,
  );
  static final bouncy = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 400,
    ratio: .7,
  );
  static final gentle = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 196,
    ratio: 1,
  );
  static const fadeIn = Duration(milliseconds: 150);
  static const fadeOut = Duration(milliseconds: 100);
  static const press = Duration(milliseconds: 80);

  /// One page taking the place of another. Android's own 450 ms feels like waiting.
  static const page = Duration(milliseconds: 240);

  /// Things below moving to make room for something new.
  static const settle = Duration(milliseconds: 220);

  /// Honey rising in a cell of the hive.
  static const pour = Duration(milliseconds: 700);
  static const pressedScale = .97;
  static const stagger = Duration(milliseconds: 30);
  static const maxStaggerItems = 6;
  static const fadeCurve = Curves.easeOut;

  static SpringSimulation spring(
    SpringDescription response,
    double from,
    double to,
    double velocity,
  ) => SpringSimulation(
    response,
    from,
    to,
    velocity,
    tolerance: const Tolerance(distance: .001, velocity: .05),
    snapToEnd: true,
  );
}

/// Keep the specified crossfade even when the OS scales controller durations.
class CalmFade extends Simulation {
  CalmFade(this.from, this.to);
  final double from;
  final double to;
  static final seconds = Motion.fadeIn.inMilliseconds / 1000;

  @override
  double x(double time) =>
      from +
      (to - from) *
          Motion.fadeCurve.transform((time / seconds).clamp(0, 1).toDouble());
  @override
  double dx(double time) =>
      isDone(time) ? 0 : (x(time + .0001) - x(time)) / .0001;
  @override
  bool isDone(double time) => time >= seconds;
}

/// Waits until nothing on the screen moves, for work that would make it stutter.
Future<void> stillness() async {
  do {
    await SchedulerBinding.instance.endOfFrame;
  } while (SchedulerBinding.instance.transientCallbackCount > 0);
}
