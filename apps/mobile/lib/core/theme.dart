import 'package:flutter/material.dart';

import 'adaptive/adaptive_scope.dart';
import 'adaptive/perf_tier.dart';
import 'adaptive/window_size.dart';

/// iOS 26 Liquid Glass 液态玻璃浅/深双主题色板
class LvguoColors {
  final Color bg;
  final Color grouped;
  final Color surface;
  final Color raised;
  final Color fill;
  final Color fill2;
  final Color sep;
  final Color t1;
  final Color t2;
  final Color t3;
  final Color accent;
  final Color accentInk;
  final Color accentSoft;
  final Color accentText;
  final Color danger;
  final Color glass;
  final Color glassDock;
  final Color glassRim;
  final Color glassHighlight;
  final Color ambientOrb1;
  final Color ambientOrb2;
  final bool isDark;

  const LvguoColors({
    required this.bg,
    required this.grouped,
    required this.surface,
    required this.raised,
    required this.fill,
    required this.fill2,
    required this.sep,
    required this.t1,
    required this.t2,
    required this.t3,
    required this.accent,
    required this.accentInk,
    required this.accentSoft,
    required this.accentText,
    required this.danger,
    required this.glass,
    required this.glassDock,
    required this.glassRim,
    required this.glassHighlight,
    required this.ambientOrb1,
    required this.ambientOrb2,
    required this.isDark,
  });

  static const light = LvguoColors(
    bg: Color(0xFFEEF3F1),
    grouped: Color(0xFFEAF0EE),
    surface: Color(0xCCFFFFFF),
    raised: Color(0xE8FFFFFF),
    fill: Color(0x184A5D54),
    fill2: Color(0x0E4A5D54),
    sep: Color(0x14182820),
    t1: Color(0xFF0C1511),
    t2: Color(0xFF53635B),
    t3: Color(0xFF8A9991),
    accent: Color(0xFF15A352),
    accentInk: Color(0xFFFFFFFF),
    accentSoft: Color(0x1F15A352),
    accentText: Color(0xFF108442),
    danger: Color(0xFFE5484D),
    glass: Color(0xA6FFFFFF),
    glassDock: Color(0xADFFFFFF),
    glassRim: Color(0xF2FFFFFF),
    glassHighlight: Color(0xD9FFFFFF),
    ambientOrb1: Color(0x2B18B860),
    ambientOrb2: Color(0x223B9EF5),
    isDark: false,
  );

  static const dark = LvguoColors(
    bg: Color(0xFF070A09),
    grouped: Color(0xFF070A09),
    surface: Color(0x99191E1C),
    raised: Color(0xCC1E2421),
    fill: Color(0x33FFFFFF),
    fill2: Color(0x1EFFFFFF),
    sep: Color(0x1FFFFFFF),
    t1: Color(0xFFF5F8F6),
    t2: Color(0xFF9BA8A1),
    t3: Color(0xFF64716A),
    accent: Color(0xFF9BE868),
    accentInk: Color(0xFF0A1D0D),
    accentSoft: Color(0x299BE868),
    accentText: Color(0xFFA6EF76),
    danger: Color(0xFFFF6961),
    glass: Color(0x701B201E),
    glassDock: Color(0x8A151918),
    glassRim: Color(0x47FFFFFF),
    glassHighlight: Color(0x33FFFFFF),
    ambientOrb1: Color(0x2E22C55E),
    ambientOrb2: Color(0x242563EB),
    isDark: true,
  );

  static LvguoColors of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  /// 不透明表面色：PerfTier.low 下替代毛玻璃/半透明材质，避免透底与昂贵合成。
  Color get opaqueSurface => isDark ? const Color(0xFF151A18) : const Color(0xFFF7FAF8);

  /// 不透明导航/胶囊底色。
  Color get opaqueDock => isDark ? const Color(0xFF111614) : const Color(0xFFFBFDFC);
}

/// 自适应读取工具：优先使用 AdaptiveScope 下发的窗口/性能档，缺失时回退到窗口尺寸推断。
class LvguoAdaptive {
  const LvguoAdaptive._();

  static WindowSizeClass windowOf(BuildContext context) {
    final scope = AdaptiveScope.maybeOf(context);
    if (scope != null) return scope.window;
    return WindowSizeClass.fromSize(MediaQuery.sizeOf(context));
  }

  static PerfTier perfTierOf(BuildContext context) {
    final scope = AdaptiveScope.maybeOf(context);
    return scope?.perfTier ?? PerfTier.high;
  }

