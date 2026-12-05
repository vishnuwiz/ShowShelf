import 'dart:async';

import 'package:flutter/services.dart';

/// Haptic feedback for taps and celebrations.
///
/// Never throws: a phone without a vibration motor, or a test, just ignores it.
abstract final class Haptics {
  /// Master switch, for platforms and tests where haptics make no sense.
  static bool enabled = true;

  /// The person's own setting (Profile, Settings).
  static bool on = true;

  static bool get _go => enabled && on;

  static Future<void> _fire(Future<void> Function() f) async {
    if (!_go) return;
    try {
      await f();
    } catch (_) {
      // No vibration motor, or no platform channel: nothing to do.
    }
  }

  static Future<void> _gap(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  /// A switch flipped, a tab chosen, a star picked.
  static Future<void> select() => _fire(HapticFeedback.selectionClick);

  /// A small confirmation: an episode ticked, a reminder set.
  static Future<void> light() => _fire(HapticFeedback.lightImpact);

  /// A firmer confirmation: a whole season marked.
  static Future<void> medium() => _fire(HapticFeedback.mediumImpact);

  /// Season finished: a firm tap, then a soft echo.
  static Future<void> season() async {
    if (!_go) return;
    await medium();
    await _gap(110);
    await light();
  }

  /// Series finished: a drum roll that builds, then a heavy thump and two echoes.
  static Future<void> series() async {
    if (!_go) return;
    for (final gap in const [80, 70, 60, 50]) {
      await light();
      await _gap(gap);
    }
    await medium();
    await _gap(90);
    await _fire(HapticFeedback.heavyImpact);
    await _gap(170);
    await medium();
    await _gap(130);
    await light();
  }
}
