import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'core/app_state.dart';
import 'core/download_policy.dart';
import 'core/adaptive/adaptive_scope.dart';
import 'core/adaptive/device.dart';
import 'core/adaptive/input_mode.dart';
import 'core/adaptive/perf_tier.dart';
import 'core/adaptive/window_size.dart';
import 'core/lvguo_core.dart';
import 'core/theme.dart';
import 'pages/shell_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  await LiquidGlassWidgets.initialize();
  await ProgressiveBlur.preload();
  runApp(
    LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios27(),
      child: const LvguoMobileApp(),
    ),
  );
}

class LvguoMobileApp extends StatefulWidget {
  const LvguoMobileApp({super.key});

  @override
  State<LvguoMobileApp> createState() => _LvguoMobileAppState();
}

class _LvguoMobileAppState extends State<LvguoMobileApp> with WidgetsBindingObserver {
  DeviceContext _device = DeviceContext.fallback(const Size(390, 844));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    InputModeController.instance.attachKeyboard();
    DownloadPolicy.instance.start();
    AppState.instance.boot();
    WidgetsBinding.instance.addPostFrameCallback((_) => _detectDevice());
  }

  Future<void> _detectDevice() async {
    final size = MediaQuery.sizeOf(context);
    final ctx = await detectDeviceContext(windowSize: size);
    if (mounted) setState(() => _device = ctx);
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    InputModeController.instance.detachKeyboard();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? _lastReviveAt;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      if (_lastReviveAt == null || now.difference(_lastReviveAt!) > const Duration(seconds: 15)) {
        _lastReviveAt = now;
        Future.delayed(const Duration(milliseconds: 350), () {
          LvguoCore.instance.reviveMedia();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppState.instance,
      builder: (context, _) {
        final s = AppState.instance;
        return MaterialApp(
          title: '红果迷',
          debugShowCheckedModeBanner: false,
          theme: buildLvguoTheme(Brightness.light),
          darkTheme: buildLvguoTheme(Brightness.dark),
          themeMode: s.effectiveThemeMode,
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            final mq = MediaQuery.of(context);
            final scaledMq = mq.copyWith(
              textScaler: mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.3),
            );
            return LayoutBuilder(
              builder: (context, constraints) {
                final size = (constraints.hasBoundedWidth && constraints.hasBoundedHeight)
                    ? constraints.biggest
                    : mq.size;
                final window = WindowSizeClass.fromSize(size);
                final perf = PerfTierResolver.resolve(_device.formFactor, window);
                return AnimatedBuilder(
                  animation: InputModeController.instance,
                  builder: (context, _) {
                    return AdaptiveScope(
                      window: window,
                      device: _device,
                      perfTier: perf,
                      inputMode: InputModeController.instance.mode,
                      child: MediaQuery(
                        data: scaledMq,
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (e) => InputModeController.instance.reportPointer(e.kind),
                          onPointerHover: (e) => InputModeController.instance.reportPointer(e.kind),
                          child: child,
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
          home: Builder(
            builder: (ctx) {
              final isDark = Theme.of(ctx).brightness == Brightness.dark;
              return AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle(
                  statusBarColor: Colors.transparent,
                  statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
                  statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
                ),
                child: s.ready
                    ? const ShellPage()
                    : _BootScreen(error: s.bootError, onRetry: () => AppState.instance.boot()),
              );
            },
          ),
        );
      },
    );
  }
}

class _BootScreen extends StatelessWidget {
  final String? error;
  final VoidCallback onRetry;
  const _BootScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final c = LvguoColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset('assets/images/logo.png', width: 76, height: 76),
              ),
              const SizedBox(height: 16),
              Text('红果迷', style: TextStyle(color: c.t1, fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 14),
              if (error == null)
                const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
              else ...[
                Text(
                  '核心引擎初始化失败：$error',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.danger, fontSize: 13),
                ),
                const SizedBox(height: 14),
                FilledButton(onPressed: onRetry, child: const Text('重试')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