  /// low 档完全关闭模糊/shader；mid 允许减弱后的轻量模糊；high 完整效果。
  static bool useBlur(BuildContext context) => perfTierOf(context) != PerfTier.low;

  static double blurSigma(BuildContext context, double base) {
    final tier = perfTierOf(context);
    if (tier == PerfTier.low) return 0;
    if (tier == PerfTier.mid) return base * 0.5;
    return base;
  }

  static Duration motion(BuildContext context, int milliseconds) {
    if (perfTierOf(context).reducedMotion) return Duration.zero;
    return Duration(milliseconds: milliseconds);
  }

  /// 海报网格最大卡宽（单位 dp）；配合 SliverGridDelegateWithMaxCrossAxisExtent 随实际可用宽度算列数。
  static double posterMaxExtent(WindowSizeClass window) {
    switch (window.width) {
      case WidthClass.compact:
        return 140;
      case WidthClass.medium:
        return 150;
      case WidthClass.expanded:
        return 160;
      case WidthClass.large:
        return 180;
      case WidthClass.xlarge:
        return 200;
    }
  }

  static SliverGridDelegateWithMaxCrossAxisExtent posterGridDelegate(
    WindowSizeClass window, {
    double mainAxisSpacing = 14,
    double crossAxisSpacing = 10,
    double childAspectRatio = 0.56,
  }) {
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: posterMaxExtent(window),
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      childAspectRatio: childAspectRatio,
    );
  }

  /// 内容区水平留白：窄窗 12–14，宽窗 20。
  static double pagePad(WindowSizeClass window) {
    if (window.isCompact) return window.w < 400 ? 12 : 14;
    return window.isExpandedOrMore ? 20 : 18;
  }
}

class Responsive {
  /// 平板 / 宽屏判定（兼容旧 API，内部委托 WindowSizeClass）
  static bool isTablet(BuildContext context) {
    return !LvguoAdaptive.windowOf(context).isCompact;
  }

  /// 展开及以上宽屏（>=840dp）
  static bool isWideTablet(BuildContext context) {
    return LvguoAdaptive.windowOf(context).isExpandedOrMore;
  }

  /// 响应式海报网格列数（新代码请优先使用 LvguoAdaptive.posterGridDelegate）
  static int posterColumns(BuildContext context) {
    return LvguoAdaptive.windowOf(context).gridColumns;
  }

  /// 页面水平内边距
  static double pagePadding(BuildContext context) {
    return isTablet(context) ? 24 : 16;
  }
}

ThemeData buildLvguoTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? LvguoColors.dark : LvguoColors.light;
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: c.bg,
    colorScheme: ColorScheme(
      brightness: brightness,
      primary: c.accent,
      onPrimary: c.accentInk,
      secondary: c.accent,
      onSecondary: c.accentInk,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.t1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: c.t1,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _LiquidSlidePageTransitionsBuilder(),
        TargetPlatform.iOS: _LiquidSlidePageTransitionsBuilder(),
        TargetPlatform.macOS: _LiquidSlidePageTransitionsBuilder(),
        TargetPlatform.linux: _LiquidSlidePageTransitionsBuilder(),
        TargetPlatform.windows: _LiquidSlidePageTransitionsBuilder(),
      },
    ),
    dividerColor: c.sep,
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: brightness == Brightness.dark
          ? const Color(0xEA20262E)
          : const Color(0xF2FFFFFF),
      contentTextStyle: TextStyle(
        color: brightness == Brightness.dark ? Colors.white : c.t1,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: brightness == Brightness.dark
              ? const Color(0x28FFFFFF)
              : const Color(0x16000000),
          width: 0.8,
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
  );
}

class _LiquidSlidePageTransitionsBuilder extends PageTransitionsBuilder {
  const _LiquidSlidePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final child2 = child;
    // PerfTier.low 减少页面切换动画，直接切页降低合成压力
    if (LvguoAdaptive.perfTierOf(context).reducedMotion) {
      return child2;
    }
    final slideIn = Tween<Offset>(
      begin: const Offset(1.0, 0.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.fastOutSlowIn, reverseCurve: Curves.fastOutSlowIn));

    final slideOut = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(-0.18, 0.0),
    ).animate(CurvedAnimation(parent: secondaryAnimation, curve: Curves.fastOutSlowIn, reverseCurve: Curves.fastOutSlowIn));

    return SlideTransition(
      position: slideOut,
      child: SlideTransition(
        position: slideIn,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Color(0x22000000),
                blurRadius: 24,
                offset: Offset(-6, 0),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
