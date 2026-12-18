# 绿果多端方案（体验优先 · 定稿）

> 版本：v2.0（2026-12-18）· 状态：已按确认范围定稿，待开工
> 覆盖端：Android TV 大屏 / 华为智慧屏 4.3 / Android 车机 / Android 平板 / Android 手机 / Windows 电脑
> 约束：只做 Android 与 Windows；不做 iOS；不考虑纯血鸿蒙；`lvguo-mobile` 并入主仓；TV 与华为智慧屏共用同一 APK；Windows 保留现有 PC 宿主。

## 0. 结论：这是最佳方案吗？

**从体验出发的结论：在当前代码资产与风险条件下，这是性价比和体验综合最优的务实方案，但不是“理论最统一”的方案。** 只有补齐第 4 节的体验治理与第 11 节的量化验收指标后，才能称为“体验最佳”。

### 三种候选架构对比

| 方案 | 做法 | 体验优势 | 体验代价 / 风险 | 结论 |
| --- | --- | --- | --- | --- |
| A（采用）1 Core + 3 壳 | TV/智慧屏用现有原生 Java 壳，手机/平板/车机用 Flutter，Windows 用 Rust 壳 + web-ui | 每端按主输入形态做原生级交互：方向键/指针、触摸、键鼠；成熟能力不丢（Media3 4K、mpv、GPU 着色器、下载）；改动集中在 Flutter 自适应 | 3 套 UI 代码，存在功能/视觉漂移风险 | **综合最优** |
| B 全 Flutter | TV、车机、手机、平板、Windows 全部 Flutter | 视觉与交互天然一致，一套代码 | 重写已验证的 TV 与 PC 壳；低端 TV 盒子/车机 Flutter 性能与内存风险高；丢失 mpv、GPU 着色器、现有 TV 遥控/局域网遥控积累 | 短期体验倒退，风险最大 |
| C 全 Web | 各端 WebView 套现有 web-ui | 一套界面 | D-pad 焦点、4K/HEVC 硬解、车机低内存、无边框体验都难达标；WebView 可控性差 | 不适合 TV/车机 |

### 让方案 A 真正达到“体验最佳”的四条补充

1. **统一设计基线**：颜色、字号、间距、圆角、动效、文案口径收敛到同一份设计 token 规范（见 4.1），三壳共用同一套信息架构与功能命名。
2. **体验验收量化**：不只验收“能跑”，还要验收旋转/分屏不断播、TV 三次按键可播、车机大触控、指针可点击可滚动等（见第 11 节）。
3. **跨端连续性**：账号云同步续播、收藏、进度；本地先写、云端后同步；分屏/旋转/重启状态不丢（见 4.5、第 5 节）。
4. **性能分级**：低端车机/旧平板/分屏窄窗自动降级毛玻璃与 shader，优先保帧率与起播（见 4.2、5.7）。

## 1. 范围与锁定决策

| 项 | 结论 |
| --- | --- |
| 车机 | Android 车机（含 AAOS），不做鸿蒙座舱 |
| 手机 / 平板 | 只做 Android（含华为鸿蒙 4.x 兼容层，直接装 APK）；iOS 不再适配、不出版本（代码目录可留，CI 不构建） |
| 华为智慧屏 | 鸿蒙 4.3，直接安装 Android APK；遥控为“指针（鼠标式）+ 方向键”双输入 |
| 纯血鸿蒙 | 不考虑，`sdk/harmony` 原样保留不启用 |
| TV 大屏 / 华为智慧屏 | 共用 `hosts/android-tv` 原生 Java 壳，同一 APK |
| Windows | 保留 `hosts/pc` + `hosts/common` + `web-ui` |
| 手机 / 平板 / 车机 | Flutter 同一份代码，`car` flavor 区分 |

## 2. 总体架构

```mermaid
flowchart LR
    subgraph CORE["lvguo-core（唯一业务内核 · ABI v1）"]
        C["Action JSON / C-ABI / JNI<br/>签名 · 上游协议 · CENC · 下载 · 热更 · 账号"]
    end

    subgraph TV["Android 原生 Java 壳 hosts/android-tv"]
        TVUI["Android TV / 投影盒子 / 华为智慧屏 4.3<br/>方向键焦点 + 指针遥控"]
    end

    subgraph FLUTTER["Flutter 壳 apps/mobile"]
        ADAPT["自适应窗口层<br/>手机 · 平板 · 车机<br/>分屏 · 旋转 · PiP · 性能分级"]
    end

    subgraph PC["Rust 薄宿主 + web-ui"]
        WIN["Windows 电脑"]
    end

    TV -->|JNI| C
    FLUTTER -->|dart:ffi 后台 Isolate| C
    PC -->|libloading C-ABI| C
```

## 3. 仓库结构与产物矩阵

```text
hongguomi/
├─ core/                      # 唯一业务内核（ABI v1，无破坏性改动）
├─ sdk/                       # C-ABI / JNI；ios、harmony 保留不维护
├─ hosts/
│  ├─ common/ pc/ web/        # Windows / Web 宿主
│  └─ android-tv/             # TV + 华为智慧屏 Java 壳（含 Media3、指针适配）
├─ apps/
│  └─ mobile/                 # 由 lvguo-mobile 并入：手机 / 平板 / 车机
│     ├─ lib/core/adaptive/   # 新增：窗口分级、设备画像、输入、性能档
│     └─ android/             # Android 工程（mobile / car flavor）
├─ web-ui/                    # PC / Web 前端
├─ packaging/
├─ THIRD_PARTY_NOTICES.md     # 第三方代码移植与署名登记（GPL-3.0 复用需登记）
├─ docs/                      # 本文档及设计 token、验收清单
└─ .github/workflows/release.yml
```

