import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lvguo_mobile/core/adaptive/device.dart';
import 'package:lvguo_mobile/core/adaptive/perf_tier.dart';
import 'package:lvguo_mobile/core/adaptive/window_size.dart';

void main() {
  group('WindowSizeClass', () {
    test('phone portrait is compact / tall', () {
      final w = WindowSizeClass.fromSize(const Size(360, 760));
      expect(w.width, WidthClass.compact);
      expect(w.height, HeightClass.regular);
      expect(w.aspect, AspectClass.tall);
      expect(w.isLandscape, isFalse);
    });

    test('phone landscape is medium / short', () {
      final w = WindowSizeClass.fromSize(const Size(760, 360));
      expect(w.width, WidthClass.medium);
      expect(w.height, HeightClass.short);
      expect(w.isLandscape, isTrue);
    });

    test('tablet portrait is medium / tall height', () {
      final w = WindowSizeClass.fromSize(const Size(800, 1280));
      expect(w.width, WidthClass.medium);
      expect(w.height, HeightClass.tall);
      expect(w.aspect, AspectClass.tall);
    });

    test('tablet landscape is large', () {
      final w = WindowSizeClass.fromSize(const Size(1280, 800));
      expect(w.width, WidthClass.large);
      expect(w.height, HeightClass.regular);
      expect(w.aspect, AspectClass.normal);
    });

    test('car ultrawide 1920x720 is xlarge / regular / ultrawide', () {
      final w = WindowSizeClass.fromSize(const Size(1920, 720));
      expect(w.width, WidthClass.xlarge);
      expect(w.height, HeightClass.regular);
      expect(w.aspect, AspectClass.ultrawide);
    });

    test('breakpoint boundaries', () {
      expect(WindowSizeClass.fromSize(const Size(599, 800)).width, WidthClass.compact);
      expect(WindowSizeClass.fromSize(const Size(600, 800)).width, WidthClass.medium);
      expect(WindowSizeClass.fromSize(const Size(839, 800)).width, WidthClass.medium);
      expect(WindowSizeClass.fromSize(const Size(840, 800)).width, WidthClass.expanded);
      expect(WindowSizeClass.fromSize(const Size(1199, 800)).width, WidthClass.expanded);
      expect(WindowSizeClass.fromSize(const Size(1200, 800)).width, WidthClass.large);
      expect(WindowSizeClass.fromSize(const Size(1600, 800)).width, WidthClass.xlarge);
      expect(WindowSizeClass.fromSize(const Size(800, 479)).height, HeightClass.short);
      expect(WindowSizeClass.fromSize(const Size(800, 480)).height, HeightClass.regular);
      expect(WindowSizeClass.fromSize(const Size(800, 900)).height, HeightClass.tall);
    });
  });

  group('PerfTierResolver', () {
    test('car always low', () {
      final w = WindowSizeClass.fromSize(const Size(1920, 1080));
      expect(PerfTierResolver.resolve(FormFactor.car, w), PerfTier.low);
    });

    test('short window degrades to mid', () {
      final w = WindowSizeClass.fromSize(const Size(760, 360));
      expect(PerfTierResolver.resolve(FormFactor.phone, w), PerfTier.mid);
    });

    test('normal phone / tablet high', () {
      final phone = WindowSizeClass.fromSize(const Size(390, 844));
      final tablet = WindowSizeClass.fromSize(const Size(1280, 800));
      expect(PerfTierResolver.resolve(FormFactor.phone, phone), PerfTier.high);
      expect(PerfTierResolver.resolve(FormFactor.tablet, tablet), PerfTier.high);
    });
  });

  group('DeviceContext', () {
    test('fallback by shortest side', () {
      final phone = DeviceContext.fallback(const Size(360, 760));
      expect(phone.formFactor, FormFactor.phone);
      final tablet = DeviceContext.fallback(const Size(800, 1280));
      expect(tablet.formFactor, FormFactor.tablet);
    });
  });
}
