# 绿果多端开工文档（执行手册）

> 版本：v1.0（2026-12-18）· 配套：[multi-platform-plan.md](multi-platform-plan.md)、[core-capability-map.md](core-capability-map.md)、[hongguo-third-party-survey.md](hongguo-third-party-survey.md)、[multi-platform-mockup.html](multi-platform-mockup.html)
> 原则：**按步骤顺序做，每一步有独立验收；不跨步施工；每一步结束跑验收命令；移植任何第三方代码先登记 `THIRD_PARTY_NOTICES.md`。**

## 当前进度快照（2026-12-18）

**已完成并验证**
- P0：S0.1–S0.6（并仓 `apps/mobile`、Core 能力协商 v2、`core.diagnostics`/`core.selfcheck`、设计 token/体验基线、Flutter 自适应骨架、CI 加 Flutter 检查）。
- P1：S1.1 自适应外壳、S1.2 页面响应式、S1.6 PerfTier、S1.7 Core 增量（`search.contentType`、游客本地收藏/预约、`media.prefetch`）、S1.8 搜索/游客 UI 接入；S1.4 PiP/音频焦点/多窗口事件（EventChannel `player_events`、`resizeableActivity`）；S1.3 中的方向修正、会话状态持久化（`PlayerSessionState`）已完成。
- P2：S2.1 car flavor（`ink.pengfei.lvguo_mobile.car` / “绿果车机”）、S2.2 `android-car` + `lowMemory` 初始化、S2.4 车机提示（仅提示，不拦截）、S2.5 方向盘媒体键（`onKeyDown`）与音频焦点、S2.6 Core `wifiOnly/storageQuotaMb` + 下载设置 UI + `DownloadPolicy` 网络事件暂停/恢复；`media.prefetch` 已接入播放页。
- P3：S3.1 事件探针、S3.2 `InputRouter` 三模输入、S3.3 焦点状态机增强、S3.4 智慧屏 4.3 适配（targetSdk 30、v1+v2 签名、更新失败降级手动安装）、S3.5 设置页诊断/自检入口。
- P4：S4.1 Windows web-ui 响应式/高 DPI/窗口几何、S4.2 Core 应用更新 sha256/续传/状态与错误分级冷却、S4.3 键位、S4.4 CI Flutter 检查与 mobile/car 构建发布（另已提交 39 个上游能力 Issue #72–#110）。

**验证结果**
- Rust：`cargo +1.100.0-x86_64-pc-windows-msvc clippy --workspace --all-targets -- -D warnings` 零警告；`cargo +stable-x86_64-pc-windows-msvc test --workspace --lib` 107 passed / 8 ignored + hosts/common 1 passed；`http_isolation_e2e` 1 passed。
- Flutter：`flutter analyze` No issues found；`flutter test` 32 项通过（Flutter 3.44.9 路径 `C:/Users/ajun/flutter_sdks/flutter/bin/flutter`）。
- 前端：`node -c` 5 个文件通过；CI YAML 解析通过。
- APK：`app-mobile-release.apk`（1.0.2 / 绿果）与 `app-car-release.apk`（1.0.2-car / 绿果车机）构建成功；car 含 `android.hardware.type.automotive` required=false。

**部分完成 / 待继续**
- S1.3：`PlayerSession` 目前是持久化状态类（非完整控制器容器）；`player_page` 控制器仍在页面 State 中，后续如需跨路由/进程保活可继续迁移。
- S1.5 / S2.7 / S3.6 / S4.5 / S4.6：真机分屏/旋转/PiP 矩阵、车机与智慧屏实机验收、跨端同步实测、README/发行说明与最终发布检查清单待做。
- S2.3：车机专属顶部 Dock 与更彻底的大卡首页未做（当前复用响应式外壳 + 提示 + PerfTier=low）。
- 真机进展（2026-12-18）：已在 root Redmi M2103K19C（Android 13）安装验证 mobile/car 两个 APK（含新编译 arm64 core）：竖屏/横屏、车机提示、root 1920×720 超宽、搜索类型 Chip 均通过，无 FATAL/overflow；详见 `docs/experience-baseline.md` 第 5 节。仍缺 PiP 完整播放流、分屏拖拽、真实车机与华为智慧屏实机。

> 环境备忘：默认 PATH 的 Flutter 3.27.4 不满足依赖，统一用 `C:/Users/ajun/flutter_sdks/flutter/bin/flutter`（3.44.9）；Windows 默认 GNU Rust 工具链缺 gcc/clippy，Rust 检查用 `cargo +1.100.0-x86_64-pc-windows-msvc` / `+stable-x86_64-pc-windows-msvc`。

## 0. 开工前准备

### 0.1 环境检查

```bash
cargo --version        # 需 1.75+（本机 1.98）
rustc --version
node --version         # 24.x
python3 --version      # 3.12.x（TV build_apk.py 用）
flutter --version      # 需 3.44+（pubspec.lock 要求 Flutter >=3.44 / Dart >=3.12；本机用 C:/Users/ajun/flutter_sdks/flutter/bin/flutter 3.44.9，默认 PATH 里的 3.27.4 不满足依赖）
java -version          # JDK 17+（Flutter Android 用）；TV build_apk.py 默认找 JDK 21，必要时设 JAVA_HOME
echo $ANDROID_HOME $ANDROID_SDK_ROOT  # Android SDK（TV 打包与 APK 构建）
```

### 0.2 基线验证（开工前先跑一遍，记录现状）

```bash
cd C:/Users/ajun/Desktop/new/hongguomi
git status --short
node -c web-ui/shared/compat.js && node -c web-ui/shared/core.js && node -c web-ui/shared/icons.js && node -c web-ui/shared/gpu_fx.js && node -c web-ui/pc/app.js
RUSTFLAGS="-D warnings" cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --lib          # 先跑库内单测
# cargo test --workspace 含 core/tests/*_e2e.rs（真实外网/TCP），无网络时单独跳过
cd lvguo-mobile && flutter analyze; cd ..
```

- 如 `cargo test --workspace` 因外网失败，记录失败用例名（`extended_api_e2e` / `http_isolation_e2e`），CI 里再决定是否忽略或提供网络。
- 新建工作分支：`git checkout -b feat/multi-platform`（保持 `main` 随时可发布）。

### 0.3 文档与代码提交节奏

- 每个步骤一个提交，建议提交信息：`feat(p0): core capabilities v2`、`feat(p1): adaptive window scaffolding`。
- 每步完成条件（DoD）：改动文件 + 验收命令通过 + 必要时更新 `sdk/API_SPEC.md` / 文档。
- 移植/适配第三方代码：按 `THIRD_PARTY_NOTICES.md` 规则在登记表加一行，并在文件头注明来源与修改。

## 1. 总路线

```text
P0 基础（S0.1–S0.6）
  → P1 手机/平板多屏（S1.1–S1.8）
      → P2 车机（S2.1–S2.7）  ┐ 可并行
      → P3 TV/智慧屏（S3.1–S3.6）┘
          → P4 Windows + 发布收口（S4.1–S4.5）
```

---

## P0 基础（先做，后面都依赖）

### S0.1 把 `lvguo-mobile` 并入 `apps/mobile`

**目标**：`apps/mobile` 成为手机/平板/车机唯一源码位置，主仓能跟踪、统一发版。

**步骤**
1. 确认 `lvguo-mobile` 内工作区干净、记录当前提交：
   ```bash
   cd lvguo-mobile && git status --short && git log --oneline -3 && cd ..
   ```
2. 归档独立仓历史（推荐保留一份 bundle，避免丢历史）：
   ```bash
   mkdir -p apps
   git -C lvguo-mobile bundle create ../lvguo-mobile-history.bundle --all
   mv lvguo-mobile apps/mobile
   rm -rf apps/mobile/.git
   ```
3. 编辑根 `.gitignore`：删除 `lvguo-mobile/` 两行（注释与忽略行）。
4. 更新文档里的旧相对路径：`docs/multi-platform-plan.md`、`docs/multi-platform-mockup.html` 中 `../../lvguo-mobile/` → `../../apps/mobile/`（`docs/` 下相对路径）。
5. 验证：
   ```bash
   cd apps/mobile && flutter pub get && flutter analyze && cd ../..
   git status --short | head -40
   ```
   （`flutter analyze` 若原本有 warning，记录基线，不在本步顺手修。）

