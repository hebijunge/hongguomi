import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../native_bridge.dart';

enum FormFactor { phone, tablet, car }

class DeviceContext {
  final FormFactor formFactor;
  final bool isCar;
  final int sdkInt;
  final bool supportsPip;
  final int smallestWidthDp;

  const DeviceContext({
    required this.formFactor,
    this.isCar = false,
    this.sdkInt = 0,
    this.supportsPip = false,
    this.smallestWidthDp = 0,
  });

  /// Size-based fallback when the platform channel is unavailable.
  factory DeviceContext.fallback(Size windowSize) {
    final shortSide = windowSize.shortestSide;
    final factor = shortSide >= 600 ? FormFactor.tablet : FormFactor.phone;
    return DeviceContext(formFactor: factor, smallestWidthDp: shortSide.round());
  }

  bool get isCarForm => formFactor == FormFactor.car;
  bool get isTablet => formFactor == FormFactor.tablet;
  bool get isPhone => formFactor == FormFactor.phone;
}

const String _formFactorOverride = String.fromEnvironment('LVGUO_FORM_FACTOR');

/// Detects the form factor. Prefers the compile-time override, then the
/// Android platform channel, then a window-size fallback.
Future<DeviceContext> detectDeviceContext({Size? windowSize}) async {
  final fallback = DeviceContext.fallback(windowSize ?? const Size(390, 844));

  final override = _formFactorOverride.trim().toLowerCase();
  if (override == 'car' || override == 'phone' || override == 'tablet') {
    final factor = override == 'car'
        ? FormFactor.car
        : override == 'tablet'
            ? FormFactor.tablet
            : FormFactor.phone;
    return DeviceContext(
      formFactor: factor,
      isCar: factor == FormFactor.car,
      supportsPip: fallback.supportsPip,
      smallestWidthDp: fallback.smallestWidthDp,
    );
  }

  try {
    final raw = await NativeBridge.getDeviceContext();
    if (raw.isNotEmpty) {
      final isCar = raw['isCar'] == true;
      final sdk = (raw['sdkInt'] as num?)?.toInt() ?? 0;
      final pip = raw['supportsPip'] == true;
      final sw = (raw['smallestWidthDp'] as num?)?.toInt() ?? fallback.smallestWidthDp;
      FormFactor factor;
      if (isCar) {
        factor = FormFactor.car;
      } else if (sw >= 600) {
        factor = FormFactor.tablet;
      } else if (sdk > 0 || kIsWeb == false) {
        // Android channel responded; trust smallest width / window fallback.
        factor = fallback.formFactor;
      } else {
        factor = fallback.formFactor;
      }
      return DeviceContext(
        formFactor: factor,
        isCar: isCar,
        sdkInt: sdk,
        supportsPip: pip,
        smallestWidthDp: sw,
      );
    }
  } catch (_) {
    // ignore and use fallback
  }
  return fallback;
}
