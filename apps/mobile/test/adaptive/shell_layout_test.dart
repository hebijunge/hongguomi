import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lvguo_mobile/core/adaptive/adaptive_scope.dart';
import 'package:lvguo_mobile/core/adaptive/device.dart';
import 'package:lvguo_mobile/core/adaptive/input_mode.dart';
import 'package:lvguo_mobile/core/adaptive/perf_tier.dart';
import 'package:lvguo_mobile/core/adaptive/window_size.dart';
import 'package:lvguo_mobile/pages/shell_page.dart';
import 'package:lvguo_mobile/widgets/modern_icons.dart';

const _tabs = <(ModernIconType, String)>[
  (ModernIconType.navHome, '首页'),
  (ModernIconType.navFeed, '刷剧'),
  (ModernIconType.navRank, '榜单'),
  (ModernIconType.navBrowse, '分类'),
  (ModernIconType.navMe, '我的'),
];

Future<void> _applySize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrap({
  required Size size,
  required Widget child,
  PerfTier tier = PerfTier.low,
  EdgeInsets insets = EdgeInsets.zero,
  EdgeInsets padding = EdgeInsets.zero,
}) {
  final window = WindowSizeClass.fromSize(size);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    home: MediaQuery(
      data: MediaQueryData(size: size, padding: padding, viewInsets: insets),
      child: AdaptiveScope(
        window: window,
        device: const DeviceContext(formFactor: FormFactor.phone),
        perfTier: tier,
        inputMode: InputMode.touch,
        child: child,
      ),
    ),
  );
}

Widget _shell({
  required Size size,
  PerfTier tier = PerfTier.low,
  EdgeInsets insets = EdgeInsets.zero,
  ValueChanged<int>? onSelect,
}) {
  return AdaptiveShellScaffold(
    window: WindowSizeClass.fromSize(size),
    perfTier: tier,
    selectedIndex: 0,
    tabs: _tabs,
    onTabSelected: onSelect ?? (_) {},
    body: const ColoredBox(
      color: Color(0xFFEEF3F1),
      child: Center(child: Text('内容区域')),
    ),
  );
}

Future<void> _pumpShell(
  WidgetTester tester, {
  required Size size,
  PerfTier tier = PerfTier.low,
  EdgeInsets insets = EdgeInsets.zero,
  EdgeInsets padding = EdgeInsets.zero,
  ValueChanged<int>? onSelect,
}) async {
  await _applySize(tester, size);
  await tester.pumpWidget(_wrap(
    size: size,
    tier: tier,
    insets: insets,
    padding: padding,
    child: _shell(size: size, tier: tier, insets: insets, onSelect: onSelect),
  ));
  await tester.pump(const Duration(milliseconds: 250));
}

void main() {
  group('S1.1 AdaptiveShellScaffold', () {
    testWidgets('360x760 compact shows bottom capsule nav and content', (tester) async {
      await _pumpShell(tester, size: const Size(360, 760));
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-rail-nav')), findsNothing);
      expect(find.byKey(const ValueKey('shell-sidebar-nav')), findsNothing);
      expect(find.text('内容区域'), findsOneWidget);
      expect(find.text('首页'), findsOneWidget);
      expect(find.text('我的'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('compact bottom nav is hidden when keyboard insets are present', (tester) async {
      await _pumpShell(
        tester,
        size: const Size(360, 760),
        insets: const EdgeInsets.only(bottom: 300),
      );
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsNothing);
      expect(find.text('内容区域'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('compact bottom nav switches tabs', (tester) async {
      int? selected;
      await _pumpShell(
        tester,
        size: const Size(360, 760),
        onSelect: (i) => selected = i,
      );
      await tester.tap(find.text('榜单'));
      await tester.pump();
      expect(selected, 2);
    });

    testWidgets('800x1280 medium shows left narrow rail', (tester) async {
      await _pumpShell(tester, size: const Size(800, 1280), tier: PerfTier.mid);
      expect(find.byKey(const ValueKey('shell-rail-nav')), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsNothing);
      expect(find.byKey(const ValueKey('shell-sidebar-nav')), findsNothing);
      expect(find.text('内容区域'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1280x800 expanded shows full sidebar with labels', (tester) async {
      await _pumpShell(tester, size: const Size(1280, 800), tier: PerfTier.mid);
      expect(find.byKey(const ValueKey('shell-sidebar-nav')), findsOneWidget);
      expect(find.byKey(const ValueKey('shell-rail-nav')), findsNothing);
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsNothing);
      expect(find.text('红果迷'), findsOneWidget);
      expect(find.text('榜单'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1920x720 short ultrawide (car) keeps sidebar without overflow', (tester) async {
      await _pumpShell(tester, size: const Size(1920, 720), tier: PerfTier.low);
      expect(find.byKey(const ValueKey('shell-sidebar-nav')), findsOneWidget);
      expect(find.text('内容区域'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('360x760 with safe-area padding and low tier does not overflow', (tester) async {
      await _pumpShell(
        tester,
        size: const Size(360, 760),
        padding: const EdgeInsets.only(top: 24, bottom: 16),
      );
      expect(find.byKey(const ValueKey('shell-bottom-nav')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