**验收**：`apps/mobile` 可 `flutter analyze`；根仓 `git status` 能看到 `apps/mobile/` 新文件；`lvguo-mobile-history.bundle` 存在（可放仓库外或 `.gitignore` 忽略）。

---

### S0.2 Core 能力协商 v2

**目标**：`HostCapabilities` 增加形态/输入/多窗口/PiP/低内存字段；`android-car` 走后端低内存线程档。

**改哪里**
- `core/src/models.rs`：`HostCapabilities`（已有 `#[serde(rename_all="camelCase")]`）新增字段，全部 `#[serde(default)]`：
  ```rust
  pub host_kind: String,
  pub form_factor: String,
  pub input_mode: String,
  pub multi_window: bool,
  pub picture_in_picture: bool,
  pub low_memory: bool,
  ```
- `core/src/runtime.rs`：
  - `optimal_worker_threads`：把 `cfg.host_kind == "android-tv"` 扩展为 `matches!(cfg.host_kind.as_str(), "android-tv" | "android-car" | "android-phone" | "android-tablet")` 或至少加入 `android-car`（与方案一致：Android 目标、low_memory、TV、car 均走 2–4 线程）。
  - `init_core` 构造默认 caps 时写入 `host_kind: cfg.host_kind.clone(), low_memory: cfg.low_memory || cfg!(target_os="android") || host_kind 为 android-tv/android-car`；`hostKind == "pc"` 保持 `desktop=true, download=true`。
- `hosts/pc/src/main.rs` 的 caps JSON 增加：`"hostKind":"pc","formFactor":"desktop","inputMode":"mouse_keyboard","multiWindow":true,"pictureInPicture":false,"lowMemory":false`。
- `hosts/web/src/main.rs` 的 caps JSON 增加：`"hostKind":"web","formFactor":"web","inputMode":"mouse_keyboard","multiWindow":false,"pictureInPicture":false,"lowMemory":false`。
- `sdk/API_SPEC.md` 第 4 节 capabilities 示例补新字段。
- 测试：在 `core/src/models.rs` 或 `core/src/config.rs` 加单测——`"{}"` 反序列化默认空/false；完整 camelCase JSON 反序列化命中字段。

**验收**
```bash
RUSTFLAGS="-D warnings" cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --lib
```

---

### S0.3 Core 统一诊断与一键自检

**目标**：原生壳（JNI/FFI）也能拿到诊断与自检，不再只有 HTTP `/api/diagnostics`。

**步骤**
1. 新建 `core/src/diagnostics.rs`，提供：
   - `pub async fn build_diagnostics(core: &AppCore, probe: bool) -> Value`：把 `http_server.rs` 里现有 `build_diagnostics`、`uptime_secs`、`probe_url`、`read_process_memory` 逻辑迁入（或复制后让 http_server 调用新模块，删除旧实现避免重复）。
   - `pub async fn run_selfcheck(core: &Arc<AppCore>) -> Value`：依次执行并记录 `{name, ok, ms, error?}`，建议步骤：
     1. `local`：core.info（版本/target/mediaBaseUrl/dataDir 可用）；
     2. `media`：媒体服务是否启动（`!core.media_base_url().is_empty()`）；
     3. `home`：调用 `core.act_home`（或 dispatch）并判断 `continue/channels/forYou` 存在；
     4. `search`：`q="逆袭", page=1`，判断 `items` 非空；
     5. `suggest`：`q="t"`，判断 `items/series`；
     6. `play`：取上一步 search 第一条 `id` → 调 `detail lite=true` 取第一集 `vid` → 调 `play q="1080p"`，判断 `mediaUrl` 非空（不做真实拉流，仅解析）。
     每步单独 `tokio::time::timeout(Duration::from_secs(8))`，失败不中断后续。
2. `core/src/lib.rs` 增加 `pub mod diagnostics;`。
3. `core/src/runtime.rs` 的 `dispatch_with` 增加两个分支：
   - `"core.diagnostics"`：`probe = pbool(params,"probe")`，返回 `diagnostics::build_diagnostics(self, probe).await`（在 `session_isolation()` 时与 `/api/diagnostics` 保持同样脱敏）。
   - `"core.selfcheck"`：返回 `diagnostics::run_selfcheck(self).await`。
4. `core/src/http_server.rs`：
   - `/api/diagnostics` 改用 `diagnostics::build_diagnostics`；
   - `/api/call` 的 Web 隔离禁止列表加入 `"core.selfcheck"`（`core.diagnostics` 允许但返回脱敏结果）。
5. `sdk/API_SPEC.md` 增加两个 Action 说明与返回示例。

**验收**
```bash
RUSTFLAGS="-D warnings" cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --lib
# 手动：启动后
curl -s -X POST http://127.0.0.1:8780/api/call -H 'Content-Type: application/json' -d '{"action":"core.selfcheck","params":{}}'
```
返回包含 `steps[]`，每步 `ok/ms`；Web 隔离模式下 `/api/call core.selfcheck` 返回 403。

---

### S0.4 设计 token 文档与体验基线

**目标**：三壳共用一套视觉口径；后续性能/体验指标有基线可对比。

**步骤**
1. 新建 `docs/design-tokens.md`：
   - 颜色：从 `web-ui/shared/tokens.css` 取浅/深两套（背景、surface、primary `#15803d`/`#4ade80`、gold、danger、文字层级）；给出 Flutter 与 Java TV 映射表。
   - 字号阶梯：TV 10-foot（放大 1.25×）、车机（≥24sp 正文/标题）、手机（12/14/16/20/26）、弹窗/按钮。
   - 间距 4/8/12/16/24、圆角 7–10/14/99、动效 160/220/300ms 与缓动 `cubic-bezier(.22,1,.36,1)`。
   - 焦点环：主色描边 2px + 内/外扩 2px + 底色提升；指针 hover 复用同一高亮但独立状态。
   - 触控目标：手机/平板 ≥48dp，车机 ≥56dp，TV 卡片最小 9:16 海报。
   - 断点：Width compact<600 / medium 600–839 / expanded 840–1199 / large ≥1200；Height short<480；Aspect ultrawide≥2.2、tall。
2. 新建 `docs/experience-baseline.md`（或并入 plan 附录）：参考机型跑一遍并填表：
   - 冷启动到首页可交互（`adb shell am start -W` / 秒表）、首帧时间、滚动帧率（`adb shell dumpsys gfxinfo <pkg>` 或 Flutter DevTools）、旋转/分屏是否黑屏、跨端同步延迟。
   - 后续每阶段对照基线，不回退。

**验收**：两份文档存在且被 `docs/multi-platform-plan.md` 引用；基线表已填参考机型实测值（至少手机与 Windows）。

---

### S0.5 Flutter 自适应骨架

**目标**：建立 `WindowSizeClass / FormFactor / InputMode / PerfTier / AdaptiveScope`，去掉全局 FittedBox 缩放；暂不重排所有页面。

**改哪里**
- 新增 `apps/mobile/lib/core/adaptive/window_size.dart`：
  ```dart
  enum WidthClass { compact, medium, expanded, large, xlarge }
  enum HeightClass { short, regular, tall }
  enum AspectClass { normal, ultrawide, tall }
  class WindowSizeClass {
    final WidthClass width; final HeightClass height; final AspectClass aspect;
    final double w, h;
    const WindowSizeClass(...);
    factory WindowSizeClass.fromSize(Size s) { /* 断点见 design-tokens.md */ }
    bool get isCompact => width == WidthClass.compact;
    bool get isExpandedOrMore => width.index >= WidthClass.expanded.index;
    int get gridColumns => /* 由宽度算默认列数，页面可按卡片 minWidth 覆盖 */ 2;
  }
  ```
