import 'device.dart';
import 'window_size.dart';

/// Visual/performance tier used to reduce motion and extra effects on weak
/// devices or small split-screen windows.
enum PerfTier { low, mid, high }

class PerfTierResolver {
  const PerfTierResolver._();

  static PerfTier resolve(FormFactor formFactor, WindowSizeClass window) {
    if (formFactor == FormFactor.car) return PerfTier.low;
    if (window.isShort) return PerfTier.mid;
    if (window.w > 0 && window.h > 0 && window.w < 360) return PerfTier.mid;
    return PerfTier.high;
  }
}

extension PerfTierX on PerfTier {
  /// Whether heavy animations / preloading should be reduced.
  bool get reducedMotion => this == PerfTier.low;
}
