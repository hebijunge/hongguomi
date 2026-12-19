<div align="center">

<img src="docs/assets/icon-hongguomi.png" width="128" height="128" alt="红果迷">

# 红果迷

**基于统一核心 `lvguo-core` 的多端短剧客户端：手机 · 平板 · 车机 · Android TV · 华为智慧屏 · Windows PC**

当前版本：**红果迷 4.0.0** · 核心 **`lvguo-core` 1.6.0（ABI v1）**

[![Website](https://img.shields.io/badge/website-在线主页-e5483b?style=flat-square)](https://hebijunge.github.io/hongguomi/)
![License](https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square)
![Core](https://img.shields.io/badge/core-1.6.0%20(ABI%20v1)-16a34a?style=flat-square)
![Android](https://img.shields.io/badge/Android-6.0%2B-3ddc84?style=flat-square)
![Windows](https://img.shields.io/badge/Windows-10%2F11-0a84ff?style=flat-square)

[在线主页](https://hebijunge.github.io/hongguomi/) · [项目简介](docs/project-intro.md) · [多端方案](docs/multi-platform-plan.md) · [Core 能力地图](docs/core-capability-map.md) · [开工文档](docs/implementation-guide.md) · [可视化稿](docs/multi-platform-mockup.html) · [第三方调研](docs/hongguo-third-party-survey.md)

</div>

---

## 简介

红果迷（HongguoMi）是一个面向多屏场景的开源短剧客户端。它把请求签名、设备注册、扫码/短信登录、内容检索、CENC 流式解密、多线程断点下载、账号云同步与单文件热更新全部收敛到单一原生动态库 **`lvguo-core`** 中，上层只负责界面与交互：

- **手机 / 平板 / 车机**：同一 Flutter 应用包名 `com.hongguomi.ajun`，`car` flavor 提供车机大屏体验；按窗口宽度 600 / 840dp 断点自适应 1/2/3 栏；支持横竖屏、分屏、画中画、旋转不断播与 `PlayerSession` 播放会话保活。
- **Android TV / 华为智慧屏 4.3**：原生 Java 壳，包名 `com.hongguomi.ajun.tv`；方向键焦点导航 + 指针遥控（悬停/点击/滚轮）双模式；Media3 硬解与本地 CENC 解密流；局域网手机扫码遥控。
- **Windows PC**：极薄 Rust 宿主 + 共享 Web UI（红果迷PC）；系统 WebView 无边框窗口、窗口几何记忆、高 DPI 适配、`mpv` 独立硬解、CAS/FSR/Anime4K 画质增强与批量离线下载。

所有端共用同一份核心能力，不需要重复实现协议、签名、解密或下载逻辑。免登录即可浏览、搜索、1080p 播放与下载；登录仅用于可选的云端收藏、历史与预约同步（游客同样支持本地历史、本地收藏与预约）。

更多介绍见 [docs/project-intro.md](docs/project-intro.md)。

---

## 三端产品与包名

| 产品 | 覆盖端 | 包名 / 标识 | 技术栈 |
| --- | --- | --- | --- |
| **红果迷** | 手机、平板、车机 | `com.hongguomi.ajun`（car flavor 同包名） | Flutter 3.44+ · `dart:ffi` |
| **红果迷 TV / 智慧屏** | Android TV、投影盒子、华为智慧屏 4.3 | `com.hongguomi.ajun.tv` | Java 原生壳 · JNI · Media3 |
| **红果迷PC** | Windows 10/11（x64） | `HongguomiPC.exe` / `HongguomiPC-Setup-4.0.0-win.exe` | Rust 宿主 + Web UI · C-ABI |

## 功能特性

- **统一核心**：`lvguo-core` 提供 C-ABI / Android JNI / 本地 HTTP RPC 三种入口，业务统一为 Action + JSON。
- **多屏自适应**：手机竖屏胶囊导航、横屏/平板左侧 rail/侧栏、详情双栏、网格按宽度自动列数；车机非阻塞安全提示；性能分级自动降级模糊/着色器。
- **分屏 / 旋转 / PiP**：Activity 不重建，`PlayerSession` 持有播放器控制器与预载队列，同剧重入 0ms 续播；支持画中画、音频焦点暂停恢复、方向盘/媒体键。
- **TV / 智慧屏交互**：方向键分区焦点、焦点记忆与返回分层；`InputRouter` 支持指针遥控悬停/点击/滚轮/播放页控制；设置页内置接口自检与播放诊断。
- **流式解密播放**：本地 `/media/:vid.mp4` 网关按 Range 边拉边解（AES-128-CTR），不落盘；自动跳过 ByteVC2，优先 H.264 兼容档。
- **离线下载**：多线程分片断点续传、CENC 解密落盘、全局限速、仅 Wi-Fi / 存储配额、按剧目录与纯 Rust 无损 MP4 合并（`+faststart`）。
- **游客优先**：本地加密历史/收藏/预约（`LVG1:` AES-256-CTR + HMAC-SHA256），登录后合并云端与本地数据。
- **内容分型**：首页频道、分类与榜单支持「推荐 / 漫剧 / 真人剧 / AI 剧」，搜索支持 `contentType` 类型筛选。
- **更新与诊断**：Core 单文件热更（SHA-256 + 魔数 + ABI + `.attempt` 回滚），应用更新支持 SHA-256 校验与断点续传；`core.diagnostics` / `core.selfcheck` 原生可用；Windows 窄窗 960×600 与 100%–200% DPI 适配。

## 架构

```mermaid
flowchart LR
    subgraph UI["表现层"]
        TVUI["TV / 智慧屏<br/>Java 原生 · Media3"]
        MobileUI["手机 / 平板 / 车机<br/>Flutter 自适应"]
        PCUI["Windows PC<br/>Web UI"]
    end

    subgraph HOST["宿主层"]
        TVHost["hosts/android-tv<br/>方向键 · 指针 InputRouter"]
        MobileHost["apps/mobile<br/>PlayerSession · 自适应窗口 · car flavor"]
        PCHost["hosts/pc · hosts/web · hosts/common<br/>内嵌资源 · 热更加载器"]
    end

    subgraph CORE["lvguo-core 1.6.0（ABI v1）"]
        API["C-ABI / JNI / HTTP RPC"]
        Engine["签名 · 上游协议 · CENC 流解密 · 下载 · 账号 · 更新 · 诊断"]
    end

    TVUI --> TVHost -->|JNI| CORE
    MobileUI --> MobileHost -->|dart:ffi| CORE
    PCUI --> PCHost -->|C-ABI| CORE
    PCHost --> API --> Engine
```

更完整的多端体验规范、分屏/旋转策略、车机/智慧屏/Windows 细节见 [docs/multi-platform-plan.md](docs/multi-platform-plan.md)。

## 仓库结构

```text
.
├─ core/                    # lvguo-core 1.6.0（Rust：签名/协议/CENC/下载/更新/诊断）
├─ apps/mobile/             # Flutter 应用（手机 / 平板 / 车机，car flavor）
│  ├─ lib/core/adaptive/    # 窗口分级、设备画像、输入模式、PerfTier
│  ├─ lib/core/player_session.dart
│  └─ android/              # com.hongguomi.ajun（mobile + car flavor）
├─ hosts/
│  ├─ android-tv/           # TV / 智慧屏原生壳（com.hongguomi.ajun.tv）
│  ├─ pc/                   # Windows 极薄宿主
│  ├─ web/                  # Web 服务端
│  └─ common/               # 热更加载器 + 内嵌 Web 资源
├─ web-ui/                  # PC / Web 共享前端（红果迷PC）
├─ sdk/                     # C-ABI 头文件、API_SPEC、UPDATE_SPEC
├─ packaging/               # Windows / macOS / Linux / iOS / 鸿蒙打包脚本
├─ docs/                    # 方案、能力地图、调研、设计 token、可视化稿
└─ THIRD_PARTY_NOTICES.md   # 第三方署名与开源声明
```

## 构建与测试

环境要求：Rust 1.75+（本仓库使用 `stable` 工具链）、Node.js 20+、Python 3.10+、Flutter 3.44+、JDK 17+ 与 Android SDK（TV 打包需要 `aapt2` / `d8` / `apksigner`）。

```bash
# 前端语法
node -c web-ui/shared/compat.js && node -c web-ui/shared/core.js && node -c web-ui/shared/icons.js && node -c web-ui/shared/gpu_fx.js && node -c web-ui/pc/app.js

# Rust 核心：静态检查与测试
RUSTFLAGS="-D warnings" cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace --lib

# Flutter（手机 / 平板 / 车机）
cd apps/mobile
flutter pub get && flutter analyze && flutter test
# 按 ABI 拆分构建（--target-platform android-arm64 / android-arm）
flutter build apk --release --flavor mobile --target-platform android-arm64
flutter build apk --release --flavor mobile --target-platform android-arm
flutter build apk --release --flavor car --dart-define=LVGUO_FORM_FACTOR=car --target-platform android-arm64
flutter build apk --release --flavor car --dart-define=LVGUO_FORM_FACTOR=car --target-platform android-arm

# Android TV / 智慧屏 APK（需先交叉编译 arm64/armv7 liblvguo_core.so）
cargo build -p lvguo-core --release --target aarch64-linux-android
cargo build -p lvguo-core --release --target armv7-linux-androideabi
python3 hosts/android-tv/build_apk.py --version-name 4.0.0 --version-code 4000 --out dist/HongguomiTV-4.0.0.apk
```

Android 交叉编译需安装对应 Rust target 与 NDK；TV 打包依赖会优先通过阿里云 Maven 镜像下载并自动回退官方源。完整发布由 `.github/workflows/release.yml` 在推送 `v*`（客户端）或 `core-v*`（Core）标签时执行。

## 文档索引

| 文档 | 内容 |
| --- | --- |
| [docs/project-intro.md](docs/project-intro.md) | 项目简介（定位、三端产品、能力摘要） |
| [docs/multi-platform-plan.md](docs/multi-platform-plan.md) | 六端方案定稿（体验原则、分屏/旋转、车机、智慧屏、Windows、Core 改造） |
| [docs/core-capability-map.md](docs/core-capability-map.md) | `lvguo-core` 全部能力地图（入口、99 个 Action、配置、HTTP、媒体、下载、更新） |
| [docs/implementation-guide.md](docs/implementation-guide.md) | 开工文档（步骤、验收、进度快照） |
| [docs/multi-platform-mockup.html](docs/multi-platform-mockup.html) | 多端布局可视化稿（浏览器打开） |
| [docs/design-tokens.md](docs/design-tokens.md) | 跨端设计 token 基线 |
| [docs/experience-baseline.md](docs/experience-baseline.md) | 体验基线与真机实测记录 |
| [docs/hongguo-third-party-survey.md](docs/hongguo-third-party-survey.md) | 第三方短剧客户端调研报告 |
| [docs/core-upstream-issue-proposals.md](docs/core-upstream-issue-proposals.md) | 上游能力建议 / Issue 提案池 |
| [sdk/API_SPEC.md](sdk/API_SPEC.md) · [sdk/UPDATE_SPEC.md](sdk/UPDATE_SPEC.md) | Core 动作手册与单文件热更规范 |

## 使用声明

本项目仅供个人学习、技术研究与非商业交流使用，与红果短剧及其关联公司无关，未获其任何授权或背书。项目本身不提供、不存储、不分发任何视频内容，所有媒体资源与内容版权归原权利人所有。账号登录凭证仅由使用者本地持有，可随时退出或清除。驾驶车辆时请遵守当地法律法规，注意行车安全。

## 开源协议与致谢

本项目基于 [GNU General Public License v3.0](LICENSE) 开源；第三方组件与代码适配声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

- 感谢上游项目 [Amor5207/lvguo-core](https://github.com/Amor5207/lvguo-core) 提供的统一核心与生态基础；
- 感谢 [aston314/hongguo-tv](https://github.com/aston314/hongguo-tv)、[N3urda/hongguoTV](https://github.com/N3urda/hongguoTV)、[openhongguo](https://github.com/beilunyang/openhongguo) 等社区项目在交互与协议实现上的公开参考。