- 新增 `device.dart`：`enum FormFactor { phone, tablet, car }`；`DeviceContext`（`formFactor/isCar/sdkInt/supportsPip`）；`detectDeviceContext()` 调用 MethodChannel `lvguo_mobile/native` 的 `getDeviceContext`，失败回退按最短边判断 phone/tablet；`const String.fromEnvironment('LVGUO_FORM_FACTOR')` 可强制 car/phone/tablet。
- 新增 `input_mode.dart`：`enum InputMode { touch, pointer, remote, keyboardMouse }`；`InputModeController extends ChangeNotifier`，用根 `Listener(onPointerDown/onPointerHover)` 与 `HardwareKeyboard.instance.addHandler` 更新。
- 新增 `perf_tier.dart`：`enum PerfTier { low, mid, high }`；规则：car → low/mid；窗口 short 或窗口面积 < 屏 60%（分屏）→ 至少 mid 降档；`PerfTier.low` 关闭模糊/shader。
- 新增 `adaptive_scope.dart`：`AdaptiveScope extends InheritedWidget` 暴露 `window/device/input/perf`，`AdaptiveScope.maybeOf(context)`；在 `main.dart` 的 `MaterialApp.builder` 用 `LayoutBuilder` 包裹并下发；注册 `WidgetsBindingObserver.didChangeMetrics` 在 `LvguoMobileApp` 重算（主要用于 PerfTier）。
- `apps/mobile/lib/main.dart`：删除 `isPortraitPhone` + `FittedBox` 360dp 整体缩放分支（约 [main.dart:83](../../apps/mobile/lib/main.dart)），保留 `MediaQuery.textScaler: TextScaler.noScaling` 改为 `mq.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.3)`（按 Flutter 版本 API 核对）。
- `apps/mobile/android/app/src/main/kotlin/ink/pengfei/lvguo_mobile/MainActivity.kt`：在 `lvguo_mobile/native` MethodChannel 增加 `"getDeviceContext"`：
  ```kotlin
  "getDeviceContext" -> {
      val uiMode = (getSystemService(Context.UI_MODE_SERVICE) as UiModeManager).currentModeType
      val isCar = uiMode == Configuration.UI_MODE_TYPE_CAR ||
          packageManager.hasSystemFeature(PackageManager.FEATURE_AUTOMOTIVE)
      result.success(mapOf(
          "isCar" to isCar,
          "sdkInt" to Build.VERSION.SDK_INT,
          "supportsPip" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O),
          "smallestWidthDp" to resources.configuration.smallestScreenWidthDp
      ))
  }
  ```
- `apps/mobile/lib/core/native_bridge.dart`：加 `Future<Map<String, dynamic>> getDeviceContext()` 封装（异常返回默认）。
- 单测：`apps/mobile/test/adaptive/window_size_test.dart` 覆盖 360×760、760×360、800×1280、1280×800、1920×720（sw 需换算 dp 逻辑尺寸）、短高度、ultrawide。

**验收**
```bash
cd apps/mobile && flutter analyze && flutter test && cd ../..
```
现有页面在 360×760 / 800×1280 冒烟运行不破版（临时仍用旧 `Responsive` 判断，下一步替换）。

---

### S0.6 CI 加入 Flutter 检查

**改哪里**：`.github/workflows/release.yml` 的 `test` job（现跑 Rust clippy/test + web-ui node -c）。
- 增加 `subosito/flutter-action@v2`（`channel: stable` 或固定 `flutter-version: 3.27.4`），工作目录 `apps/mobile` 执行 `flutter pub get`、`flutter analyze`、`flutter test`。
- 保持 `RUSTFLAGS=-D warnings` 与 `cargo test --workspace`；若 e2e 测试依赖外网，给 `cargo test` 拆成 `--lib` 或按需加 `--exclude`，不要默默忽略。

**验收**：本地 YAML 语法检查（`python3 -c "import yaml,sys;yaml.safe_load(open('.github/workflows/release.yml'))"`）；推送分支触发 `test` job 通过。

## P1 手机 / 平板多屏（Flutter）

> 目录：以下 `apps/mobile/...` 均指并入后的 Flutter 工程。修改前先读对应页面现有 `cols`、`MediaQuery` 用法。

### S1.1 自适应外壳（Shell）

**目标**：导航按窗口宽度在「底部胶囊 / 窄 rail / 完整侧栏」间切换；不再用 `Responsive.isTablet` 两档。

**步骤**
1. `apps/mobile/lib/pages/shell_page.dart`：用 `AdaptiveScope.of(context).window` 决定导航形态：
   - `compact`：底部胶囊导航（现有样式）；
   - `medium`：左侧窄 rail（图标 + tooltip/短标签）；
   - `expanded` 及以上：左侧完整侧栏（图标 + 文字 + 当前高亮）；
   - 内容区用 `Expanded` + `LayoutBuilder`，底部 padding 随导航形态变化（不再固定 `92 + padding`）。
2. 安全区：`MediaQuery.paddingOf` / `viewPadding` / `viewInsets` 分开用；键盘弹出时导航让位（`viewInsets.bottom > 0` 时隐藏底部胶囊）。
3. `apps/mobile/lib/core/theme.dart` 的 `Responsive.isTablet` 改为委托 `WindowSizeClass`（保留旧 API 先兼容，后续页面逐一替换）。

**验收**：360×760（compact）、800×1280（medium）、1280×800（expanded）下 shell 布局正确；`flutter test` 新增 shell 尺寸测试。

---

### S1.2 页面逐个响应式改造

**目标**：所有页面在任意窗口宽度/高度下无溢出、无不可达控件；网格列数由可用宽度计算。

**通用做法**
- 列表/海报网格：`SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: ...)`（手机约 120–150dp 最小卡宽，平板/车机 160–200dp）或 `LayoutBuilder` 现算列数，替换固定 `cols`。
- 尺寸判断一律用 `LayoutBuilder` 的 constraints 或 `AdaptiveScope.window`，禁止 `MediaQuery.of(context).size` 取全屏尺寸做布局。
- `short` 高度档（<480dp）：隐藏/压缩首页大横幅、压缩顶栏、列表转紧凑行。
- 动画/高度用 flex/sliver，避免固定高度在矮窗溢出。

**逐文件清单**
| 文件 | 改造要点 |
| --- | --- |
| `lib/pages/home_page.dart` | 海报列数按宽度（compact 2–3、medium 4–5、expanded 5–7）；横幅高度按 `window.height`（short 隐藏）；底部 inset 用 shell 提供的值；继续观看行支持横滑/换行 |
| `lib/pages/feed_page.dart` | 竖屏全屏；横屏/分屏用居中 16:9 舞台 + 两侧信息；控制按钮大小随窗口；保留 `PageController` 当前页 |
| `lib/pages/rank_page.dart` | 横向榜单胶囊 + 网格自适应；短高度下胶囊条可横滑 |
| `lib/pages/browse_page.dart` | 筛选栏在 compact 折叠为底部按钮，expanded 固定左栏；网格自适应 |
| `lib/pages/search_page.dart` | compact 单栏；medium+ 左历史/热榜 + 右结果；`viewInsets` 键盘弹出时结果仍可滚；`admitsInput` 不主动抢焦点 |
| `lib/pages/detail_page.dart` | expanded 双栏（左海报/标题/按钮/简介/演职员 ≈35%，右选集 ≈65%）；medium/compact 单栏；选集按 20/30 集分组，当前集自动滚入视野；主按钮“继续第 N 集”，次按钮“从头” |
| `lib/pages/me_page.dart`、`lib/pages/settings_page.dart`、`lib/pages/downloads_page.dart`、`lib/pages/login_page.dart`、`lib/pages/creator_page.dart` | 单列居中限宽（约 720dp）；expanded 设置双栏；下载列表在小窗不溢出；登录页键盘弹出可滚 |
| `lib/widgets/comment_sheet.dart`、`lib/widgets/danmaku_layer.dart` | 弹层用 `showModalBottomSheet` 时自适应高度/最大高度；弹幕层按新尺寸重算轨道，不重建播放器 |
| `lib/core/theme.dart` | `Responsive` 内部改用窗口分级；文本缩放上限 1.3 的策略由 `main.dart` 统一 |

**验收**：`apps/mobile/test/adaptive/` 增加页面级尺寸测试（360×760、760×360、800×1280、1280×800、1920×720、短高度 + 键盘 insets）；`flutter analyze && flutter test` 通过；真机/模拟器冒烟无 overflow 日志。

---

### S1.3 PlayerSession 状态提升与旋转修正

**目标**：播放会话脱离页面生命周期；旋转/分屏/拖分隔条不中断、不丢进度。

