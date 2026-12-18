import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as lgw;
import '../core/adaptive/adaptive_scope.dart';
import '../core/adaptive/perf_tier.dart';
import '../core/adaptive/window_size.dart';
import '../core/app_state.dart';
import '../core/format.dart';
import '../core/lvguo_core.dart';
import '../core/theme.dart';
import '../core/update_service.dart';
import '../widgets/glass.dart';
import '../widgets/modern_icons.dart';
import 'browse_page.dart';
import 'feed_page.dart';
import 'home_page.dart';
import 'me_page.dart';
import 'rank_page.dart';

class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _index = 0;
  final Set<int> _visited = {0};
  final ValueNotifier<Brightness> _barBrightness = ValueNotifier(Brightness.light);
  DateTime? _lastBackPressAt;

  void _handleRootBack() {
    if (_index != 0) {
      _switchTab(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressAt == null || now.difference(_lastBackPressAt!) > const Duration(seconds: 2)) {
      _lastBackPressAt = now;
      HapticFeedback.lightImpact();
      final window = LvguoAdaptive.windowOf(context);
      final bottomMargin = window.isCompact
          ? 92 + MediaQuery.paddingOf(context).bottom
          : 32 + MediaQuery.paddingOf(context).bottom;
      showLvguoToast(
        context,
        '再按一次退出红果迷',
        margin: EdgeInsets.fromLTRB(56, 0, 56, bottomMargin),
      );
      return;
    }
    SystemNavigator.pop();
  }

  static const _tabs = [
    (ModernIconType.navHome, '首页'),
    (ModernIconType.navFeed, '刷剧'),
    (ModernIconType.navRank, '榜单'),
    (ModernIconType.navBrowse, '分类'),
    (ModernIconType.navMe, '我的'),
  ];

  @override
  void initState() {
    super.initState();
    _scheduleBackgroundPreload();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) UpdateService.instance.checkOnLaunch(context);
    });
  }

  /// 首页首屏之后走独立后台通道预载：搜索热词、榜单首榜、分类筛选与首屏、我的、刷剧全量预热，绝不阻塞前台点击
  Future<void> _scheduleBackgroundPreload() async {
    await Future.delayed(const Duration(milliseconds: 120));
    if (!mounted || !LvguoCore.instance.isInitialized) return;
    // 1. 优先并行预载搜索热榜 + 榜单/分类配置 + 榜单默认首榜（推荐榜/热播榜/新剧榜）
    dynamic catOptRes;
    try {
      final catOptFuture = LvguoCore.instance
          .call('category.options', {'type': 'all'}, false, true)
          .catchError((_) => null);
      await Future.wait([
        LvguoCore.instance.call('rank', {'board': 'ranklist_hot_search_sc', 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
        LvguoCore.instance.call('rank', {'board': 'ranklist_hot_play_sc', 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
        catOptFuture,
        LvguoCore.instance.call('category.list', {'type': 'all', 'board': 'ranklist_hot_sc', 'selected': <String, String>{}, 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
        LvguoCore.instance.call('category.list', {'type': 'all', 'board': 'ranklist_hot_play_sc', 'selected': <String, String>{}, 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
        LvguoCore.instance.call('category.list', {'type': 'all', 'board': 'ranklist_new_rank_sc', 'selected': <String, String>{}, 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
      ]);
      catOptRes = await catOptFuture;
    } catch (_) {}

    if (!mounted) return;
    // 若分类页默认选中的 board 与 ranklist_hot_sc 不同，也一并后台预载其首屏
    String browseDefaultBoard = '';
    if (catOptRes is Map && catOptRes['boards'] is List) {
      for (final raw in (catOptRes['boards'] as List).whereType<Map>()) {
        final groups = raw['groups'] ?? raw['filters'] ?? raw['dimensions'];
        if (groups is List && groups.isNotEmpty) {
          browseDefaultBoard = (raw['id'] ?? '').toString();
          break;
        }
      }
    }

    // 2. 并行预载刷剧首屏 + 分类默认板 + 我的数据
    try {
      final feedFuture = LvguoCore.instance
          .call('foryou', {'channel': '16', 'offset': 0, 'cell': '', 'session': ''}, false, true)
          .catchError((_) => null);

      await Future.wait([
        feedFuture,
        if (browseDefaultBoard.isNotEmpty &&
            browseDefaultBoard != 'ranklist_hot_sc' &&
            browseDefaultBoard != 'ranklist_hot_play_sc' &&
            browseDefaultBoard != 'ranklist_new_rank_sc')
          LvguoCore.instance.call('category.list', {'type': 'all', 'board': browseDefaultBoard, 'selected': <String, String>{}, 'offset': 0, 'session': ''}, false, true).catchError((_) => null),
        LvguoCore.instance.call('history.list', {'limit': 60}, false, true).catchError((_) => null),
        if (AppState.instance.loggedIn) ...[
          LvguoCore.instance.call('favorites.list', {}, false, true).catchError((_) => null),
          LvguoCore.instance.call('reservations.list', {'online': true}, false, true).catchError((_) => null),
          LvguoCore.instance.call('reservations.list', {'online': false}, false, true).catchError((_) => null),
        ],
      ]);

      // 3. 进一步预热「刷剧」前 2 条的封面图 + 详情 + 首集播放地址，并静默挂载 FeedPage 预缓冲首视频首帧
      final feedRes = await feedFuture;
      final lowTier = !mounted || LvguoAdaptive.perfTierOf(context) == PerfTier.low;
      if (!lowTier && mounted && feedRes is Map) {
        final rawMap = Map<String, dynamic>.from(feedRes);
        final page = rawMap['page'];
        final rawList = (rawMap['items'] is List)
            ? rawMap['items']
            : (page is Map && page['items'] is List ? page['items'] : null);
        if (rawList is List && rawList.isNotEmpty) {
          final items = rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).take(2).toList();
          final q = AppState.instance.preferredQuality;
          for (final it in items) {
            if (!mounted) break;
            final cover = pickCover(it);
            if (cover.isNotEmpty) {
              precacheImage(CachedNetworkImageProvider(cover), context).catchError((_) {});
            }
            final sid = pickId(it);
            String vid = (it['vid'] ?? it['firstVid'] ?? it['itemId'] ?? '').toString();
            if (vid.isEmpty && sid.isNotEmpty) {
              final d = await LvguoCore.instance.call('detail', {'id': sid, 'lite': true}, false, true).catchError((_) => null);
              if (d is Map) {
                final detailMap = (d['detail'] is Map) ? Map<String, dynamic>.from(d['detail'] as Map) : Map<String, dynamic>.from(d);
                final eps = detailMap['episodes'];
                if (eps is List && eps.isNotEmpty && eps.first is Map) {
                  vid = (eps.first['vid'] ?? eps.first['itemId'] ?? eps.first['id'] ?? '').toString();
                }
              }
            }
            if (vid.isNotEmpty) {
              LvguoCore.instance.call('play', {'vid': vid, 'q': q}, false, true).catchError((_) => null);
            }
          }
          // 静默预挂载 FeedPage（isActive=false），让首条视频解码器在后台预先就绪，切过去瞬间出画面
          if (mounted && !_visited.contains(1)) {
            setState(() => _visited.add(1));
          }
        }
      }
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncBarBrightness();
  }

  @override
  void dispose() {
    _barBrightness.dispose();
    super.dispose();
  }

  void _syncBarBrightness() {
    final c = LvguoColors.of(context);
    final next = (_index == 1 || c.isDark) ? Brightness.dark : Brightness.light;
    if (_barBrightness.value != next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _barBrightness.value != next) {
          _barBrightness.value = next;
        }
      });
    }
  }

  void _switchTab(int idx) {
    if (idx >= 0 && idx < _tabs.length && idx != _index) {
      final c = LvguoColors.of(context);
      final next = (idx == 1 || c.isDark) ? Brightness.dark : Brightness.light;
      setState(() {
        _index = idx;
        _visited.add(idx);
      });
      if (_barBrightness.value != next) {
        _barBrightness.value = next;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = LvguoColors.of(context);
    final window = LvguoAdaptive.windowOf(context);
    final perfTier = LvguoAdaptive.perfTierOf(context);
    final showCarHint = AdaptiveScope.maybeOf(context)?.device.isCarForm ?? false;
    final isFeedDark = _index == 1;
    final darkBar = isFeedDark || c.isDark;

    // 懒加载 + 丝滑淡入微缩放切换动画：保留各 Tab 滚动状态的同时，切换页面不再生硬跳切
    final pages = <Widget>[
      HomePage(onSwitchTab: _switchTab),
      _visited.contains(1) ? FeedPage(isActive: _index == 1) : const SizedBox.shrink(),
      _visited.contains(2) ? const RankPage() : const SizedBox.shrink(),
      _visited.contains(3) ? const BrowsePage() : const SizedBox.shrink(),
      _visited.contains(4) ? const MePage() : const SizedBox.shrink(),
    ];

    final body = Stack(
      fit: StackFit.expand,
      children: List.generate(pages.length, (i) {
        final active = i == _index;
        final switchDuration = LvguoAdaptive.motion(context, 200);
        return IgnorePointer(
          ignoring: !active,
          child: AnimatedOpacity(
            opacity: active ? 1.0 : 0.0,
            duration: switchDuration,
            curve: Curves.easeOutCubic,
            child: AnimatedScale(
              scale: active ? 1.0 : 0.975,
              duration: switchDuration,
              curve: Curves.easeOutCubic,
              child: TickerMode(
                enabled: active,
                child: pages[i],
              ),
            ),
          ),
        );
      }),
    );

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: darkBar ? Brightness.light : Brightness.dark,
      statusBarBrightness: darkBar ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: darkBar ? Brightness.light : Brightness.dark,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleRootBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: AdaptiveShellScaffold(
          window: window,
          perfTier: perfTier,
          selectedIndex: _index,
          tabs: _tabs,
          onTabSelected: _switchTab,
          body: body,
          showCarHint: showCarHint,
          isFeedDark: isFeedDark,
          darkBar: darkBar,
          brightnessOverride: _barBrightness,
        ),
      ),
    );
  }
}

/// S1.1 自适应外壳：compact 底部胶囊 / medium 左侧窄 rail / expanded+ 左侧完整侧栏。
/// 内容区始终为 Expanded/LayoutBuilder；键盘弹出（viewInsets.bottom > 0）时隐藏底部胶囊让位。
class AdaptiveShellScaffold extends StatelessWidget {
  final WindowSizeClass window;
  final PerfTier perfTier;
  final int selectedIndex;
  final List<(ModernIconType, String)> tabs;
  final ValueChanged<int> onTabSelected;
  final Widget body;
  final bool showCarHint;
  final bool isFeedDark;
  final bool darkBar;
  final ValueListenable<Brightness>? brightnessOverride;

  const AdaptiveShellScaffold({
    super.key,
    required this.window,
    required this.perfTier,
    required this.selectedIndex,
    required this.tabs,
    required this.onTabSelected,
    required this.body,
    this.showCarHint = false,
    this.isFeedDark = false,
    this.darkBar = false,
    this.brightnessOverride,
  });

  Widget _carHintBanner(LvguoColors c, EdgeInsets padding) {
    return Positioned(
      top: padding.top + 8,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: c.sep),
            ),
            child: Text(
              '行车请注意安全，建议驻车观看',
              style: TextStyle(color: c.t2, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = LvguoColors.of(context);
    final padding = MediaQuery.paddingOf(context);
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final activeColor = isFeedDark ? const Color(0xFFA6E86A) : c.accentText;
    final inactiveColor = darkBar ? Colors.white.withValues(alpha: 0.78) : c.t2;
    final bg = isFeedDark ? Colors.black : c.bg;

    if (window.isCompact) {
      final showBottomNav = kb <= 0;
      return Scaffold(
        backgroundColor: bg,
        extendBody: true,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            body,
            if (showCarHint) _carHintBanner(c, padding),
            if (showBottomNav)
              Positioned(
                key: const ValueKey('shell-bottom-nav'),
                left: 0,
                right: 0,
                bottom: padding.bottom,
                child: _buildBottomBar(context, c, activeColor, inactiveColor),
              ),
          ],
        ),
      );
    }

    final expanded = window.isExpandedOrMore;
    final railWidth = expanded ? 200.0 : 62.0;
    final contentOffset = expanded ? 216.0 : 76.0;
    return Scaffold(
      backgroundColor: bg,
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Row(
            children: [
              SizedBox(width: contentOffset),
              Expanded(child: body),
            ],
          ),
          if (showCarHint) _carHintBanner(c, padding),
          Positioned(
            key: ValueKey(expanded ? 'shell-sidebar-nav' : 'shell-rail-nav'),
            left: 8,
            top: padding.top + 10,
            bottom: padding.bottom + 10,
            width: railWidth,
            child: _buildRail(context, c, activeColor, inactiveColor, expanded: expanded),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    LvguoColors c,
    Color activeColor,
    Color inactiveColor,
  ) {
    // high 档保留 liquid_glass_widgets 原生 GlassTabBar；mid/low 走轻量抗降级胶囊
    if (perfTier == PerfTier.high) {
      return RepaintBoundary(
        child: lgw.GlassTabBar.bottom(
          tabs: List.generate(tabs.length, (i) {
            final t = tabs[i];
            return lgw.GlassTab(
              label: t.$2,
              icon: ModernIcon(t.$1, size: 22, active: false, color: inactiveColor),
              activeIcon: ModernIcon(t.$1, size: 22, active: true, color: activeColor),
            );
          }),
          selectedIndex: selectedIndex,
          onTabSelected: onTabSelected,
          quality: lgw.GlassQuality.premium,
          backgroundQuality: lgw.GlassQuality.premium,
          platformViewBackdrop: isFeedDark,
          enableBlend: true,
          showIndicator: true,
          indicatorColor: darkBar
              ? Colors.white.withValues(alpha: 0.26)
              : c.accent.withValues(alpha: 0.18),
          indicatorSettings: lgw.LiquidGlassSettings(
            thickness: 26,
            blur: 6,
            glassColor: darkBar
                ? Colors.white.withValues(alpha: 0.20)
                : c.accent.withValues(alpha: 0.14),
            lightIntensity: 1.35,
            ambientStrength: 0.55,
          ),
          barHeight: 62,
          horizontalPadding: 12,
          verticalPadding: 8,
          iconLabelSpacing: 3,
          labelFontSize: 11,
          selectedIconColor: activeColor,
          unselectedIconColor: inactiveColor,
          selectedLabelColor: activeColor,
          unselectedLabelColor: inactiveColor,
          brightnessOverride: brightnessOverride,
        ),
      );
    }
    return _FallbackCapsuleTabBar(
      tabs: tabs,
      selectedIndex: selectedIndex,
      onTabSelected: onTabSelected,
      activeColor: activeColor,
      inactiveColor: inactiveColor,
      darkBar: darkBar,
      isDark: c.isDark,
      perfTier: perfTier,
      c: c,
    );
  }

  Widget _buildRail(
    BuildContext context,
    LvguoColors c,
    Color activeColor,
    Color inactiveColor, {
    required bool expanded,
  }) {
    final items = <Widget>[];
    if (expanded) {
      items.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 14),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.asset('assets/images/logo.png', width: 30, height: 30),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '红果迷',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.t1, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      items.add(
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: Image.asset('assets/images/logo.png', width: 28, height: 28),
          ),
        ),
      );
    }
    for (int i = 0; i < tabs.length; i++) {
      final t = tabs[i];
      final on = i == selectedIndex;
      final color = on ? activeColor : inactiveColor;
      final pillColor = on
          ? (darkBar ? Colors.white.withValues(alpha: 0.14) : c.accent.withValues(alpha: 0.13))
          : Colors.transparent;
      if (expanded) {
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTabSelected(i),
              child: AnimatedContainer(
                duration: LvguoAdaptive.motion(context, 180),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                decoration: BoxDecoration(
                  color: pillColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    ModernIcon(t.$1, size: 20, active: on, color: color),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: 13.5,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      } else {
        items.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Tooltip(
              message: t.$2,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTabSelected(i),
                child: AnimatedContainer(
                  duration: LvguoAdaptive.motion(context, 180),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: pillColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ModernIcon(t.$1, size: 20, active: on, color: color),
                      const SizedBox(height: 2),
                      Text(
                        t.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    return LiquidGlass(
      borderRadius: BorderRadius.circular(expanded ? 24 : 22),
      darkOverride: isFeedDark,
      padding: EdgeInsets.symmetric(vertical: 10, horizontal: expanded ? 10 : 5),
      child: Column(
        children: [
          ...items.take(1),
          Expanded(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(children: items.skip(1).toList()),
            ),
          ),
        ],
      ),
    );
  }
}

/// 无 shader 的底部胶囊导航（PerfTier mid/low）：mid 仅保留轻量 BackdropFilter，low 完全不透明。
class _FallbackCapsuleTabBar extends StatelessWidget {
  final List<(ModernIconType, String)> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;
  final Color activeColor;
  final Color inactiveColor;
  final bool darkBar;
  final bool isDark;
  final PerfTier perfTier;
  final LvguoColors c;

  const _FallbackCapsuleTabBar({
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.activeColor,
    required this.inactiveColor,
    required this.darkBar,
    required this.isDark,
    required this.perfTier,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    final low = perfTier == PerfTier.low;
    final bg = low
        ? (darkBar ? const Color(0xFF111614) : c.opaqueDock)
        : (darkBar ? const Color(0xE6161B19) : const Color(0xF2FFFFFF));
    final row = Container(
      height: 62,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(31),
        border: Border.all(
          color: darkBar ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
        boxShadow: low
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.10),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final t = tabs[i];
          final on = i == selectedIndex;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onTabSelected(i),
              child: AnimatedContainer(
                duration: LvguoAdaptive.motion(context, 180),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  color: on
                      ? (darkBar ? Colors.white.withValues(alpha: 0.18) : c.accent.withValues(alpha: 0.14))
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ModernIcon(
                      t.$1,
                      size: 20,
                      active: on,
                      color: on ? activeColor : inactiveColor,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                        color: on ? activeColor : inactiveColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );

    final Widget inner = low
        ? row
        : ClipRRect(
            borderRadius: BorderRadius.circular(31),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: row,
            ),
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: inner,
    );
  }
}
