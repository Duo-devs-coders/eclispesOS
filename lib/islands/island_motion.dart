import '../core/prefs.dart';

/// User-tunable island motion: speed, bounce and liquid separation.
class IslandMotion {
  static double k(double stiffness) => stiffness * Prefs.i.islandSpeed * Prefs.i.islandSpeed;
  static double d(double damping, double stiffness) => damping * Prefs.i.islandSpeed * (1.5 - Prefs.i.islandBounce);
  static double get gap => Prefs.i.islandLiquid;
}