**步骤**
1. 新建 `apps/mobile/lib/core/player_session.dart`：
   - 持有：`VideoPlayerController`、`seriesId/title/cover`、`episodes[]`、`currentIndex`、当前 `vid`、播放进度保存、清晰度、`isFullscreen`、`isPip`、弹幕/评论面板开关状态、下一集预载控制器。
   - 提供：`openSeries(...)`、`playEpisode(index)`、`togglePlay`、`toggleFullscreen(context)`、`enterPip()`、`dispose()`、`ValueListenable/ChangeNotifier` 通知；进度每 10s/暂停/退出调用 `progress.report`。
   - 播放器创建与释放只在这里；页面销毁（切 tab/返回）不 dispose 会话（除非用户退出播放或切换剧集）。
2. `lib/pages/player_page.dart`：
   - 不再自己创建/销毁 `VideoPlayerController`，改为监听 `PlayerSession`；HUD、选集、弹幕、评论弹层从会话取状态。
   - 删除退出全屏时强制手机锁 `portraitUp` 的分支（约 [player_page.dart:659](../../apps/mobile/lib/pages/player_page.dart#L659)）；仅在进入沉浸式全屏时锁横屏，退出时恢复全方向（竖屏页面布局由 `AdaptiveScope.window` 自适应，不靠锁方向）。
   - 播放器容器用 `AspectRatio`/`FittedBox` 仅作用于视频画面（letterbox），不作用于页面。
3. `apps/mobile/lib/pages/feed_page.dart` 的预载/切换也改为通过 `PlayerSession`（或复用同一控制器交接逻辑），保证竖滑/切集 0ms 交接。

**验收**：模拟器/真机：播放中旋转、进分屏、拖分隔条：无重新缓冲、无黑屏、进度误差 <1s；`flutter test` 覆盖 session 生命周期（可用 fake controller 或 widget test 最小验证）。

---

### S1.4 PiP、音频焦点与多窗口事件

**目标**：PiP 进出、分屏失焦/恢复、音频被打断都按约定处理。

**步骤**
1. `apps/mobile/android/app/src/main/AndroidManifest.xml`：
   - `<activity>` 显式加 `android:resizeableActivity="true"`；
   - `configChanges` 补 `navigation`；确认保留 `supportsPictureInPicture="true"`、`adjustResize`；不写 `screenOrientation`。
2. `apps/mobile/android/app/src/main/kotlin/ink/pengfei/lvguo_mobile/MainActivity.kt`：
   - 覆写 `onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration)`，向 Dart 发送事件（可在现有 `lvguo_mobile/native` 之外加 `EventChannel("lvguo_mobile/player_events")`，或复用 updateEventChannel 扩展消息类型）。
   - 覆写 `onTopResumedActivityChanged(isTopResumedActivity: Boolean)` 发送前台/失焦事件。
   - 注册 `AudioManager.AudioManager.OnAudioFocusChangeListener`：请求 `AUDIOFOCUS_GAIN`；失焦（LOSS/LOSS_TRANSIENT）发送事件；恢复（GAIN）发送事件。
   - 确认现有 `enterPictureInPictureMode` 方法可从 Dart 调用（约 [MainActivity.kt:348](../../apps/mobile/android/app/src/main/kotlin/ink/pengfei/lvguo_mobile/MainActivity.kt#L348)）。
3. Dart 侧：
   - `native_bridge.dart` 增加对应事件流（`EventChannel.receiveBroadcastStream()` 解析）。
   - `PlayerSession`：
     - `isPip` 状态更新；PiP 进入不暂停，回到 App 恢复播放页/全屏状态与原进度；
     - 收到音频焦点 LOSS/非 top-resumed：默认暂停并在恢复时继续（设置项“后台继续播放”可覆盖）；
     - `AppLifecycleState.resumed` 时调用 `LvguoCore.instance.reviveMedia()`（`main.dart` 已有 15s 节流，保留）。

**验收**：手动清单——播放中按 Home 进 PiP → 回来恢复播放页与进度；分屏中切到另一应用再回来：按设置暂停/恢复；导航类音频播报（可用系统 TTS 或音乐 App）打断后恢复；旋转/分屏 Activity 未被重建（logcat 无 onDestroy/重新 init core）。

---

### S1.5 分屏/旋转边界与可选进程恢复

**步骤**
1. 覆盖 `docs/multi-platform-plan.md` 5.5 节全部场景：播放中旋转、拖分隔条、分屏中全屏、键盘弹出、折叠屏开合、熄屏/锁屏、PiP、来电/导航打断。
2. 可选（P1 末尾）：录制最近播放路由（seriesId/vid/position/tab）到本地偏好；冷启动恢复到上次播放（或至少续播进度）。
3. 若页面管理依赖 `Navigator` 深层路由，分屏/旋转不得被 `restoration` 重置；必要时把 `PlayerPage` 模态覆盖层化。

**验收**：第 5.5 节表格逐项勾选通过；无 overflow 异常日志；`flutter test` 加窗口 metrics 变化测试。

---

### S1.6 性能分级（PerfTier）落地

**步骤**
1. 盘点 `liquid_glass_widgets`、`ProgressiveBlur`、`shader`（`shaders/liquid_glass.frag`）、模糊/阴影/大图解码的使用点（`widgets/glass.dart`、`core/theme.dart`、`main.dart` 初始化）。
2. `PerfTier.low` 时（车机、分屏窄窗、低内存）：
   - 用不透明 `Container` 替代 `ProgressiveBlur`/BackdropFilter；
   - 关闭液态玻璃 shader 预加载与使用；
   - 减少大图解码尺寸、关闭/减少预载；
   - 缩短或关闭模糊过渡动画。
3. `PerfTier.mid` 减弱模糊；`high` 保持现状。在 `AdaptiveScope` 中下发，组件通过 `PerfTierScope`/`AdaptiveScope.maybeOf` 读取；切换窗口尺寸时重建但不重建 `PlayerSession`。

**验收**：分屏/小窗自动降档（可通过调试页显示当前 PerfTier）；低档下页面滚动无明显掉帧；`flutter analyze/test` 通过。

---

### S1.7 Core P1 能力补充（与 S1.2 并行可做）

**目标**：把调研中确认要补的 P1 能力落到 Core，并保持 ABI v1 兼容。

**1) 搜索内容类型过滤**（`core/src/upstream/content.rs`、`core/src/runtime.rs`）
- 先确认上游搜索接口是否支持类型/频道参数（在 `app_search`/`web_search` 的 query 里是否存在 `tab_type`/类型字段；若上游支持则直接透传并保留 `contentType` 参数映射；若不支持则对返回结果按类型字段过滤并在无结果时回退不过滤，并在 `API_SPEC` 注明）。
- `search` Action 增加可选参数 `contentType`（枚举：`short_play/ai_playlet/comic/human` 或上游 id 字符串，缺省不过滤；string 过滤）；`act_search` 解析后传入 `content.search_with_type`（或扩展现有函数，保留旧签名内部调用）。
- 同步 `category.options` 已有 `all/human/comic_series_rank/ai_playlet` 与 `home.channels`（16/36/39）能力在 UI 暴露（S1.8）。

**2) 游客本地收藏 / 预约**（`core/src/upstream/account.rs`、`core/src/runtime.rs`）
- `library.json`（已加密 `LVG1:`）扩展字段 `favorites: []`、`reservations: [{online, ...}]`；为游客提供本地读写。
- `favorites.list` / `reservation.set` / `reservations.list`：未登录时不再返回空/报错，改为读写本地库；登录后保留现有云端逻辑，并在登录成功时可把本地收藏/预约合并上传（失败静默保留本地，类似 `localOnly` 语义）。
- 新增单测：游客收藏/预约增删查；登录后读云端；文件仍为密文。

**3) 媒体批量预热**（`core/src/media_server.rs`、`core/src/runtime.rs`）
- 新增 Action `media.prefetch`：参数 `items: [{vid, q}]` 或单个 `{vid, q}`；对每项调用 `MediaServer::prefetch`（如 `q` 空用 `1080p`/默认档），返回 `{accepted, items:[{vid,q}]}`。
- 新增 `media.prefetch.status`（可选）：传 `vid/q` 查询元信息缓存是否已就绪（在 `MediaServer` 暴露只读快照方法，如 `has_meta(vid,q)`）；没有就绪返回 `ready:false`。
- `media_server.rs` 需提供只读查询方法（不改动现有流式逻辑）。

