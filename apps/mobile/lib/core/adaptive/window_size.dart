import 'dart:ui';

enum WidthClass { compact, medium, expanded, large, xlarge }

enum HeightClass { short, regular, tall }

enum AspectClass { normal, ultrawide, tall }

/// Window-size classification based on the *current window* constraints.
class WindowSizeClass {
  final WidthClass width;
  final HeightClass height;
  final AspectClass aspect;
  final double w;
  final double h;

  const WindowSizeClass({
    required this.width,
    required this.height,
    required this.aspect,
    required this.w,
    required this.h,
  });

  factory WindowSizeClass.fromSize(Size size) {
    final w = size.width.isFinite && size.width > 0 ? size.width : 0.0;
    final h = size.height.isFinite && size.height > 0 ? size.height : 0.0;
    final width = w < 600
        ? WidthClass.compact
        : w < 840
            ? WidthClass.medium
            : w < 1200
                ? WidthClass.expanded
                : w < 1600
                    ? WidthClass.large
                    : WidthClass.xlarge;
    final height = h < 480
        ? HeightClass.short
        : h < 900
            ? HeightClass.regular
            : HeightClass.tall;
    final AspectClass aspect;
    if (h > w && w > 0) {
      aspect = AspectClass.tall;
    } else if (w > 0 && h > 0 && w / h >= 2.2) {
      aspect = AspectClass.ultrawide;
    } else {
      aspect = AspectClass.normal;
    }
    return WindowSizeClass(width: width, height: height, aspect: aspect, w: w, h: h);
  }

  bool get isCompact => width == WidthClass.compact;
  bool get isMedium => width == WidthClass.medium;
  bool get isExpandedOrMore => width.index >= WidthClass.expanded.index;
  bool get isShort => height == HeightClass.short;
  bool get isUltrawide => aspect == AspectClass.ultrawide;
  bool get isTallAspect => aspect == AspectClass.tall;
  bool get isLandscape => w >= h;

  /// Suggested default poster grid columns. Pages may override with
  /// SliverGridDelegateWithMaxCrossAxisExtent.
  int get gridColumns {
    switch (width) {
      case WidthClass.compact:
        return 3;
      case WidthClass.medium:
        return 4;
      case WidthClass.expanded:
        return 5;
      case WidthClass.large:
        return 6;
      case WidthClass.xlarge:
        return 7;
    }
  }
}
