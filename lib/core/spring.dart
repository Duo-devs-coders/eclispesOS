import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/animation.dart';

/// A scalar that chases a target with a real spring (keeps velocity when retargeted).
class SpringValue {
  SpringValue(TickerProvider vsync, double initial)
      : controller = AnimationController.unbounded(vsync: vsync, value: initial);

  final AnimationController controller;

  double get value => controller.value;
  double get velocity => controller.velocity;
  Listenable get listenable => controller;

  void to(double target, {double stiffness = 320, double damping = 24, double mass = 1}) {
    if ((controller.value - target).abs() < .0005 && controller.velocity.abs() < .01) {
      controller.value = target;
      return;
    }
    controller.animateWith(SpringSimulation(
      SpringDescription(mass: mass, stiffness: stiffness, damping: damping),
      controller.value,
      target,
      controller.velocity,
    ));
  }

  void jump(double v) {
    controller.stop();
    controller.value = v;
  }

  void dispose() => controller.dispose();
}