**4) 文档与测试**：更新 `sdk/API_SPEC.md`；`cargo clippy --workspace --all-targets -- -D warnings` 与 `cargo test --workspace --lib` 通过；新增单测覆盖参数解析与本地库合并。

---

### S1.8 搜索/游客/预载 UI 接入与 P1 验收

1. `search_page.dart` 增加类型筛选 Chip（全部/短剧/AI真人/漫剧）调用 `search.contentType`；`home_page.dart` 暴露 `home.channels` 返回的漫剧/真人剧 Tab（若无则隐藏）。
2. 收藏/预约在游客态直接可用（Core 已兜底），登录后调用 `progress.report` 等同步；UI 展示“仅本机/已同步”状态。
3. `PlayerSession` 接入 `media.prefetch`（下一集/下下集预热）；`play` 的 `prefetch=true` 保留用于单集。
4. 跑完 `docs/multi-platform-plan.md` 第 11 节手机/平板矩阵与 11.2 量化指标；记录基线对比。

**验收**：P1 全部验收项通过；`cargo clippy/test`、`flutter analyze/test` 通过；提交按 S 编号拆分。

## P2 车机专项（Android 车机）

### S2.1 `car` flavor 与 Manifest overlay

**改哪里**：`apps/mobile/android/app/build.gradle.kts`、新增 `apps/mobile/android/app/src/car/AndroidManifest.xml`（及可选 `src/car/res/values/strings.xml`）。

**步骤**
1. `build.gradle.kts` 增加：
   ```kotlin
   flavorDimensions += "form"
   productFlavors {
       create("mobile") { dimension = "form"; applicationId = "ink.pengfei.lvguo_mobile" }
       create("car") {
           dimension = "form"
           applicationId = "ink.pengfei.lvguo_mobile.car"
           applicationIdSuffix = ""   // 或上面直接指定完整 id，二选一
           versionNameSuffix = "-car"
       }
   }
   ```
   应用名改为 `@string/app_name`（`src/main/res/values/strings.xml` 为“绿果”，`src/car/res/values/strings.xml` 为“绿果车机”），或在 overlay manifest 用 `tools:replace="android:label"`。
2. `src/car/AndroidManifest.xml`：
   ```xml
   <manifest xmlns:android="http://schemas.android.com/apk/res/android">
     <uses-feature android:name="android.hardware.type.automotive" android:required="false" />
     <application android:label="绿果车机" />
   </manifest>
   ```
   确认主 Manifest 的 `resizeableActivity="true"`、不锁方向继续生效（车机半窗分屏）。
3. 构建命令：
   ```bash
   cd apps/mobile
   flutter build apk --release --flavor mobile
   flutter build apk --release --flavor car --dart-define=LVGUO_FORM_FACTOR=car
   ```
   产物在 `build/app/outputs/flutter-apk/`（后续 CI 复制为 `LvguoMobile-*.apk` / `LvguoCar-*.apk`）。

**验收**：两个 flavor 都能出包且同机可共存安装；车机包桌面图标名“绿果车机”。

---

### S2.2 车机识别与低内存初始化

**步骤**
1. `lib/core/adaptive/device.dart`：`FormFactor.car` 判定 = `LVGUO_FORM_FACTOR == 'car'`（dart-define）或 MethodChannel `getDeviceContext().isCar`（`UI_MODE_TYPE_CAR` / `FEATURE_AUTOMOTIVE`）。
2. `lib/core/lvguo_core.dart` 的 `lvguo_init` 配置：
   - `hostKind`: car → `'android-car'`；其他 Android → `'android-phone'` / `'android-tablet'`（按 FormFactor）；
   - `lowMemory`: car 为 `true`（其余按设备）；
   - 按需传 `options.downloadDir`（车机外部应用目录，见 S2.6）。
3. `PerfTier`：car 默认 `low`（或 `mid`，按实测），关闭模糊/shader（依赖 S1.6）。

**验收**：车机 flavor 启动后 `core.info` 返回 `hostKind=android-car`；调试页显示 PerfTier=low/mid。

---

### S2.3 车机 UI（大触控/超宽/竖屏/半窗）

**步骤**
1. `AdaptiveScope` 的 `formFactor == car` 时启用车机外壳：顶部精简 Dock（继续观看/搜索/收藏/下载/历史）+ 大按钮（≥56dp，视觉可 ≥64dp）；`lib/pages/shell_page.dart` 增加 car 分支。
2. `home_page.dart`（car）：首屏“继续第 N 集”大卡（单击直达）+ 搜索/下载/历史大卡 + 继续观看/最近竖版海报（9:16）网格；弱化大横幅。
3. 屏幕档适配：
   - 1920×720 / 2560×720：`short + ultrawide`，两栏横排（左：继续看+入口；右：海报行）；
   - 1280×800 / 1920×1080 / 半窗 960×720：常规自适应网格；
   - 1080×1920 竖屏：`tall + compact/medium`，单列大卡；
   - 夜间默认深色：`ThemeMode.dark` 跟随系统夜间（`UiModeManager`/`DisplayManager` 或 MediaQuery platformBrightness）；启动页/播放页避免白闪。
4. 触控目标检查：主要按钮 ≥56dp、行高加大；去掉 hover-only 交互；滚动区域多点触控不冲突。
5. 播放页 car 分支：全窗口自适应，单击画面呼出/隐藏 HUD；控件大尺寸。

**验收**：第 11 节车机矩阵 5 种窗口尺寸下无溢出、关键操作可达；夜间深色默认。

---

### S2.4 行车安全提示（仅提示，不拦截）

**范围确认**：不做行车限制拦截（不读车辆速度/UX 限制、不自动暂停、不禁止播放），只在车机界面展示安全提示文案。

**步骤**
1. 在车机外壳（`lib/pages/shell_page.dart` 的 car 分支或 `home_page.dart` 车机首页）放置一条非侵入提示，例如顶部/底部小字：“行车请注意安全，建议驻车观看”。
2. 播放页在车机形态（`AdaptiveScope.of(context).device.isCarForm`）下可显示一次轻量提示（首次进入播放页 toast 或 HUD 小字），不阻塞播放、不改变播放状态。
3. 不新增行车限制门禁/车辆 API 依赖；`MainActivity` 不需要 `getCarRestrictions` 通道。
4. 在车机设置/关于页或 `使用说明.txt` 写明“驾驶时请遵守当地法规，注意行车安全”。

**验收**：车机模式可见提示文案；播放、切集、下载均不被限制。

---

### S2.5 方向盘媒体键、MediaSession 与音频焦点

**步骤**
1. 检查 `MainActivity.kt` 现有 `MediaSession`（已存在）与播放状态同步逻辑；补充 `onKeyDown`/`MediaSession.Callback` 拦截 `KEYCODE_MEDIA_PLAY_PAUSE / PLAY / PAUSE / NEXT / PREVIOUS` 并转发 Dart（`mediaKey` 事件或方法调用）。
2. `PlayerSession` 映射：PLAY_PAUSE → togglePlay；NEXT/PREVIOUS → 按选集列表切集（没下一集时忽略并提示）；同时通过现有媒体会话同步元数据与播放状态。
3. 音频焦点：S1.4 已实现；车机额外验证导航播报打断后恢复、来电后不自动续播（按通话结束状态）。
4. 验证命令：`adb shell input keyevent 85`（播放暂停）、`87`（上一曲）、`88`（下一曲）。

**验收**：车机/模拟器按键可控制；系统媒体控制中心显示当前剧集并可切集。

---

### S2.6 下载策略增强（Core P2 + UI）

**步骤**
1. `core/src/models.rs` `DownloadSettings` 新增（camelCase 序列化自动生效）：
   ```rust
   #[serde(default)] pub wifi_only: bool,          // 默认 false
   #[serde(default)] pub storage_quota_mb: u64,    // 0 = 不限制
   ```
   `default_for` / `normalize` 补充默认与清洗（例如 `storage_quota_mb.clamp(0, 1_048_576)`）。
