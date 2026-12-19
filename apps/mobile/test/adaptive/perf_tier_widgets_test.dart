import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lvguo_mobile/core/adaptive/adaptive_scope.dart';
import 'package:lvguo_mobile/core/adaptive/device.dart';
import 'package:lvguo_mobile/core/adaptive/input_mode.dart';
import 'package:lvguo_mobile/core/adaptive/perf_tier.dart';
import 'package:lvguo_mobile/core/adaptive/window_size.dart';
import 'package:lvguo_mobile/core/theme.dart';
import 'package:lvguo_mobile/pages/detail_page.dart';
import 'package:lvguo_mobile/pages/search_page.dart';
import 'package:lvguo_mobile/widgets/glass.dart';

Future<void> _applySize(WidgetTester tester, Size size) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _wrap({
  required Size size,
  required Widget child,
  PerfTier tier = PerfTier.high,
  EdgeInsets insets = EdgeInsets.zero,
}) {
  final window = WindowSizeClass.fromSize(size);
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildLvguoTheme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(size: size, viewInsets: insets),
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

void main() {
  group('S1.6 lightweight solid surfaces (no glass/blur)', () {
    testWidgets('LiquidGlass and LiquidSheet never use BackdropFilter or ImageFiltered', (tester) async {
      await _applySize(tester, const Size(360, 760));
      for (final tier in PerfTier.values) {
        await tester.pumpWidget(_wrap(
          size: const Size(360, 760),
          tier: tier,
          child: Scaffold(
            body: Column(
              children: [
                const Expanded(child: Center(child: LiquidGlass(child: Text('卡片')))),
                const LiquidSheet(child: Text('底部面板')),
              ],
            ),
          ),
        ));
        expect(find.text('卡片'), findsOneWidget);
        expect(find.text('底部面板'), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(ImageFiltered), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('TopProgressiveHeader uses solid gradient only', (tester) async {
      await _applySize(tester, const Size(360, 760));
      await tester.pumpWidget(_wrap(
        size: const Size(360, 760),
        tier: PerfTier.high,
        child: const Scaffold(
          body: Stack(children: [TopProgressiveHeader(child: Text('标题'))]),
        ),
      ));
      expect(find.text('标题'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.byType(ImageFiltered), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('perfTierOf follows AdaptiveScope', (tester) async {
      final values = <String>[];
      for (final tier in PerfTier.values) {
        await tester.pumpWidget(_wrap(
          size: const Size(800, 1280),
          tier: tier,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                values.add('${tier.name}:${LvguoAdaptive.perfTierOf(context).name}');
                return const SizedBox.shrink();
              },
            ),
          ),
        ));
      }
      expect(values, containsAll(<String>['low:low', 'mid:mid', 'high:high']));
    });
  });

  group('S1.2 responsive helpers & poster grid', () {
    test('poster grid delegate max extent scales with width class', () {
      expect(LvguoAdaptive.posterMaxExtent(WindowSizeClass.fromSize(const Size(360, 760))), 140);
      expect(LvguoAdaptive.posterMaxExtent(WindowSizeClass.fromSize(const Size(800, 1280))), 150);
      expect(LvguoAdaptive.posterMaxExtent(WindowSizeClass.fromSize(const Size(840, 800))), 160);
      expect(LvguoAdaptive.posterMaxExtent(WindowSizeClass.fromSize(const Size(1280, 800))), 180);
      expect(LvguoAdaptive.posterMaxExtent(WindowSizeClass.fromSize(const Size(1920, 720))), 200);
      expect(LvguoAdaptive.pagePad(WindowSizeClass.fromSize(const Size(360, 760))), 12);
      expect(LvguoAdaptive.pagePad(WindowSizeClass.fromSize(const Size(1280, 800))), 20);
    });

    test('detail episode grouping uses groups of 30 (20/30 policy)', () {
      expect(DetailPage.episodeGroupCount(0), 1);
      expect(DetailPage.episodeGroupCount(1), 1);
      expect(DetailPage.episodeGroupCount(30), 1);
      expect(DetailPage.episodeGroupCount(31), 2);
      expect(DetailPage.episodeGroupCount(60), 2);
      expect(DetailPage.episodeGroupCount(61), 3);
      expect(DetailPage.episodeGroupCount(100), 4);
    });

    test('search content type chips map to core contentType values', () {
      expect(kSearchContentTypes.map((e) => e.label).toList(), ['全部', '短剧', 'AI真人', '漫剧']);
      expect(kSearchContentTypes.first.value, isNull);
      expect(kSearchContentTypes.map((e) => e.value).skip(1).toList(), ['short_play', 'ai_playlet', 'comic']);
    });

    final sizes = <Size>[
      const Size(360, 760),
      const Size(800, 1280),
      const Size(1280, 800),
      const Size(1920, 720),
    ];
    for (final size in sizes) {
      testWidgets('PosterCard grid has no overflow at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        await _applySize(tester, size);
        final window = WindowSizeClass.fromSize(size);
        await tester.pumpWidget(_wrap(
          size: size,
          tier: PerfTier.low,
          child: Scaffold(
            body: GridView.builder(
              padding: const EdgeInsets.all(12),
              gridDelegate: LvguoAdaptive.posterGridDelegate(window),
              itemCount: 12,
              itemBuilder: (_, i) => PosterCard(
                item: {'id': 's$i', 'title': '测试剧$i', 'episodeCount': 80},
              ),
            ),
          ),
        ));
        await tester.pump();
        expect(find.text('测试剧0'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('PosterCard low tier renders without cover network image', (tester) async {
      await _applySize(tester, const Size(360, 760));
      await tester.pumpWidget(_wrap(
        size: const Size(360, 760),
        tier: PerfTier.low,
        child: const Scaffold(
          body: Center(
            child: SizedBox(
              width: 110,
              height: 200,
              child: PosterCard(item: {'id': 'x', 'title': '无封面剧', 'episodeCount': 12}),
            ),
          ),
        ),
      ));
      expect(find.text('无封面剧'), findsOneWidget);
      expect(find.text('12集'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