- 将 `lvguo-mobile` 源码移入 `apps/mobile`（可保留 git 历史），删除 `.gitignore` 中对应忽略行；`hosts/android-tv` 路径不动。
- Flutter 现状（已核对）：`targetSdk 35`、`minSdk 24`、`compileSdk 36`；Manifest 已有 `configChanges`、`supportsPictureInPicture`，**未显式写 `resizeableActivity`**、**未锁 orientation**。

| 产物 | 覆盖端 | 来源 | ABI |
| --- | --- | --- | --- |
| `LvguoTV-x.y.z.apk` | Android TV、投影盒子、华为智慧屏 4.3 | `hosts/android-tv/build_apk.py` | arm64-v8a + armeabi-v7a 通用 |
| `LvguoMobile-x.y.z.apk` | 手机、平板 | `apps/mobile` 默认 flavor | arm64-v8a（可选 armv7） |
| `LvguoCar-x.y.z.apk` | Android 车机 | `apps/mobile` car flavor | arm64-v8a |
| `LvguoPC-Setup-x.y.z-win.exe` | Windows | `hosts/pc` + `packaging/windows` | x64 / x86 |
| Core 单文件 | 热更与第三方接入 | `lvguo-core` | android / windows 等 |

统一客户端版本线（建议从 `4.0.0` 起，mobile 现为 1.0.2、TV/PC 为 3.3.6），Core 保持独立 `core-v*` 版本线。

## 4. 体验原则与统一设计规范

### 4.0 体验原则

1. **播放永远优先**：旋转、分屏、拖分隔条、切出切回都不打断播放；播放器控制器生命周期独立于页面 UI。
2. **输入决定交互**：每端以主输入设计，其他输入作为一等补充。智慧屏以指针为主、方向键为兜底，两者焦点状态同步。
3. **状态连续**：跨端、跨重启、跨分屏续播/续搜/续下载；进度本地先写、云端后同步。
4. **一屏一主任务**：TV 找剧看剧；手机碎片追剧+离线；平板横屏多列；车机停车看剧+一键续播；PC 沉浸追剧+批量下载。
5. **3 秒可理解**：首页 3 秒内知道“继续看什么、怎么找、怎么播”；TV 默认焦点落在继续观看；车机一键续播。
6. **失败有出路**：弱网可重试、可切清晰度、可离线；错误文案说人话，不出现技术术语。
7. **性能是体验**：低端设备降级视觉而不是掉帧；任何尺寸/方向下无溢出、无不可达控件。
8. **不把移动端 UI 照搬到 TV/车机**：TV 5% overscan 安全边距、10-foot 字号与焦点环；车机大触控、高对比、夜间深色。

### 4.1 设计 token 与跨壳一致性

- 从 `web-ui/shared/tokens.css`、`apps/mobile/lib/core/theme.dart`、`hosts/android-tv/res` 提取统一的颜色、字体阶梯、间距、圆角、动效时长、图标规范到 `docs/design-tokens.md` 作为唯一口径；三壳按各自密度换算（TV 10-foot 放大、车机加大触控、PC 紧凑）。
- 统一信息架构与功能命名；每个端用能力协商声明支持的功能（见第 9 节），不支持的入口直接隐藏而不是点击后报错。
- 统一空态、加载、错误、权限提示的文案口径；核心 Action 语义三壳一致。

### 4.2 设备画像、窗口分级与性能分级

Flutter 端新增 `lib/core/adaptive/`：

| 文件 | 职责 |
| --- | --- |
| `device.dart` | `FormFactor`；启动时经 MethodChannel 取 `uiMode`（`UI_MODE_TYPE_CAR`）、`smallestScreenWidthDp`、`sdkInt`、`supportsPip`，结合编译期 `LVGUO_FORM_FACTOR` 确定形态 |
| `window_size.dart` | `WindowSizeClass`，只从 `LayoutBuilder` / `MediaQuery.sizeOf` 计算当前窗口 |
| `input_mode.dart` | 记录最近输入源（触摸/鼠标/键盘/方向键），驱动焦点环与 hover 提示 |
| `perf_tier.dart` | low / mid / high 判定与毛玻璃/着色器/预载开关 |
| `adaptive_scope.dart` | `InheritedWidget` 下发画像；`didChangeMetrics` 时重算 |

| 维度 | 分档 |
| --- | --- |
| Width | compact `<600dp`、medium `600–839`、expanded `840–1199`、large `1200–1599`、xlarge `≥1600` |
| Height | short `<480dp`、regular `480–899`、tall `≥900` |
| Aspect | normal、ultrawide `≥2.2:1`（车机 1920×720 等）、tall（竖屏车机） |
| PerfTier | low / mid / high（车机、分屏窄窗、低内存/省电默认降档） |