2. `core/src/downloader.rs`：
   - 在 `add` / `add_batch` 排队前检查配额：已完成任务占用 + 运行中任务预估 > 配额（>0 时）→ 拒绝并返回可读错误（如“超出下载存储配额”）；
   - 下载过程中磁盘写满/超限：任务失败并给出 error，不崩溃；提供 `download.action` `clear_completed` 释放占用（已有）；
   - `wifi_only` 仅持久化配置（Core 不感知网络），由宿主在非 Wi-Fi 时调用 `download.action pause_all`，恢复 Wi-Fi 时仅恢复因网络暂停的任务（宿主维护标记，避免恢复用户手动暂停的任务）。
3. Flutter/车机 UI：
   - `settings_page.dart` / `downloads_page.dart` 增加“仅 Wi-Fi 下载”开关、存储配额输入/滑块（调用 `download.settings.set`）；
   - `MainActivity.kt` 注册 `ConnectivityManager.NetworkCallback`：非计费网络变化时通知 Dart `networkChanged {wifi: Bool}`；`DownloadPolicy` 控制器按 `wifiOnly` 与 `wifi` 状态 pause_all/resume。
   - 车机默认下载目录：`path_provider` 可取的外部应用目录，初始化/首次运行写入 `download.settings.set.downloadDir`。
4. 更新 `sdk/API_SPEC.md` 的 `DownloadSettings` 字段；`cargo test --lib` 补 normalize/配额单测。

**验收**：车机设 Wi-Fi-only 后断开 Wi-Fi 任务暂停、连回恢复；配额满时新任务被拒且提示清楚；重启保留设置。

---

### S2.7 车机回归与验收

- AAOS 模拟器（Android Studio Automotive with Play Store / 或普通模拟器设 `wm size 1920x720`）覆盖：1920×720、1280×800、1920×1080、1080×1920、半窗 960×720/640×480。
- 逐项勾选第 11 节车机验收；记录冷启/起播基线对比；`cargo clippy/test`、`flutter analyze/test` 全绿。

---

## P3 TV / 华为智慧屏（`hosts/android-tv`）

> 目录：`hosts/android-tv/src/ink/pengfei/lvguo/`；构建脚本 `hosts/android-tv/build_apk.py`（minSdk 23 / targetSdk 28，默认参数见脚本 `--version-name/--version-code/--abi/--out`）。

### S3.1 智慧屏遥控真实事件探测（第一步必做）

**步骤**
1. 在 `RootActivity` 或新调试 Activity 中临时加事件探针（tag `LvguoPointerProbe`）：覆写 `dispatchGenericMotionEvent`、`dispatchTouchEvent`、`onHoverEvent`，打印 `MotionEvent.getSource()`、`getActionMasked()`、`getToolType(0)`、`getAxisValue(AXIS_X/Y/HSCROLL/VSCROLL)`、`getButtonState()`。
2. 在华为智慧屏 4.3 上分别操作：指针移动、指针点击、滚轮上下/左右、方向键、返回/主页/菜单键、播放页指针移入。
3. 把实测结论写入 `docs/pointer-probe-notes.md`（事件类型、source、action、坐标是绝对/相对、是否能 hover、点击是否表现为 touch）。
4. 结论决定 `InputRouter` 的事件分支（尤其：`SOURCE_MOUSE` 绝对派发 vs 触摸模拟 vs 相对位移）。

**验收**：文档记录一次完整抓取；Android TV 普通方向键无变化。

---

### S3.2 三模输入层 `InputRouter`

**新增**：`hosts/android-tv/src/ink/pengfei/lvguo/ui/InputRouter.java`（或 `input/` 包）；接入 `RootActivity.java`、`PlaybackHostActivity.java`。

**步骤**
1. `InputRouter` 能力：
   - `hover`：指针/触摸移动落到可交互控件时显示与焦点一致的高亮（描边+底色），不强制抢占方向键逻辑焦点；点击后把该控件 `requestFocus()` 同步为逻辑焦点；
   - `click`：统一调用 `performClick()`/现有 `onClick`（`SOURCE_MOUSE` 的按钮事件与触摸点击都走同一路径）；
   - `scroll`：`dispatchGenericMotionEvent` 拦截 `ACTION_SCROLL`，带 `AXIS_VSCROLL/AXIS_HSCROLL` 分发到当前页面的滚动容器；`HScrollRow/CardGrid/ListView/选集面板/评论面板` 支持滚轮；
   - 指针悬停时不要触发 TV 的“聚焦音效/放大”副作用；方向键事件后自动回到焦点提示样式；
   - 光标：依赖系统鼠标指针显示（不要 `setPointerIcon(null)`）；静置后由系统隐藏。
2. 接入所有自定义控件（逐个列清单，改完勾掉）：
   `ui/widget/PosterCard.java`、`HScrollRow.java`、`CardGrid.java`、`FocusScrollView.java`、`DetailPanel.java`、`TvDialog.java`、`PinDialog.java`、`LetterKeyboard.java`、`LoginPrompt.java`、`ResumePrompt.java`、`TimeDialog.java`、`TimeRangeDialog.java`、`UpcomingSeasonDialog.java`、`FavoriteActions.java`；页面：`HomePage.java`、`SearchPage.java`、`DetailPage.java`、`FeedPage.java`、`ListPage.java`、`FilterPage.java`、`MePage.java`、`SettingsPage.java`、`LoginActivity.java`；播放：`PlaybackHostActivity.java`（HUD 呼出/点击/进度条/选集/倍速条/清晰度菜单/弹幕/评论）。
3. 首页/详情/搜索/设置中原来只能靠 `onKeyDown` 触发的入口，新增点击入口或把点击映射到同一个 `performClick` 逻辑。
4. 控件可交互区域保证足够大（整卡点击，不只是图片）。

**验收**：先在 Android TV 模拟器确认方向键无回归（全流程冒烟）；再在华为智慧屏实机上，指针可完成：首页 → 搜索输字 → 详情 → 选集 → 播放 → 暂停/进度条/切集 → 登录；滚轮可滚首页/选集/评论；方向键仍可完整操作。

---

### S3.3 焦点状态机规范落地

**步骤**
1. 在 `RootActivity`/各 Page 实现：
   - 每页记录最后焦点视图（tag/id）与滚动位置，返回时恢复；返回键优先级：面板 → 控件层 → 全屏 → 页面 → 退出确认。
   - 播放页空闲 4s 隐藏控制条，焦点交还播放视图（隐藏控件不可聚焦）；控制条显示时上下/左右键语义符合规范（左/右 ±10s，长按加速；上进入进度条；下切集或选集入口按现状保留并写进帮助）。
   - 弹窗默认焦点停在取消/安全项，关闭后焦点回到触发控件。
2. 焦点视觉：描边 + 底色/亮度（现有 `focus-ring` 样式沿用/统一），不要用放大裁切；5% overscan 安全边距保持。
3. 搜索输入：保留九宫格/字母键盘与扫码输入；焦点经过输入框不自动弹 IME；首字母直达依赖 core `search` 已有能力。

**验收**：TV 模拟器 + 智慧屏：任意页面连续返回不丢焦点；播放中隐藏控件后焦点可被上下键接管（按现有逻辑）；无“焦点落在不可见 View”的情况。

---

### S3.4 华为智慧屏 4.3 安装与更新验证

**步骤**
1. 参照 `wowzhhlm/hongguo-tv-huawei-screen` 检查差异（不直接拷代码；若移植先登记 `THIRD_PARTY_NOTICES.md`）：
   - 若现有 targetSdk 28 在鸿蒙 4.3 或新设备上有解析/安装问题，评估升级 `targetSdk 30`（同步检查 `AndroidManifest.xml`、权限、`build_apk.py`）；
   - `apksigner` 同时启用 v1 + v2 签名；确认 universal APK（arm64 + armv7 内置）。
2. 实机安装路径验证：U 盘/文件管理/华为分享安装；记录“退出纯净模式 + 允许未知来源”指引到 `使用说明.txt`。
3. 更新验证：`UpdateManager` 应用内下载后拉起安装器在鸿蒙 4.3 上是否可用；不可用则增加“已下载，请手动安装”提示并给出文件路径/打开文件管理器（检查 `update/UpdateManager.java`、`UpdateInstaller.java`、`UpdateRelaunchReceiver.java`）。
4. 验证 4K 解码、Media3 拉本地 `/media` 流、返回/主页键、局域网手机遥控 `res/raw/companion.html` 不受指针改动影响。

