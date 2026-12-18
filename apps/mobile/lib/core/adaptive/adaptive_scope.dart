import 'package:flutter/widgets.dart';

import 'device.dart';
import 'input_mode.dart';
import 'perf_tier.dart';
import 'window_size.dart';

/// Exposes the current adaptive profile (window class, device, input, perf tier).
class AdaptiveScope extends InheritedWidget {
  final WindowSizeClass window;
  final DeviceContext device;
  final PerfTier perfTier;
  final InputMode inputMode;

  const AdaptiveScope({
    super.key,
    required this.window,
    required this.device,
    required this.perfTier,
    required this.inputMode,
    required super.child,
  });

  static AdaptiveScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<AdaptiveScope>();
  }

  static AdaptiveScope of(BuildContext context) {
    final scope = maybeOf(context);
    assert(scope != null, 'AdaptiveScope not found in widget tree');
    return scope!;
  }

  @override
  bool updateShouldNotify(AdaptiveScope oldWidget) {
    return oldWidget.window.width != window.width ||
        oldWidget.window.height != window.height ||
        oldWidget.window.aspect != window.aspect ||
        oldWidget.window.w != window.w ||
        oldWidget.window.h != window.h ||
        oldWidget.device.formFactor != device.formFactor ||
        oldWidget.device.isCar != device.isCar ||
        oldWidget.perfTier != perfTier ||
        oldWidget.inputMode != inputMode;
  }
}