- 移除 [main.dart:83](../../apps/mobile/lib/main.dart#L83) 的 `FittedBox` 360dp 整体缩放，改为按宽度分档布局 token；字号保留 `textScaler.clamp(0.85, 1.3)`，不再在横屏/平板直接 `noScaling`。
- [theme.dart:108](../../apps/mobile/lib/core/theme.dart#L108) 的 `Responsive.isTablet` 二值判断替换为 `WindowSizeClass`；网格统一 `SliverGridDelegateWithMaxCrossAxisExtent`（手机最小卡宽约 110–140dp，车机/平板 160–200dp）。
- `PerfTier.low`：关闭液态玻璃 / `ProgressiveBlur` / `liquid_glass.frag` shader，改不透明背景与轻阴影，减少动画、降低图片解码尺寸与预载；`mid` 减弱模糊；`high` 保持现有视觉。车机与低端平板初始化核心传 `lowMemory: true`。

### 4.3 页面布局矩阵

| 页面 | compact | medium | expanded+ | car |
| --- | --- | --- | --- | --- |
| 外壳 | 底部胶囊导航 | 左侧窄 rail | 左侧完整侧栏 | 顶部精简 Dock + 大按钮（≥56dp） |
| 首页 | 单列横幅 + 横滑 | 多列 | 大横幅 + 多行网格 | 继续观看 + 搜索 + 收藏/下载入口 |
| 刷剧 Feed | 全屏竖滑 | 居中 16:9 舞台 + 两侧信息 | 同 medium | 单列大卡，控制区加大 |
| 详情 | 单栏 | 左信息 40% / 右选集 60% | 左 35% / 右 65% | 横向两栏，选集大按钮 |
| 搜索 | 单栏 | 左历史/热榜、右结果 | 同 medium | 大输入框 + 结果两列 |
| 播放 | 竖屏半屏 / 横屏全屏 | 窗口内自适应 | 窗口内自适应 | 全窗口 + 方向盘键 |
| 我的/设置/下载 | 单列 | 居中限宽 720dp | 双栏设置 / 表格下载 | 大行高列表 |
| 弹窗/底部抽屉 | 底部 sheet | 居中 dialog 限宽 560dp | 同 medium | 底部大按钮 sheet |

- short 高度档（车机超宽条、横屏分屏、键盘顶起）：隐藏大横幅、压缩顶栏、列表切紧凑行。
- 安全区统一 `viewPadding` / `viewInsets` / `displayCutout`；折叠屏用 `displayFeatures` 展开切双栏。

### 4.4 输入体验矩阵

| 端 | 主输入 | 补充输入 | 体验要求 |
| --- | --- | --- | --- |
| Android TV | 方向键遥控 | — | 焦点环清晰、焦点永不丢失、返回回到原卡片、数字键直达选集、长按快进快退 |
| 华为智慧屏 | 指针遥控（鼠标式） | 方向键 | 悬停高亮/点击/滚轮滚动/进度条可拖点；指针与方向键焦点同步 |
| 手机 | 触摸 | 外接键鼠（可选） | 点击区域 ≥48dp、横竖屏/分屏可用、手势返回不误触 |
| 平板 | 触摸 | 键盘/鼠标 | 多列/双栏、键盘方向键可导航（增强） |
| 车机 | 触摸（大控件） | 方向盘媒体键、旋钮方向键 | 主要按钮 ≥56dp、上一集/下一集/播放暂停可用、夜间深色 |
| Windows | 鼠标键盘 | — | 快捷键、窗口拖拽、滚动、下载与硬解入口稳定 |

### 4.5 跨端连续性

- 同账号云同步（Core 账号体系）：进度 `progress.report`、历史、收藏、预约；本地先写，切前台或定期拉取云端合并；冲突取最新进度。
- 车机、手机、平板、TV、智慧屏、Windows 任一端播放后，另一端首页“继续观看”可见。
- 下载任务与播放进度解耦：离线剧集播放时本地进度照常记录，联网后合并。
- 分屏/旋转/进程被杀后的恢复：优先恢复到上次播放会话（可选 P1 末尾）。

### 4.6 反馈与状态

- 统一骨架屏/加载态/空态/弱网重试/错误提示；起播缓冲、切清晰度、下载失败重试均有明确反馈。
- 登录：TV/智慧屏扫码 + 手机确认（现有），手机/平板/车机扫码或验证码（现有）；错误提示统一。
- 权限：存储/安装未知应用/通知在需要时说明用途再请求。

### 4.7 可访问性与可读性

- 文字对比度 ≥ 4.5:1；支持系统字号放大到 1.3x 不破版（车机尤其重要）。
- 不只用颜色表达状态（焦点/选中/错误额外加形状或图标）。
- 车机默认深色主题，随系统夜间模式切换，启动页避免白闪；TV 及射灯场景保持高对比。

### 4.8 调研补强（社区借鉴，v2.1）

- **内容分型**：分类、搜索、刷剧支持「短剧 · AI真人 · 漫剧」三态筛选与按类型过滤（对应 lvguo-core #71 未关需求）。
- **搜索输入**：TV/智慧屏快搜键盘 + 首字母直达剧卡；手机扫码输入自动出结果；焦点经过输入框不自动弹 IME。
- **缓存与首屏**：详情/季/收藏/历史统一 TTL + 强刷 + 启动预热“先旧后新”，消除 2s 白等，首轮秒开。
- **更新安装**：多镜像 + 断点续传 + SHA/签名校验 + 回前台续装 + 未知来源引导 + 签名冲突不盲卸；提供播放诊断（编解码/网络探测）。
- **交互三模**：方向键焦点 / 指针空鼠 / 触控单击自动识别；车机与平板全屏播放隐藏系统栏、自动横竖屏、触屏单击直达（不做 TV 两步确认）。
- **播放默认值**：底部迷你进度条默认显示；切集保留倍速与清晰度；预载下一集；下一集 3s 倒计时可取消；返回键逐层收面板。
- **兼容与诊断一等公民**：Android 6 老盒由 TV 壳继续支持（minSdk 23）；手机/平板/车机保持 minSdk 24；HEVC/硬解失败自动回退并提示。
- **短剧闭环**：TV 首页“继续观看”置顶（第 N 集 + 进度角标 + 查看全部）；详情主按钮“继续第 N 集”，次按钮“从头”；竖版 9:16 海报不裁切。

### 4.9 调研落地：交互规范与预载/诊断

- **焦点状态机规范（TV / 智慧屏 / 车机外接方向键共用）**：分区路由（侧栏 / 频道 / 主操作 / 右侧操作 / 底部控制）；每页记忆最后焦点与滚动位置；返回优先级：面板 → 控件层 → 全屏 → 上一页 → 退出确认；控件空闲 4s 隐藏并把焦点还给视频；弹窗默认聚焦“取消”；指针 hover 高亮与焦点视觉统一。
- **遥控键位共识**：左右 ±10s（连按/长按加速到 30s 或 2×/3×）；OK 切换播放并唤出控件（可配置）；上下切集（不响应长按连发）；菜单只开面板；数字键直达选集；单键或 320ms 双击切集；默认常显底部迷你进度条。
- **手机/平板手势**：竖滑切集/换剧；横滑跟手拖动进度、中央预览、松手才 seek（≤90s）；长按 2×、长按下滑锁倍速；双指外拉清屏；每 20/30 集分段选集；0.5–3× 无级变速（0.01 步进）；分屏/旋转中手势不丢。
- **预载交接**：`PlayerSession` 持有下一集控制器直接交接（0ms）+ 下下集预热；详情页预热首集；`play?prefetch=true` 预热 CENC 索引；8s 停滞自动重试；空响应冷却；切集保留倍速/清晰度；连播倒计时可取消。
- **搜索输入**：TV/智慧屏数字键盘 + A–Z 分组键盘 + 联想/历史；首字母直达剧卡；手机扫码输词；焦点经过输入框不自动弹 IME。
- **诊断与自检**：统一诊断页展示 core 版本/target、DNS、设备注册、上游/更新连通性、解码器与回落原因、WebView/Media3、网络探测；设置内提供“一键自检（首页/搜索/播放/联想）”。

## 5. 分屏与旋转专项（手机 / 平板 / 车机）

### 5.1 Manifest 与系统配置

- 显式加 `android:resizeableActivity="true"`，补齐 `configChanges`（补 `navigation`）；保持不写 `screenOrientation`；保留 `supportsPictureInPicture` 与 `adjustResize`。
- 页面只用 `LayoutBuilder` / `MediaQuery.sizeOf`，支持 50/50 左右或上下分屏、1/3 高度、小窗、自由窗口、折叠屏展开/折叠。

### 5.2 状态提升与播放连续性

- 新增 `PlayerSession`：持有 `VideoPlayerController`、剧集/分集、进度、播放状态、清晰度、弹幕、全屏/PiP 模式，放在页面之上。
- Tab、滚动位置、搜索词、选集面板状态提升或 `PageStorageKey`；窗口变化只重建 UI，不重建播放器与请求。
- 全屏方向逻辑修正：仅“沉浸式横屏播放”期间锁横屏；退出时恢复 `DeviceOrientation` 全方向（去掉 [player_page.dart:659](../../apps/mobile/lib/pages/player_page.dart#L659) 给手机锁 `portraitUp` 的分支）。
- 播放中拖分隔条、旋转、进出分屏不中断、不重新缓冲；播放器按容器约束计算 `AspectRatio`，HUD/选集/弹幕重排。

### 5.3 旋转策略

| 端 | 竖屏 | 横屏 | 播放页 |
| --- | --- | --- | --- |
| 手机 | 主体验 | 自动切宽屏布局（多列/侧栏） | 横屏即全屏，竖屏半屏沉浸 |
| 平板 | 完整支持（medium/expanded） | 完整支持 | 跟随当前方向，不强制旋转 |
| 车机 | 兼容竖屏车机（tall） | 默认，含超宽条 | 跟随当前方向 |
| TV / 智慧屏 | 不适用（固定横屏） | 固定横屏 | 固定横屏 |

### 5.4 PiP、音频焦点与中断

- 保留 `enterPictureInPictureMode`；补 `onPictureInPictureModeChanged` 回传 Dart，退出恢复播放页与进度；比例 16:9；Home 自动进 PiP 与手动按钮两种触发。
- 通过 MethodChannel 监听 `onTopResumedActivityChanged` 与音频焦点：失去焦点默认暂停（设置可放行后台继续），恢复焦点后继续。
- 导航播报/来电打断：暂停并在中断结束后恢复；不卡死、不重复起播。

### 5.5 边界场景表

| 触发 | 期望行为 |
| --- | --- |
| 播放中旋转 | 不中断；竖→横进入全屏样式，横→竖回到内联/半屏；进度不变 |
| 分屏拖分隔条 | 实时重排、播放保持；缩到极小窗格时切紧凑控制条 |
| 分屏中点击全屏 | 在当前窗格内全屏或锁横屏，退出恢复分屏 |
| 键盘弹出（搜索/登录） | 输入框与结果不被遮挡，小高度窗格仍可滚动 |
| 进/出 PiP | 播放继续，回 App 恢复播放页与进度 |
| 电话/导航/其他音频 | 暂停并可恢复 |
| 系统夜间/字号变化 | 主题与字号实时更新，不破版 |
| 折叠屏开合 | 单/双栏切换，不重置页面与播放 |
| 熄屏/锁屏/切后台 | 按设置暂停或继续；回前台调用 `lvguo_media_revive` |
| 进程被杀（可选） | 冷启恢复上次播放路由与进度 |

## 6. 车机专项（Android 车机）

### 6.1 构建与形态

- `apps/mobile/android/app/build.gradle.kts` 增加 `flavorDimensions += "form"`，`productFlavors { create("mobile")... create("car") { applicationIdSuffix = ".car"; ... } }`；`src/car/AndroidManifest.xml` overlay 声明 `uses-feature android.hardware.type.automotive required=false`；Dart 侧 `--dart-define=LVGUO_FORM_FACTOR=car`。应用名区分“绿果车机”。
- 支持分辨率：1920×720 超宽条、1280×800、1920×1080、1080×1920 竖屏，以及 AAOS 分屏半窗（960×720、640×480 等）。半窗走 medium/compact 布局，超宽走 short + ultrawide 档。

### 6.2 体验要求

- 启动即首页；首页优先“继续观看 + 搜索”；一键续播，常用操作 ≤2 次点击到达播放。
- 主要触控目标 ≥56dp，行高与图标加大；底部/顶部导航精简；避免嵌套横向滚动。
- 夜间默认深色主题并随系统夜间模式切换，避免眩光与白闪；亮度跟随系统。
- 音频焦点被导航播报/来电抢占时暂停并在结束后恢复；方向盘媒体键（播放暂停、上一集、下一集）映射到 `PlayerSession` 并通过 MediaSession 暴露。
- 熄火/挂起恢复：调用 `lvguo_media_revive`、重取音频焦点、恢复下载与进度。
- 下载：默认应用专属外部目录，支持磁盘配额、仅 Wi-Fi 下载、熄火后续传；提供一键清缓存。

### 6.3 行车安全提示（仅提示，不做拦截）

- 车机首页与播放页展示非阻塞提示文案（如“行车请注意安全，建议驻车观看”），样式克制、不遮挡主要操作。
- **不做播放拦截**：不读取车辆速度/UX 限制，不自动暂停，不禁止进入播放页，不限制历史/收藏/下载。
- 保留音频焦点打断后恢复与方向盘媒体键体验；具体安全责任由用户及车辆系统承担。

## 7. TV 壳与华为智慧屏（指针遥控 + 方向键）

同一 APK、同一套 Java 代码，新增统一输入层。

### 7.1 先做真机事件探测

- 用调试日志页抓取华为智慧屏 4.3 遥控的真实事件：source 是 `SOURCE_MOUSE` 还是触摸模拟、是否带 `AXIS_VSCROLL/HSCROLL`、绝对还是相对坐标、点击是 `ACTION_DOWN/UP` 还是 hover + click，再定型映射。
- 鸿蒙智慧屏要求应用支持焦点导航，指向（指针）交互不强制走焦点；部分未适配三方应用会出现“点击无响应 / 滑不动”。因此输入层按**三模输入**设计：方向键焦点、指针 hover/click/scroll、触控单击分别识别；指针悬停高亮与方向键焦点视觉统一但状态独立，指针点击后把选中项同步为逻辑焦点，保证两种操作可以无缝切换。

### 7.2 InputRouter 输入层（新增工具类，RootActivity / PlaybackHostActivity 接入）

- **悬停**：指针移动落到控件即高亮并同步焦点；保证“指针停在哪、方向键就从哪继续”；静置后系统隐藏指针；方向键事件后回到焦点提示样式。
- **点击**：为所有可点击自定义 View（`PosterCard`、按钮、Tab、选集格、`HScrollRow` / `CardGrid` 子项、对话框按钮）补齐点击处理与 hover 态；由焦点 + `onKeyDown` 驱动的页面补鼠标点击入口。
- **滚轮**：`dispatchGenericMotionEvent` 拦截 `ACTION_SCROLL`，纵向滚列表/网格/选集，`HScrollRow` 横向滚动并带加速度；播放页滚轮用于呼出控制条或调节音量（按实测定）。
- **播放页**：指针移动呼出 HUD，点击播放/暂停；控制条、进度条、清晰度/倍速、选集面板均可点击与滚轮操作。
- **对话框/键盘**：`TvDialog`、`PinDialog`、`LetterKeyboard` 支持 hover/点击；返回键保持现有行为。
- **不破坏方向键**：Android TV 无指针事件时行为与 3.3.6 完全一致；焦点记忆（返回回到原卡片）保持。
- **TV 体验细节**：5% overscan 安全边距；10-foot 字号与焦点环；默认焦点落在继续观看。

### 7.3 安装与更新

- 智慧屏 4.3 允许未知来源安装 APK 时直接安装 `LvguoTV`；验证现有 `UpdateManager` 在鸿蒙兼容层上能否拉起安装器，受限时降级为“已下载，请手动安装”并给出路径提示。
- 保留 `LEANBACK_LAUNCHER` + `LAUNCHER`、`sensorLandscape`、`touchscreen required=false`。
- 实机验证：4K 解码与 Media3 拉本地解密流、返回/主页键、指针+方向键混用、局域网手机遥控 `companion.html` 不受影响。

## 8. Windows PC 端

- 保持 `hosts/pc` + `web-ui` 架构（C-ABI 加载 core、内嵌资源、mpv 硬解、CAS/FSR、下载、热更）；能力 JSON 增加 `hostKind: "pc"`、`formFactor: "desktop"`、`inputMode: "mouse_keyboard"`、`multiWindow: true`。
- `web-ui` 响应式收窄：窗口宽度 `<1100px` 导航折叠，`<900px` 详情/设置单列、网格 `auto-fill minmax()`，播放器随容器缩放；支持最小窗口约 `960×600`；窗口尺寸/位置由宿主记忆。
- 最大化/全屏/多显示器与 100%–200% DPI 不模糊、不错位；快捷键与自定义标题栏拖拽保持并补全。
- 打包沿用 Inno Setup、x64/x86 统一安装器。

## 9. Core 契约与改造（保持 ABI v1，只增不改）

### 9.1 能力协商 v2

`HostCapabilities` 已使用 `#[serde(rename_all = "camelCase")]`，新增字段全部 `#[serde(default)]`，旧宿主不传不报错：

```json
{
  "desktop": true,
  "download": true,
  "nativePlayer": false,
  "gpuShaders": true,
  "standalonePlayer": true,
  "customTitlebar": true,
  "coreUpdate": true,
  "appVersion": "4.0.0",
  "hostKind": "pc",
  "formFactor": "desktop",
  "inputMode": "mouse_keyboard",
  "multiWindow": true,
  "pictureInPicture": false,
  "lowMemory": false
}
```

- `hostKind`：`pc / web / android-tv / android-phone / android-tablet / android-car`（原有取值行为不变）。
- `formFactor`：`tv / phone / tablet / car / desktop / web`。
- `inputMode`：`remote / pointer / touch / mouse_keyboard`。
- 初始化配置 [config.rs:766](../../core/src/config.rs#L766)：`hostKind` 为 `android-car` / `android-tv` 或 `lowMemory: true` 时按低内存档裁剪 Tokio 线程（现有逻辑扩展 `android-car`）。不影响签名与设备画像。

### 9.2 其它 Core 侧工作

- **构建目标不变**：Android `aarch64-linux-android` + `armv7-linux-androideabi`（TV/智慧屏/车机/手机/平板共用一份 `.so`），Windows MSVC x64/x86；不做 OHOS target。
- **热更新**：Android 各端共用单文件 `.so` 热更与 `.attempt` 回退；车机默认 `updateMode=custom` 且仅 Wi-Fi 自动检查（可关闭）。
- **媒体网关与生命周期**：保留 `lvguo_media_revive`；Flutter/Java 在 resumed、车机熄火唤醒、分屏切回时调用，端口不重启。
- **跨端同步**：复用现有账号云同步 Action（`history.*`、`favorite.set`、`reservation.set`、`progress.report`），验证六端同账号续播进度合并（取最新进度）。
- **内容分型（候选）**：核对上游 `category.options` / `category.list` / `search` / `foryou` 对「短剧 / AI真人 / 漫剧」类型参数的支持情况，缺什么补什么，并同步到三端筛选 UI。
- **搜索优化（候选）**：搜索首字母直达、类型过滤若需要核心侧聚合，以新 Action 或可选参数形式加入，不破坏现有调用。
- **下载**：共用核心下载器；车机新增下载目录配置、磁盘配额、仅 Wi-Fi 下载；断点续传已有。
- 新增单测：能力字段缺省反序列化、`hostKind` 映射、低内存线程裁剪。

### 9.3 现有 Core 能力全量使用矩阵（充分利用，不重复造轮子）

| 体验域 | 直接复用 Core 能力 | 壳层只做 UI/状态 |
| --- | --- | --- |
| 首页/推荐 | `home`（continue + channels + forYou + session）、`foryou`（分页/视频类型偏好） | 继续观看置顶、进度角标、频道 Tab（16 推荐 / 36 漫剧 / 39 真人剧） |
| 榜单/分类 | `rank`（热播/推荐/新剧）、`category.options`（all/human/comic_series_rank/ai_playlet + boards）、`category.list`（组合筛选、maxRounds） | 榜单胶囊、分类筛选面板、聚合页 |
| 搜索/联想 | `search`（App+官网+首字母直达成剧）、`suggest`（fused/app/web、limit、forceRefresh）、`search.hot/hot_tags/cue/rank_list/users` | 搜索键盘、历史、热榜、直达剧卡 |
| 详情/季/原著 | `detail`（含收藏/进度/预约标记、首集预热）、`seasons`、`book.info`、`related.works`、`creator.works/profile`、`detail.rank`、`video.recommend_books`、`book.multi_detail/extra/directory` | 双栏详情、继续第 N 集、同 IP 默认收起 |
| 播放 | `play`（gears、选中档、mediaUrl、localFile、fresh、prefetch）、`/media/:vid.mp4?q=&online=1`、`lvguo_media_revive` | PlayerSession 保活、全屏/分屏/PiP、兜底提示 |
| 评论/弹幕/剧评 | `comments*`（整剧/分集/回复/发送/点赞/删除/上传）、`danmaku*`（全集/分页/发送/点赞）、`reviews.*`、`ugc.emoticons`、`comments.replies` | 抽屉/弹层、6 项弹幕调节、表情 |
| 账号/同步 | `login.qr.*`、`login.phone.*`（含 MFA）、`me`、`accounts.list/switch/remove`、`logout`、`history.*`、`favorites.*`、`favorite.set`、`reservations.*`、`reservation.set`、`progress.report` | 扫码/手机登录、账号切换、游客/登录数据展示 |
| 下载/离线 | `download.*`（add/add_batch/action/delete_batch/settings/local/open/merge/merge.status）、`play` 的 `localFile`、`/media` 本地直出 | 下载管理页、批量选集、合并进度 |
| 扩展发现/用户 | `share.resolve/short_url/info`、`celebrity.list`、`user.*`（主页/作品/评论/关系/关注/统计/偏好）、`bookshelf.check/topping`、`msg.unread/notifications/interactions`、`category.daily_rank` | 演员页、红果号主页、消息中心、分享解析 |
| 配置/更新/网络 | `core.info`、`core.set_options`、`core.update.*`、`app.update.check/download`、`dns.probe/config`、`/api/diagnostics`、`/healthz` | 设置页、更新页、诊断页、渠道切换 |
| 存储/安全 | 多槽位加密 `library.json/session.json`、`accountId` 覆盖、Web 会话隔离 | 不做本地明文凭据；不要绕过 core 自行存储 Cookie |

### 9.4 新增 / 增强 Core 能力清单（调研后确定要补）

| 优先级 | 能力 | 设计（Action / 配置 / 返回） | 来源借鉴 |
| --- | --- | --- | --- |
| P0 | 能力协商 v2 | `HostCapabilities` 增 `hostKind/formFactor/inputMode/multiWindow/pictureInPicture/lowMemory`；`android-car` 走低内存线程；`core.info` 透出 | 多端方案 |
| P0 | 统一诊断 Action | 新增 `core.diagnostics`（`probe:bool`），返回 core/target/hostKind、媒体端口、DNS 模式、设备注册状态、更新连通性、下载统计；`/api/diagnostics` 与原生壳共用；敏感字段按隔离脱敏 | aston314 / jycao2 / 绿果 F7 |
| P0 | 一键自检 Action | 新增 `core.selfcheck`：依次探测首页/搜索/联想/取流/更新并返回逐步耗时与错误；设置页“接口自检” | jycao2 / openhongguo 契约检查 |
| P1 | 搜索内容类型过滤 | `search` 支持 `contentType`（`short_play/ai_playlet/comic/human` 或上游 id），缺省不过滤；`category.options` 类型与 `home.channels` 全端暴露 | lvguo-core #71 / 社区 |
| P1 | 预载 / 预热增强 | `play` 已有 `prefetch`；新增 `media.prefetch`（`items:[{vid,q}]`，批量预热 CENC 索引）与 `media.prefetch.status`，供 PlayerSession 下一集/下下集预热 | jycao2 / OOIUa / zfdang |
| P1 | 游客本地库增强 | 未登录时 `favorite.set/favorites.list`、`reservation.set/reservations.list` 退化为本地加密存储；登录后合并上传；`history.*` 不变 | 社区“游客一等公民” |
| P2 | 下载策略增强 | `DownloadSettings` 增 `wifiOnly`、`storageQuotaMb`（或最小剩余空间）、`onlyCharging`（可选）；`download.settings.get/set` 透出；触达配额暂停并提示 | 车机 / 社区 |
| P2 | 应用更新完整性与续传 | `app.update.check` 返回 `sha256`（可选 `signature`）；`app.update.download` 校验 SHA-256、断点续传（`.part` + Range）、校验失败删包；新增 `app.update.status` 查询进度 | N3urda / aston314 / hongguo-web |
| P3 | 错误分级与冷却 | 取流/播放空响应或限流返回结构化 `errorCode/retryAfterMs`；`play` 失败短时冷却、正向缓存；`search` 类型过滤在 TV/智慧屏/车机 UI 同步 | openhongguo / jycao2 / N3urda #119 |
| P3 | 图片代理 Action（可选） | 新增 `core.fetch_image`（`url`，白名单/8MiB，返回 base64 或本地临时文件），原生壳不重复实现 | core 已有 `/img` |

## 10. CI / 发布

- `release.yml` 增补任务：
  - `test`：现有 Rust clippy/test + 前端语法，加 `flutter analyze` / `flutter test`（`apps/mobile`）。
  - `android-tv`：交叉编译 core arm64/armv7 → `build_apk.py` → `LvguoTV`。
  - `flutter-mobile`：`flutter build apk --release --flavor mobile` → `LvguoMobile`。
  - `flutter-car`：`flutter build apk --release --flavor car --dart-define=LVGUO_FORM_FACTOR=car` → `LvguoCar`。
  - `windows`：沿用现有 core + pc + Inno Setup → `LvguoPC-Setup`。
  - 签名：延续现有环境变量/secrets（`LVGUO_KEYSTORE*`、`LVGUO_KEY_ALIAS*`），缺失时出未签名测试包；`v*` tag 发布客户端全家桶，`core-v*` 只发 core 与清单。
- 产物附 SHA-256 与版本说明；`使用说明.txt` 增加“华为智慧屏安装指引（允许未知来源）”和“车机安装指引”。

## 11. 测试矩阵与体验验收指标

### 11.1 设备与窗口矩阵

| 端 | 必测窗口/操作 |
| --- | --- |
| 手机 | 360×640、412×915、430×932dp；竖/横屏；上下 50/50、30% 分屏；小窗；播放中旋转/分屏；PiP 进出 |
| 平板 | 800×1280、1280×800、1600×2560；横竖屏；左右分屏；双栏详情；折叠屏开合（如有） |
| 车机 | 1920×720、1280×800、1920×1080、1080×1920 竖屏、半窗分屏；AAOS 模拟器 + 真机/车机 |
| 华为智慧屏 | 4K；指针移动/点击/滚动；指针↔方向键切换；安装与更新 |
| Android TV | 方向键全流程 |
| Windows | 960×600、1280×800、1920×1080、2560×1440；100%/150%/200% 缩放 |
| 跨端 | 同账号在手机/平板/车机/智慧屏/PC 操作进度、收藏 |

### 11.2 量化体验指标（参考基准机校准）

- 旋转/分屏/拖分隔条：播放不重新缓冲、不丢进度（误差 <1s）；布局在 1 帧内稳定，无溢出异常。
- PiP 进出：恢复位置误差 ≤500ms；回到 App 恢复播放页。
- 触控目标：手机/平板 ≥48dp，车机 ≥56dp，TV 焦点环清晰可见；关键按钮均可被指针命中。
- TV：首页到播放 ≤3 次按键（继续观看 1 次确认）；焦点不落到不可见控件；返回回到原卡片。
- 智慧屏指针：所有可交互元素有悬停反馈；点击/滚轮/拖动进度条有效；与方向键切换不丢焦点。
- 车机：首页 ≤2 次点击到达播放；行车提示文案清晰可见（仅提示，不拦截播放）；夜间默认深色。
- Windows：960×600 可用无横向错位；DPI 100%–200% 无截断；缩放窗口不重载页面。
- 跨端：同账号进度同步延迟 ≤30s（本地先写、切前台拉取）。
- 可读性：文字对比度 ≥4.5:1；系统字号放大到 1.3x 不破版。
- 性能：中端机冷启到可交互首页、起播首帧、列表/播放帧率在 P0 记录基线后逐阶段不回退（参考目标：帧率 ≥55fps、首帧 ≤1.5s，按实测校准）。

### 11.3 自动化

- Flutter widget 测试用 `tester.view.physicalSize` 覆盖上述尺寸/方向；集成测试跑核心初始化 + 页面切换 + 窗口尺寸变化。
- Rust 单测覆盖能力字段；Java 侧指针事件分发放到可单测的工具类。

## 12. 里程碑

| 阶段 | 交付物 | 关键验收 |
| --- | --- | --- |
| **P0 基础** | Core 能力字段 + 单测；统一 `core.diagnostics` / `core.selfcheck`；`apps/mobile` 并入；`lib/core/adaptive/` 骨架与 `FittedBox` 移除；设计 token 文档；体验基线记录（冷启/首帧/帧率）；CI 加 Flutter 检查 | 现有手机/平板功能不回归；`cargo clippy/test`、`flutter analyze/test` 通过 |
| **P1 多屏** | 外壳与全部页面响应式改造、网格按宽度自适应、双栏详情/搜索；`PlayerSession` 状态提升、下一集控制器 0ms 交接、全屏方向修正；分屏/旋转/PiP/音频焦点；性能分级；内容类型搜索过滤、游客本地收藏/预约、`media.prefetch` 接入；边界场景测试 | 第 5.5 节全部场景通过：无溢出、旋转与分屏不断播、状态不丢；量化指标达标 |
| **P2 车机** | `car` flavor + Manifest overlay；车机布局（超宽/竖屏/半窗）；大触控与精简首页；夜间深色；行车安全提示（仅提示不拦截）；方向盘键与音频焦点；下载策略增强（Wi-Fi/配额/续传）；`lowMemory` | 1920×720、1280×800、1080×1920、半窗分屏全流程可操作；行车提示展示正常、播放不拦截；重启续播 |
| **P3 智慧屏** | 真机事件探测；TV 壳 `InputRouter`（悬停/点击/滚轮/播放页/对话框/键盘）；焦点状态机规范落地（分区/记忆/返回层级）；安装与自更新验证（含应用更新完整性/续传）；错误分级冷却；TV 回归 | 华为智慧屏 4.3 实机：指针 + 方向键混用走通全流程；APK 安装/升级可用；Android TV 方向键无回归 |
| **P4 Windows 与发布** | web-ui 窄窗/高 DPI 适配 + 宿主窗口记忆；完整 CI 矩阵、签名、版本与说明文档；跨端同步回归；诊断页/自检全端入口 | 一条 `v*` tag 产出全端包；Windows 各窗口尺寸/DPI 正常；同账号跨端进度一致 |

依赖关系：P0 → P1 → P2 / P3 可并行（P2 依赖 P1 的自适应层，P3 独立）→ P4 收口。

## 13. 风险与应对

| 风险 | 应对 |
| --- | --- |
| 低端车机/旧平板跑 Flutter 液态玻璃卡顿 | `PerfTier` 车机默认 low 关模糊与 shader；核心 `lowMemory`；实测不达标再降图片质量与动画 |
| 车机竖屏/超宽条比例极端 | short/tall/ultrawide 分支专门实现并列入真机与模拟器必测项 |
| 智慧屏指针事件形态与预期不符 | P3 第一步先抓真实事件再写映射；`InputRouter` 与页面解耦便于调整 |
| 鸿蒙 4.3 兼容层限制应用内拉起安装器 | 保留更新检测与下载，拉起失败降级为“已下载，请手动安装”并给路径 |
| 分屏/PiP 国产 ROM 行为差异 | 能力查询与状态回传带默认值，异常不崩溃；多窗口失焦默认暂停而非停止 |
| 车机行车安全 | 按确认范围仅做提示文案，不做速度/UX 限制检测与播放拦截；风险提示写入使用说明 |
| 三套 UI 壳功能/视觉漂移 | 业务全部留在 Core；统一 `sdk/API_SPEC.md` + 能力协商 v2 + 设计 token；新功能按 Action 落地，壳层不写签名/上游逻辑；各端 P0 功能保持一致（首页、搜索、详情、播放、登录、历史、收藏） |

## 14. 默认假设与不做项

**默认假设**

- 车机最低 Android 版本按 `minSdk 24`（与现 Flutter 工程一致），老车机另评估。
- 华为智慧屏通过允许未知来源/文件管理器/USB 方式安装 APK；自更新可用性以实机验证为准。
- Windows 以 Windows 10/11 x64 为主，x86 保留现有打包能力。
- 应用标识：`ink.pengfei.lvguo_mobile`（默认）与 `ink.pengfei.lvguo_mobile.car`（车机）可共存；TV/智慧屏沿用 `ink.pengfei.lvguo`。

**本轮不做**

- iOS / iPadOS、纯血鸿蒙、鸿蒙座舱。
- TV/车机应用商店上架合规（targetSdk 升级另开任务）。
- 行车安全拦截/速度判定（按确认范围仅做提示文案，不暂停、不拦截）。
- Web 服务端多用户模式调整。

## 15. 关键文件清单

| 范围 | 文件 |
| --- | --- |
| Core 能力 | `core/src/models.rs`（`HostCapabilities`）、`core/src/config.rs`、`core/src/runtime.rs` |
| Flutter 入口与主题 | `apps/mobile/lib/main.dart`、`lib/core/theme.dart`、`lib/core/app_state.dart`、`lib/core/lvguo_core.dart`、`lib/core/native_bridge.dart` |
| Flutter 页面 | `apps/mobile/lib/pages/*`（重点 `player_page.dart`、`shell_page.dart`、`detail_page.dart`、`search_page.dart`、`feed_page.dart`） |
| Flutter 自适应（新增） | `apps/mobile/lib/core/adaptive/{device,window_size,input_mode,perf_tier,adaptive_scope}.dart`、`player_session.dart` |
| Android 工程 | `apps/mobile/android/app/build.gradle.kts`、`AndroidManifest.xml`、`MainActivity.kt`、`src/car/AndroidManifest.xml`（新增） |
| TV / 智慧屏壳 | `hosts/android-tv/src/ink/pengfei/lvguo/ui/RootActivity.java`、`PlaybackHostActivity.java`、`ui/widget/*`、`InputRouter.java`（新增） |
| Windows / Web | `web-ui/pc/app.css`、`web-ui/pc/app.js`、`web-ui/shared/*`、`hosts/pc/src/main.rs` |
| CI | `.github/workflows/release.yml` |