**验收**：智慧屏实机安装成功；应用内更新成功或降级提示可用；4K 播放正常；TV/智慧屏两套输入都走通全流程。

---

### S3.5 TV 设置页接入诊断/自检

1. TV 壳通过 `CoreBridge`/`Repo` 调用 `core.diagnostics`（`probe:true`）与 `core.selfcheck`，在 `SettingsPage.java`/`AboutPage.java` 增加“接口自检 / 播放诊断”入口，展示每步 `ok/ms/error`；失败时可复制/展示详情。
2. 记录诊断信息到日志便于用户反馈（WebView/解码器档位若壳侧可获取，一并展示）。

**验收**：方向键/指针均可触发自检并看到结果。

---

### S3.6 TV / 智慧屏回归验收

- Android TV 模拟器（1080p）：方向键全流程与 3.3.6 一致。
- 华为智慧屏 4.3 实机：指针 + 方向键混用全流程、安装/更新、4K、手机遥控、扫码登录。
- 回归 D-pad 下无焦点丢失、无新崩溃；`build_apk.py` 产包成功；若移植第三方代码已登记 `THIRD_PARTY_NOTICES.md`。

## P4 Windows、Core 收尾与发布

### S4.1 Windows：web-ui 窄窗/高 DPI 与宿主窗口

**改哪里**：`web-ui/pc/app.css`、`web-ui/pc/app.js`、`web-ui/shared/*`、`hosts/pc/src/main.rs`。

**步骤**
1. `web-ui` 响应式：
   - `<1100px` 宽度：顶部/侧边导航折叠为精简形式（图标/紧凑标签）；顶部搜索框自适应；
   - `<900px`：详情/设置/搜索单列，海报网格用 `grid-template-columns: repeat(auto-fill, minmax(150px, 1fr))`，弹窗限宽 `min(560px, calc(100vw - 32px))`；
   - 播放页/弹层容器随窗口变化，不出现水平滚动条（`html,body{overflow-x:hidden}` 不能作为掩盖溢出的手段，要真正自适应）；
   - 检查 `web-ui/pc/index.html` 自定义标题栏 `win-ctrls` 在窄窗不被搜索框挤压。
2. `hosts/pc/src/main.rs`：
   - 窗口几何（x/y/w/h/maximized）持久化到 `<dataDir>/pc.window.json`；重启恢复前用当前显示器 `workArea` 校验，超出或显示器断开则回退主屏居中；设置最小窗口约 960×600；
   - 高 DPI：确认宿主按 Per-Monitor V2 感知（Win32 `SetProcessDpiAwarenessContext` / manifest `dpiAwareness=PerMonitorV2`），WebView 使用逻辑像素；验证 100%/150%/200% 缩放下不模糊、不截断；
   - 全屏落在当前屏幕，最大化/还原正常；`--headless`、`--browser` 参数不受影响。
3. `capabilities` JSON 已按 S0.2 更新；确认 `LV.caps` 在窄窗/全屏的布尔逻辑稳定。

**验收**：Windows 本地 960×600、1280×800、1920×1080、2560×1440（100%/150%/200%）：无错位、无水平滚动、播放/下载/设置页可用；重启恢复窗口位置；副屏断开后回主屏居中。

---

### S4.2 Core：应用更新完整性/续传/状态 + 错误分级（P2/P3 项）

**1) 应用更新**（`core/src/updater.rs`）
- `check_app_update`：解析响应里的可选 `sha256`（64 hex）与 `signature`（可选），加入 `AppUpdateCheckResult`。
- `download_app_installer`：
  - 已存在 `.part` 且服务器支持 Range 时用 `Range: bytes=<已下载>-` 续传，校验 `206/200` 分支；
  - 下载完成后若 `sha256` 非空则校验，不匹配删除临时文件并报错（绝不覆盖旧包）；完成后原子改名；
  - 可选签名校验（如提供公钥/ed25519 规范）在宿主侧实现或 core 内用已有依赖实现，保持“校验通过才可交给安装器”。
- 新增 `app.update.status`：返回 `<dataDir>/updates` 中最近一次下载/校验状态（`downloading/completed/failed`、进度、路径、错误），持久化到 `updates/app_update_status.json`。
- 在 `sdk/API_SPEC.md`、`sdk/UPDATE_SPEC.md` 补充查询参数/响应字段（`sha256`、续传行为）。

**2) 错误分级与冷却**（`core/src/upstream/content.rs`、`media_server.rs`，P3 可延后）
- `play`/`search` 返回的错误字符串中，对“空响应/限流/签名失败”区分并附带结构化字段（可在 `{ok:false, error, errorCode, retryAfterMs}` 或工具函数中统一）；
- `play` 对同一 `vid` 的空响应增加短时冷却（如 2–5s 内不重复打上游，直接返回冷却错误），成功后清除；避免 UI 重试风暴。

**3)** 测试：`cargo test --workspace --lib` 增加 updater 校验/续传/状态单测（可用本地 mock HTTP 或纯函数测试）；`cargo clippy` 零警告。

**验收**：`app.update.check` 返回 `sha256`；篡改 sha 校验被拒且旧包保留；断网后续传完成；`app.update.status` 可查。

---

### S4.3 Windows 键位与设置

**步骤**
1. 盘点 `web-ui/pc/app.js` 现有 `keydown` 监听（播放页与全局），补齐/对齐：`Space` 暂停、`←/→` 5s、`Ctrl+←/→` 30s、`↑/↓` 音量、`C/X` 调速、`Alt+Enter` 全屏、`F` 全屏、`Ctrl+滚轮` 缩放（如现有冲突以现有产品习惯优先并写文档）。输入框聚焦时（搜索/弹幕/评论输入）不拦截按键。
2. 设置页增加“快捷键”说明块（静态文案即可）；迷你窗/原生播放器入口保持原有逻辑。
3. 手动测试：播放中快捷键全部生效；弹幕/评论输入不被误触发。

**验收**：快捷键清单逐项通过；输入框场景不误触发。

---

### S4.4 CI / 发布矩阵

**改哪里**：`.github/workflows/release.yml`、`packaging/`、`README.md`、`使用说明` 模板。

**步骤**
1. `test` job：按 S0.6 加 Flutter analyze/test；Rust 测试保持；网络 e2e 测试按团队策略处理（保留但允许标注/重试）。
2. 新增/调整构建 job：
   - `build-tv-apk`：交叉编译 Android arm64/armv7 core → `python3 hosts/android-tv/build_apk.py --version-name … --version-code … --out dist/LvguoTV-<ver>.apk`（沿用现有 `build-android` 逻辑，产出更名 `LvguoTV`）；
   - `build-flutter-mobile` 与 `build-flutter-car`：`subosito/flutter-action` + `flutter build apk --release --flavor mobile|car`（car 加 `--dart-define=LVGUO_FORM_FACTOR=car`），重命名为 `LvguoMobile-<ver>.apk` / `LvguoCar-<ver>.apk`；签名用现有 `LVGUO_KEYSTORE*` / `LVGUO_KEY_ALIAS*`（`apps/mobile/android/app/build.gradle.kts` 已读取 `key.properties` 或环境变量）；
   - `build-windows`：继续产出 `LvguoPC-Setup-<ver>-win.exe` 与 web 包；
   - `build-ios`：按已确认范围**不再发布 iOS 包**（可保留 job 但禁用/删除发布步骤，避免误用旧产物）。
3. 发布：
   - `summary` 与 `publish-release` 增加新产物（`LvguoTV`/`LvguoMobile`/`LvguoCar`/`LvguoPC`），附 SHA-256；
   - 发行说明/`使用说明.txt` 增加：华为智慧屏 4.3 安装指引（退出纯净模式、允许未知来源、仅装 TV 版）、车机安装指引、HAP 不做；
   - 所有发行包附带 `THIRD_PARTY_NOTICES.md`（以及 `LICENSE`）；
   - 版本线：客户端统一 `4.0.0` 起，Core 独立 `core-v*`。
4. 本地预演：如无 Actions 环境，用相同命令本地构建三端产物验证脚本路径。

**验收**：YAML 合法；推 `v*` tag（或 workflow_dispatch）能产出全部客户端产物；产物名/版本/哈希正确；`THIRD_PARTY_NOTICES.md` 在发行包中。

---

### S4.5 跨端同步回归与文档收尾

1. 同账号在手机、平板、车机、智慧屏、TV、Windows 六端分别操作：播放进度、收藏、预约、历史删除 → 检查其他端“继续观看/历史”是否同步（≤30s 或切前台刷新）；游客本地数据与登录后合并正确。
2. Core 文档同步：`sdk/API_SPEC.md` 补齐本手册新增 Action/参数/字段（`core.diagnostics/selfcheck`、`search.contentType`、`media.prefetch*`、下载设置新字段、`app.update.*` 新字段、Web 隔离拦截列表），`sdk/UPDATE_SPEC.md` 更新；`docs/core-capability-map.md` 标记新增项。
3. 更新 `README.md`：版本号、产物下载表、目录结构（`apps/mobile`）、多端说明、构建命令。
4. 更新 `THIRD_PARTY_NOTICES.md` 登记表与参考清单。

**验收**：六端同步通过；文档一致无过期命令/路径。

---

### S4.6 发布前检查清单（逐项打勾）

- [ ] `cargo clippy --workspace --all-targets -- -D warnings` 通过
- [ ] `cargo test --workspace`（或约定子集）通过
- [ ] `node -c` 5 个前端文件通过
- [ ] `cd apps/mobile && flutter analyze && flutter test` 通过
- [ ] TV APK 构建成功并在 Android TV 冒烟通过
- [ ] 手机/平板/车机 APK 构建成功，版本号/签名正确、可共存
- [ ] 华为智慧屏 4.3 实机：指针 + 方向键 + 安装/更新验证通过
- [ ] Windows 安装包在 100%/150%/200% 与 960×600 窗口验证
- [ ] 六端同账号进度/收藏同步验证
- [ ] 所有移植代码已在 `THIRD_PARTY_NOTICES.md` 登记、文件头带来源说明
- [ ] `docs/experience-baseline.md` 与本次实测对比无回退
- [ ] 发行说明 + 使用说明 + LICENSE + THIRD_PARTY_NOTICES 已随包

---

## 附录 A：命令速查

```bash
# Rust 检查与测试
RUSTFLAGS="-D warnings" cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --lib
cargo test --workspace        # 含真实网络 e2e（extended_api_e2e / http_isolation_e2e）

# 前端语法
node -c web-ui/shared/compat.js && node -c web-ui/shared/core.js && node -c web-ui/shared/icons.js && node -c web-ui/shared/gpu_fx.js && node -c web-ui/pc/app.js

# Flutter（在 apps/mobile）
flutter pub get && flutter analyze && flutter test
flutter build apk --release --flavor mobile
flutter build apk --release --flavor car --dart-define=LVGUO_FORM_FACTOR=car

# Android TV APK
python3 hosts/android-tv/build_apk.py --version-name 4.0.0 --version-code 4000 --out dist/LvguoTV-4.0.0.apk

# 车机/平板模拟器尺寸
adb shell wm size 1920x720 && adb shell wm density 160   # 车机超宽
adb shell wm size reset && adb shell wm density reset
adb shell input keyevent 85   # 播放/暂停；87 上一曲；88 下一曲

# Web/PC 本地验证
cd hosts/web && cargo run -- --listen 127.0.0.1:8780 --data-dir ./tmp-data
curl -s -X POST http://127.0.0.1:8780/api/call -H 'Content-Type: application/json' -d '{"action":"core.diagnostics","params":{"probe":true}}'
curl -s -X POST http://127.0.0.1:8780/api/call -H 'Content-Type: application/json' -d '{"action":"core.selfcheck","params":{}}'
```

## 附录 B：每步完成定义（DoD）

1. 代码改动已提交到当前工作分支，提交信息对应步骤编号。
2. 该步骤的验收命令/手动清单全部通过，结果记录在提交说明或 PR。
3. 涉及的 `sdk/API_SPEC.md` / `docs/*` 已同步更新。
4. 若移植第三方代码：已在根目录 `THIRD_PARTY_NOTICES.md` 的“移植代码登记表”登记来源、commit、许可证、修改说明，并在文件头标注来源。
5. 未引入无关重构；未修改与任务无关的配置/依赖。

## 附录 C：第三方代码移植登记流程（GPL-3.0 可复用）

1. 确认上游许可证与 GPL-3.0 兼容（GPL-3.0/MIT/Apache-2.0/BSD 可；闭源/仅 Releases/无 LICENSE 不可复制代码）。
2. 仅复制需要的文件/片段，不要整仓拖入；在文件头加：`Adapted from <repo> (commit <sha>, <license>); modified by lvguo contributors.`。
3. 在 `THIRD_PARTY_NOTICES.md` 登记表新增一行（日期、项目、许可证、commit、落点、修改说明）；如整文件移植，复制 LICENSE 或注明上游许可文本位置。
4. 衍生代码继续按 GPL-3.0 分发；发行包随附 `THIRD_PARTY_NOTICES.md` 与 `LICENSE`。

## 附录 D：排查与回滚

- 功能开关：Flutter 端新增能力尽量挂在 `AdaptiveScope.window` / `formFactor` / `PerfTier` 下，可按形态快速回退；Core 新 Action 都是新增分支，不改变旧 Action 行为（ABI v1 兼容）。
- 回归定位：先看 `core.selfcheck` 每一步的 `ok/ms/error`，再看 `core.diagnostics`（probe=true）的更新/上游连通性；TV 壳看指针探针日志 tag `LvguoPointerProbe`。
- 数据兼容：所有 Core 数据文件写入都带 `LVG1:` 加密与备份（`.bak`），修改 `library.json` 结构时只增字段（serde default 兼容旧文件）。
- 发布回滚：客户端版本回退由 `v*` tag 重新发布；Core 单文件热更可 `core.update.rollback` 清 staged 文件并回退基线。

## 附录 E：任务追踪表（开工时逐项勾选）

- [ ] S0.1 并仓 `apps/mobile`
- [ ] S0.2 Core 能力协商 v2
- [ ] S0.3 `core.diagnostics` / `core.selfcheck`
- [ ] S0.4 设计 token 与体验基线
- [ ] S0.5 Flutter 自适应骨架
- [ ] S0.6 CI 加 Flutter 检查
- [ ] S1.1 自适应外壳
- [ ] S1.2 页面响应式改造
- [ ] S1.3 PlayerSession 与旋转修正
- [ ] S1.4 PiP / 音频焦点 / 多窗口事件
- [ ] S1.5 分屏/旋转边界与进程恢复
- [ ] S1.6 PerfTier 落地
- [ ] S1.7 Core P1（搜索类型过滤 / 游客本地收藏预约 / media.prefetch）
- [ ] S1.8 搜索/游客/预载 UI 接入与 P1 验收
- [ ] S2.1 car flavor + Manifest overlay
- [ ] S2.2 车机识别与 lowMemory 初始化
- [ ] S2.3 车机 UI（大触控/超宽/竖屏/半窗/夜间）
- [ ] S2.4 行车安全提示（仅提示，不拦截）
- [ ] S2.5 方向盘键 / MediaSession / 音频焦点
- [ ] S2.6 Core 下载策略增强 + 车机 UI
- [ ] S2.7 车机回归与验收
- [ ] S3.1 智慧屏遥控事件探测
- [ ] S3.2 `InputRouter` 三模输入
- [ ] S3.3 焦点状态机规范落地
- [ ] S3.4 智慧屏安装与更新验证
- [ ] S3.5 TV 设置页接入诊断/自检
- [ ] S3.6 TV/智慧屏回归验收
- [ ] S4.1 Windows web-ui 响应式 + 宿主窗口/DPI
- [ ] S4.2 Core 应用更新完整性/续传/状态 + 错误分级
- [ ] S4.3 Windows 键位与设置
- [ ] S4.4 CI/发布矩阵
- [ ] S4.5 跨端同步回归与文档收尾
- [ ] S4.6 发布前检查清单

