# 红果短剧第三方客户端全量调研报告

> 调研日期：2026-12-18 · 目的：为基于 `lvguo-core` 的六端（Android TV、华为智慧屏 4.3、Android 车机、平板、手机、Windows）重设计提供 UI / 交互 / 功能借鉴。
> 方法：6 个并行调研方向（架构、全量清单、TV 深拆、手机/桌面/Web 深拆、非开源与中文社区、多端视频 UI 通用经验），来源为 GitHub 仓库/Issue/Release/设计文档、掘金、什么值得买、华为官方支持、B站等。星标/活跃度为调研时读数，近似值；事实与推断分开标注。

## 0. 一页速览

- **生态已成型五类项目**：TV 原生（N3urda、aston314、jycao2、HGTV 等）、手机/平板（lvguo-Android、OOIUa、lvguo-mobile、GuoDuo 等）、桌面/Web/NAS（hongguo-player、hongguo-drama、MyDouyin、hongguo-open-player、hongguo-web 等）、SDK/核心（openhongguo、lvguo-core 生态）、非开源下载站二次打包（不建议参考）。
- **没有专门的 Android 车机客户端**；车机目前靠 TV/手机横屏兼容（jycao2 的触控板/指向遥控最接近车机交互）。
- **华为智慧屏 4.3**：可装 Android TV APK；有专门适配项目 `wowzhhlm/hongguo-tv-huawei-screen`（targetSdk 30、v1+v2 签名、universal APK、解码器预热）。灵犀指向遥控对未适配应用可能点击无响应/滑不动，纯方向键焦点必须最稳。
- **社区交互共识**：TV 焦点状态机（分区路由、每页焦点/滚动记忆、返回逐层收、控件隐藏焦点还给视频）；固定遥控语义（左右 ±10s 长按加速、上下切集、OK 暂停、菜单开面板）；预载下一集 + 当前帧定格切集；手机当遥控/输入法；竖屏 9:16 不裁切；游客本地优先、登录仅云同步；更新签名校验 + 多镜像 + 断点续传。
- **反复踩的坑**：取流/签名高频失效、匿名设备限流、HEVC/ByteVC2 解码兼容、切集黑屏/卡死、更新签名冲突丢数据、第三方发评论“仅自己可见”、非开源假包与同包名不同签名。
- **许可证**：多数项目 GPL-3.0（HGTV MIT 但 `MediaCrypto.kt` 为 GPL-3.0-only；openhongguo Apache-2.0）。本项目同为 GPL-3.0，**GPL-3.0 项目的代码可以直接复用/移植**，在项目内保留版权与许可证声明并注明来源与修改即可（统一登记到根目录 `THIRD_PARTY_NOTICES.md`）；仅闭源/无源码项目不可复制代码。

## 1. 全量项目清单

### 1.1 TV / 大屏 / 盒子

| 项目 | 栈与热度 | UI / 交互特点 | 核心能力 |
| --- | --- | --- | --- |
| [N3urda/hongguoTV](https://github.com/N3urda/hongguoTV) | Kotlin 原生 View + Media3，约 2.7k★，GPL-3.0，活跃 | 左栏“首页/随心看/找剧/搜索/排行榜/我的/扫码/设置”；首页中央大卡自动播放 + 两侧透视预览；5 套主题；焦点点描边+底色；设置页“检查更新”置顶；播放页单行图标菜单 + 选集内嵌面板（每 20 集一组、10 列） | 1080P、下一集预载、跨季连播、定时停止、弹幕/评论、手机扫码网页遥控（四 Tab）、多账号/云历史/预约、签名校验应用内更新、Android 5 软解兼容包 |
| [aston314/hongguo-tv](https://github.com/aston314/hongguo-tv) | Java 壳 + Go 核心（本地 HTTP）+ WebView + Media3/MPV，发布仓约 2.1k★，多端：TV/webOS/Win/Mac/Linux | 仿 Mac 左栏（200px）+ 右侧竖屏视频流；找剧海报页；历史页 1920 宽 7 列/1280 宽 5 列；右侧评论栏；焦点描边+亮度不放大；3×4 自绘数字键盘（初始焦点 1）；扫码输词找剧；桌面频道；[tv-design.md](https://github.com/aston314/hongguo-tv/blob/main/docs/tv-design.md) 焦点状态机 | 历史/收藏/点赞本机+云、预约、跨季、弹幕 30s 窗口、评论回复删除、扫码登录、滚动分页、多镜像更新；无下载管理；诊断快照（WebView/MPV/掉帧） |
| [jycao2/hongguoTV](https://github.com/jycao2/hongguoTV) | Kotlin + Media3，约 224★，Android 5+，功能最全的 TV 衍生 | 顶部文字导航；三栏设置；手机网页遥控（方向/触控板/指向/快传）；键盘+联想+结果三栏搜索；三档 UI 缩放；双主题（深夜影院/暖玉白）；屏保 | 本地库 WebDAV/NAS、自加源/TVBox、起播预热、当前帧定格换剧、ByteVC2 自动回退、空响应冷却、一键接口自检、键位自定义、多镜像更新 |
| [pan8664716/HGTV](https://github.com/pan8664716/HGTV) | Kotlin + ExoPlayer，约 1.1k★，Android 4.4+，单 APK 覆盖 TV/手机/平板 | 推荐流上下换剧、左右快进；20 套新拟态主题；1280×720 交互原型；播放键位可自定义 | 弹幕 2–10 条聚合计数、速度/字号/透明度可调；0.5–3× 变速；局域网整机数据迁移；投屏（H.264 转码）；后台听剧/PiP；dev 分支重构“壳+内容插件+播放内核” |
| [wowzhhlm/hongguo-tv-huawei-screen](https://github.com/wowzhhlm/hongguo-tv-huawei-screen) | HarmonyOS 4.3 专门适配（universal APK、targetSdk 30、v1+v2 签名、独立包名、自源更新） | 面向华为智慧屏安装与运行 | 曾因换集黑屏回退 Media3 预加载/解码器预暖——**4.3 智慧屏直接参考** |
| [seanshigit/hongguoTV-livingroom](https://github.com/seanshigit/hongguoTV-livingroom) | N3urda 分支，12★，Android 8+ | 大屏海报墙：左频道 + 右 7 列两排网格；5% 安全边距；焦点描边+底色；长辈大字号模式 | 多季合集追更、三路镜像更新；[DESIGN.md](https://github.com/seanshigit/hongguoTV-livingroom/blob/main/DESIGN.md) |
| [tsukiyo-zero/hongguoTV](https://github.com/tsukiyo-zero/hongguoTV) | N3urda 分支“果映 TV”，380★ | 遥控三栏搜索 | 定时停止、更新优先 GitCode；换包名后数据/登录态不迁移 |
| [henson957/Hongguo-player-TV](https://github.com/henson957/Hongguo-player-TV) | 15★，Android 4.4+ | 同一 APK 双模式（原生兼容 + WebView 完整界面）；遥控全拼/首字母键盘 | 提前准备下一集、0.75–3× |
| [skydeadpeng/hongguo-android-cast](https://github.com/skydeadpeng/hongguo-android-cast) | 423★ | TV WebView + 原生 tvNative | IPTV、TVBox、25 外源、DLNA DMR——功能过度膨胀的反面案例 |

### 1.2 手机 / 平板

| 项目 | 栈与热度 | UI / 交互特点 | 核心能力 |
| --- | --- | --- | --- |
| [10268697/lvguo-Android](https://github.com/10268697/lvguo-Android) | Kotlin/Compose + miuix 液态玻璃 + Media3 + lvguo-core JNI，4★，minSdk 33 / arm64 | 玻璃底栏 5 项（首页/刷剧/榜单/分类/我的）；首页电影感轮播 + 继续观看 + 三列海报；播放页七键底栏 + 底部抽屉（选集/弹幕/评论）；竖滑切集/换剧；横滑跟手预览 seek（≤90s）；320ms 双击切集；数字键直达；退层级=面板→控栏→页面 | 历史/追剧/预约、本集评论+剧评、弹幕 6 档显示区、扫码/一键跳转登录、护眼休息/强制休息时段/整点报时、主题时段切换、Core 热更回滚 |
| [OOIUa/hongguo-android](https://github.com/OOIUa/hongguo-android) | Compose + Media3，464★，手机/平板/TV 单包 Android 8+；另有 SwiftUI iOS | 三套首页主题；底栏经典/液态玻璃；长按 2×、长按后下滑锁倍速、双指外拉清屏；0.5–3× 无级（0.01 步进）；每 30 集分段选集；横屏两侧手势可配；无输入法时按右键开“遥控器键盘” | DLNA 投屏、本机预约 + 上线提醒、观看热力图、四线路更新、预加载阈值（首帧 + 缓冲 5s、预热 ≤512KiB、渐进/完整各 512MiB） |
| [Amor5207/lvguo-mobile](https://github.com/Amor5207/lvguo-mobile) | Flutter + video_player + lvguo-core FFI，手机/平板/iPad | 液态玻璃浅/深双主题；手机胶囊底栏、平板侧栏；预载交接 0ms；竖屏 360dp 整体缩放（**重设计要去掉**） | 扫码 + 短信二次验证、离线缓存、PiP、6 项弹幕调节、评论 |
| [81199000/GuoDuo](https://github.com/81199000/GuoDuo) | SwiftUI iPhone/iPad | 奈飞式首页、竖滑追剧、弹幕、环境光、半折布局 | 账号同步、与 GuoDuo TV 互相续看；OneDuo 自签安装 |
| [pan8664716/HGTV](https://github.com/pan8664716/HGTV) | 同 1.1 | 单 APK 多形态 | 局域网互联/投屏/数据迁移 |
| [Arlene206/lvguo-core-pure](https://github.com/Arlene206/lvguo-core-pure) | Rust core + Web + TV 壳，匿名本地优先 | 继承上游 UI | 去账号化本地库（[ANONYMOUS_MODE.md](https://github.com/Arlene206/lvguo-core-pure/blob/main/docs/ANONYMOUS_MODE.md)），未真机验收 |

### 1.3 桌面 / Web / NAS

| 项目 | 栈与热度 | UI / 交互特点 | 核心能力 |
| --- | --- | --- | --- |
| [yangbin1322/hongguo-player](https://github.com/yangbin1322/hongguo-player) | Win/macOS，约 6.9k★，闭源（topics 标 Go/Wails/Vue3） | PC 沉浸刷剧：滚轮/方向键换剧；隐身小窗自动暂停；竖屏时窗口收窄；弹幕点赞回复；评论右侧展开；静默控件 | 预加载、硬解失败转软解、FAQ 运营手册（软解兜底、显卡选择、杀软误报、加密下载仅本应用可播） |
| [jackotom/hongguo-drama](https://github.com/jackotom/hongguo-drama) | Electron + React + Node + FFmpeg，约 3.4k★，Win/Mac/Linux/Docker/NAS | 侧栏模块可隐藏（发现/热播/沉浸刷剧/搜索/剧库/历史/下载/账号/诊断）；可改键（Space、←→5s、↑↓换集、A 连播、S/D 倍速、F 全屏、Esc）；置顶/隐身小窗/PiP；简繁英三语 | 三源（红果/喜番/河马）聚合搜索；预取 2 集；并发下载 + 整剧合并 MP4；ByteVC2 转码；53 个官方弹幕表情；Issue：本地记录 >32MB 致分集检查失败 |
| [margbug01/MyDouyin](https://github.com/margbug01/MyDouyin) | Go 原生 Win/macOS，5.1k★ | 同仓抖音 + 红果 | 原生硬解不写盘、流式解密、弹幕评论（仅据仓库描述） |
| [zfdang/hongguo-open-player](https://github.com/zfdang/hongguo-open-player) | Electron + Express + Vue，571★，Win/macOS | → 键长按 0.3s 切 2×、>5s 切 3×；演员页；结构化日志 | CENC 流式解密代理 + MP4 容器重写（`sinf`→`avc1/hvc1`）、Range/Seek、ByteVC2 边转边播、8 秒停滞自动重试×2 |
| [kid941005/hongguo-web](https://github.com/kid941005/hongguo-web) | Node + SQLite + ffmpeg，195★，Docker 自托管 | 响应式 + 手机抽屉 + PWA + 深链；常显进度、双击全屏 | 服务端签名/CENC/Range、HEVC/VVC→H.264 HLS 多码率、下一集预热、下载到 NAS/合并、Ed25519 验签 OTA |
| [dddmiku/hongguo-desktop](https://github.com/dddmiku/hongguo-desktop) | 70★，高频发版 | 桌面端 | 片单/封面磁盘缓存（2048 项/128MB）、排行榜自动补批 |
| [P5UEDGK/hongguo-desktop-releases](https://github.com/P5UEDGK/hongguo-desktop-releases) | 闭源仅发行（旧地址 404） | 悬浮小电视四档大小、老板键 | 进度不同步手机；需谨慎对待无源码包 |

### 1.4 SDK / 核心生态

| 项目 | 说明 |
| --- | --- |
| [Amor5207/lvguo-core](https://github.com/Amor5207/lvguo-core) 生态 | Rust 单核心 C-ABI/JNI/HTTP RPC；单文件热更+回退；六端基础已具备（详见 `docs/core-capability-map.md`） |
| [beilunyang/openhongguo](https://github.com/beilunyang/openhongguo) | Apache-2.0，Go + Node/Kotlin/Swift/RN/Flutter 多语言绑定：匿名设备+档案、自动换设备、内置/远程 signer 降级、错误码 + `retryAfter`、每日接口契约检查、CENC 密钥本地推导、分页去重。2026-10-29 起匿名设备播放模型基本只返回一次（需轮换/退避） |
| [81199000/GuoDuo](https://github.com/81199000/GuoDuo) | 在 lvguo-core 上并行 JSCore 取源并热下发，JS/Rust 双核心降级 |
| [never88gone/THLRedGuo](https://github.com/never88gone/THLRedGuo) | 覆盖 tvOS / CarPlay / HarmonyOS NEXT；车机音频优先的可参考交互 |
| [yuyi2023/hongguo-harmony](https://github.com/yuyi2023/hongguo-harmony) | HarmonyOS NEXT 原生（本期不做） |
| [enginJie/guoapp](https://github.com/enginJie/guoapp) | Flutter + Go 四端 |
| [mankezhou/aquan-duanju](https://github.com/mankezhou/aquan-duanju) | 复用 openhongguo 的第三方应用（“阿圈短剧”） |
| `Amor5207/mujian`、`Amor5207/guodong` | 本轮核查**未能确认**是红果客户端（有来源称 mujian 为 AI 互动娱乐平台，guodong 未检索到），不计入主清单 |

### 1.5 非开源发行物与同名干扰（不建议借鉴）

- 下载站/网盘分发的“绿果 TV、绿果鉴/红果鉴、开心果 TV、红果釜、小草红果、MiniReel、红果大屏搜索版”等：多为二次打包，同包名不同签名，更新与数据连续性差，存在盗号/封号风险；大量 SEO“官方 TV 版”为导流/假包。
- 果多 TV、绿果鉴等聚合类产品把红果/黄豆/韩小圈/漫画/小说/直播混在一起，偏离单一短剧体验。
- 微信小程序类多为聚合短剧导流，不是红果客户端。

### 1.6 二次普查补充清单（新发现，未逐一深拆，供扩展参考）

| 仓库/链接 | 平台 | 栈 | 一句话特点 | 状态 |
| --- | --- | --- | --- | --- |
| [kiroswu/hongguo-shortdramabox](https://github.com/kiroswu/hongguo-shortdramabox) | Win/Mac/Linux/NAS | TypeScript | “短剧盒”：约 6MB 单文件、4K 超分、弹幕、3×、摸鱼模式 | 开源 |
| [Minireel/HGhub](https://github.com/Minireel/HGhub) | Win/macOS/Android | Rust + Tauri2 + React | “黄果”竖屏客户端、约 2.5MB 便携、HLS 代理；另有 [CoderL98/hghub-plugins](https://github.com/CoderL98/hghub-plugins) 插件源及 LNPANDY、Kepler16f、HGhubX 等分支 | 开源 |
| [gybeyond1/Veyra](https://github.com/gybeyond1/Veyra) | Android/NAS | Java + Docker | 红果/黄果多源聚合、私密模式、下载合并 | 开源 |
| [HEEKDragonOne/hongguo-web](https://github.com/HEEKDragonOne/hongguo-web) | Web/Docker | Node.js | 免登录分类榜单、在线播放、分集下载合并 | 开源 |
| [liangzai-kk/hongguo-short-drama-desktop](https://github.com/liangzai-kk/hongguo-short-drama-desktop) | Windows | 未核实 | 实时超分 / DLSS / FSR / 弹幕 | 开源 |
| [jiabenguiyin/hongguo-watch](https://github.com/jiabenguiyin/hongguo-watch) | Android 手表 | Kotlin | 红果短剧手表版 | 开源 |
| [KEJIYUNB/hongguo](https://github.com/KEJIYUNB/hongguo) | Android | Kotlin + LSPosed | 去广告/精简/VIP Hook/下载上限（逆向增强类） | 开源 |
| [kuoluoss/zhenguojian](https://github.com/kuoluoss/zhenguojian) | Android/Win/iOS | Flutter + Go | 红果鉴/真果鉴/蓝果鉴多站源（guoapp 分支） | 开源 |
| [ch6vip/fqapp](https://github.com/ch6vip/fqapp) | Android | Flutter + Rust | 番茄/红果聚合：小说/短剧/漫剧/听书 | 开源 |
| [zhangbaio/hongguo](https://github.com/zhangbaio/hongguo) | CLI/后端 | Java/Python(Frida) | 红果接口签名与下载核心，被多个 Mac 项目依赖 | 开源 |
| [ILikeVideo/HongGuoTV](https://github.com/ILikeVideo/HongGuoTV) | Android TV | 未核实 | 可选登录、片单同步、彩色弹幕、全库搜索 | 开源 |
| [tsukiyo-zero/hongguoTV](https://github.com/tsukiyo-zero/hongguoTV) | Android TV | Kotlin | N3urda 系可登录分支 | 开源 |
| [Amor5207/lvguo-tv](https://github.com/Amor5207/lvguo-tv) | Android TV/桌面/Web | Java/多端 | 绿果 TV 2.0 旧仓，已归档迁移至 lvguo-core | 开源（归档） |
| [JialaoLiu/hongguo-mac-release](https://github.com/JialaoLiu/hongguo-mac-release) | macOS | 未公开 | 红果 Mac 桌面版发布仓 | 仅 Releases |

> 注：这部分来自第二轮关键词普查，部分仓库未做源码级核实（标“未核实”）；`waligoraamodio288-rgb/hongguo-desktop-releases` 与 `P5UEDGK/hongguo-desktop-releases` 为同一闭源项目的发行地址变更线索。

## 2. UI 与交互逻辑精华（按主题）

### 2.1 TV / 大屏

**焦点状态机（`aston314` 的 tv-design.md，最值得直接规范化）**
- 屏幕分区：侧栏 / 频道 / 主播放或主操作 / 右侧操作 / 底部两行控制；方向键在分区内路由，跨区有明确边界。
- 每页记忆上次焦点与滚动位置；返回后焦点回到原卡片；弹窗/面板关闭后焦点回到触发控件。
- 返回优先级：右侧面板 → 控件层 → 全屏 → 上一页 → 退出确认（绝不一键退出）。
- 空闲 4s 隐藏控件并把焦点还给视频；弹窗默认焦点停在“取消/再想想”。

**遥控键位共识**
- 左右：快退/快进 10s；长按/连按加速（N3urda：连按 >4 次变 30s、250ms 去抖；lvguo-Android：>8 次变 30s；zfdang：长按 0.3s→2×、>5s→3×）。
- 确定键：切换播放/暂停并唤出控件（可配置）；菜单键：只开面板不改播放状态；上/下：切集（不响应长按连发）或进入进度条。
- 数字键直达选集；切集用单键或 320ms 双击窗（lvguo-Android）并给出提示；返回键兼容 HDMI-CEC 的 ACTION_UP。
- 播放中默认显示底部迷你进度条；4s 无操作隐藏其余控件。

**视觉与布局**
- 焦点用「描边 + 底色/亮度」而非放大裁切；5% overscan 安全边距；海报固定比例（N3urda 0.7、lvguo-Android 3:4、竖版 9:16 不裁切）。
- 首页形态：左栏 + 竖屏视频流（aston）、中央大卡自动播放 + 两侧预览（N3urda）、左频道 + 右 7 列海报墙（seanshigit）、继续观看置顶 + 进度角标 + 查看全部（lvguo 3.3.x）、双首页主题/三档 UI 缩放/长辈大字模式。
- 设置页：检查更新置顶并默认聚焦；三栏分组；接口自检入口。

**搜索与登录输入**
- 3×4 自绘九宫格数字键盘（aston，初始焦点 1）；A–Z 每键 6 个字母 + 联想词 + 历史（N3urda）；遥控全拼/首字母键盘（henson957）；首字母直达剧卡（core `search` 已支持拼音兜底）；焦点经过输入框不自动弹 IME。
- 扫码登录 + 手机扫码输词找剧 + 手机网页遥控（四 Tab：找剧/播放/片单/账户），电视退后台即断开、限制内存；局域网快传 APK/图片/视频。

**播放与预载**
- 下一集预载 1 集且有等待上限（aston 1.2s 放弃）；N3urda 预载下一集（3–5 集）；切集保留倍速/清晰度；当前帧定格过场；选集面板不重建；8s 停滞自动重试；空响应递增冷却；连播 3s 倒计时可取消且不吞最后 2s。
- 播放兜底矩阵：HTML5 → Media3 → MPV/软解；ByteVC2 自动回退兼容档或按需转码；HEVC 硬解失败切软解；清晰度标注真实上限。

### 2.2 手机 / 平板

- **沉浸刷剧手势**（lvguo-Android / OOIUa）：上下竖滑切集或换剧；横滑跟手拖动进度、中央实时预览、松手才 seek（≤90s）；长按临时 2×，长按后下滑锁倍速；双指外拉清屏；320ms 双击切集；每 30 集分段选集；0.5–3× 无级变速（0.01 步进）。
- **玻璃只做壳**：底栏/胶囊/抽屉可用液态玻璃或 miuix，**播放页恒纯黑底**；主题跟随系统/时段自动切换；平板 ≥720dp 用独立侧栏 + 多列海报而不是整体缩放。
- **信息架构**：首页继续观看 + 电影感轮播 + 三列/多列海报；详情主按钮「继续第 N 集」、次按钮「从头」；同 IP 默认收起；评论/弹幕/选集用底部抽屉；弹幕 6 档显示区、聚合计数 ×N、默认半屏、四档字号/透明度/速度/行数并记忆。
- **健康体验**：强制休息时段（23:30–07:00，提前 60/30/15s 提醒）、连续观看 60 分钟提醒、整点/半点报时（lvguo-Android 已有基础）。
- **手机当 TV 外设**：扫码输入、扫码登录、遥控控播，不强制装 App。

### 2.3 Windows / Web / NAS

- **键位对齐主流播放器**：Space 暂停、←→ 5s、Ctrl+←→ 30s、↑↓ 音量、C/X 调速、Alt+Enter 全屏、Ctrl+滚轮缩放、F 全屏、A 连播（PotPlayer/mpv 习惯）；可自定义键位。
- 窗口：记住几何信息，显示器断开回退主屏居中；Per-Monitor V2 + DIP 保存坐标；保持比例 letterbox；全屏落在当前屏幕；支持置顶、隐身/迷你小窗（自动暂停）、竖屏时窗口收窄。
- 侧栏模块可隐藏；滚轮/方向键刷剧 + 预加载；多源聚合搜索（红果/喜番/河马）；服务端 HLS 转码兜住 HEVC/VVC（hongguo-web）；下载合并 MP4 与诊断页。

### 2.4 华为智慧屏 4.3 专项结论

- 安装门槛：退出纯净模式 + 给文件管理开“安装未知来源应用”；系统只认 TV 版 APK（手机版可能装失败/闪退/遥控器无法控制）；可用 U 盘根目录、华为分享、智慧生活 App 推送。
- 灵犀指向遥控：未适配三方应用会出现按钮点按无响应、滑动无效、黑屏/闪屏/画面重叠，官方建议关闭指向改用方向键。**设计结论：纯方向键焦点必须有完整可用的体验；指针作为增强（三模输入），并先用实机抓事件定型。**
- 可直接参考 `wowzhhlm/hongguo-tv-huawei-screen`：targetSdk 30、v1+v2 签名、universal APK、独立包名、自源更新、Media3 预加载/解码器预暖。

### 2.5 车机（无现成项目，社区需求归纳）

- 用户要求：全屏并隐藏系统栏、自动横竖屏、**触屏单击直达**（不要 TV 的“聚焦 + 确定”两步）、历史/继续观看前置、搜索要支持扫码/语音/软键盘。
- 现状：横屏 + 触控为主，竖屏真人剧黑边明显；方向盘键大概率只映射系统媒体键；无项目做驾驶限制，需要自研（见 `docs/multi-platform-plan.md` 第 6 节）。

## 3. 横向能力矩阵（代表项目）

| 能力 | 覆盖情况与代表 |
| --- | --- |
| TV 焦点状态机 / 返回分层 | N3urda、aston314、jycao2、lvguo-Android（规则各不相同，但都有） |
| 遥控数字键 / 虚拟键盘 / 拼音直达 | N3urda（A–Z）、aston314（数字键盘）、henson957（全拼/首字母）、OOIUa（无 IME 遥控键盘） |
| 手机扫码遥控 / 第二屏 | N3urda（四 Tab 控制台）、jycao2（方向/触控板/指向/快传）、aston314（扫码输词）、HGTV（局域网迁移）、GuoDuo（同集同秒续看） |
| 预载下一集 | N3urda、aston314（1.2s 上限）、lvguo-drama（2 集）、lvguo-Android（首轮秒开+启动预热）、OOIUa（阈值控制）、hongguo-web |
| 起播预热 / 当前帧定格换剧 / 8s 停滞重试 | jycao2、zfdang、lvguo-Android、N3urda、aston314 |
| 播放兜底（HTML5→Media3→MPV/软解） | aston314（标准/MPV 双包）、N3urda（Android5 FFmpeg 软解包）、jycao2（ByteVC2 回退）、zfdang/hongguo-web（转码） |
| 弹幕调节 / 聚合 / 记忆 | HGTV（2–10 条聚合）、lvguo-Android（6 档区）、lvguo-drama（53 表情）、N3urda、aston314（30s 窗口） |
| 手势（竖滑/横拖预览/长按倍速/清屏） | lvguo-Android、OOIUa（最完整） |
| 多主题 / 缩放 / 长辈模式 | N3urda（5 主题）、HGTV（20 主题）、jycao2（3 档缩放/双主题）、seanshigit（长辈大字） |
| 游客本地 + 账号云同步 | 绿果、N3urda（本机/云分区 + 账号上限提示）、HGTV（迁移合并取高）、GuoDuo、lvguo-core-pure（匿名去账号） |
| 离线下载 / 整剧合并 | lvguo-core、hongguo-drama、jycao2（NAS/WebDAV）、hongguo-web（下载到 NAS）、HGTV（数据迁移） |
| 应用内更新（签名/多镜像） | N3urda（版本+摘要+原签名）、aston314（多镜像+24h 节流）、jycao2、hongguo-web（Ed25519）、lvguo-core（Core 单文件 SHA+魔数+ABI） |
| 诊断 / 自检 | aston314（WebView/MPV/掉帧快照）、jycao2（一键接口自检）、hongguo-open-player（结构化日志） |
| 内容分型（短剧/AI真人/漫剧） | core 已支持分类类型与频道透传；各客户端 UI 暴露程度不一（lvguo-core #71 仍开放） |
| 下载管理 | lvguo-core 最完整；aston314、N3urda、lvguo-Android 无内置下载 |
| 车机专属体验 | **无项目覆盖**（需自研） |
| 华为智慧屏 4.3 适配 | 仅 `hongguo-tv-huawei-screen` 专门适配；其余靠 Android TV APK 兼容 |

## 4. 社区高频问题与坑（跨项目）

| 问题 | 表现 / 证据 | 应对 |
| --- | --- | --- |
| 取流/签名高频失效 | N3urda #17/#72、HGTV #156（V5SignatureFailedException）、aston #168（VIDEO_MODEL_EMPTY）、分享迷“一天就挂了/一直不停重连” | 多路径取流热修复（新协议→旧接口→网页兜底）、首页/搜索/播放/联想一键自检、每日接口契约检查、空响应递增冷却、Core 单文件热更快速修复 |
| 匿名设备限流 | openhongguo README（2026-10-29 起匿名设备播放模型基本只返回一次）、N3urda #119 | 设备档案持久化、自动轮换、退避冷却、远程 signer 降级；错误分级 + `retryAfter` |
| 解码兼容 | HGTV #12 车机不支持 HEVC、#133 1080P 花屏、#141 硬解被切软解、#99 约 1 分钟卡缓冲；aston #243 MPV 1080P 卡顿；智慧屏版换集黑屏 | 播放器兜底矩阵、ByteVC2 自动回退/转码、解码器预暖与保守回退预加载、能力探测 + 诊断页 |
| 切集/连播不稳定 | N3urda #53 切集卡住；HGTV #25 集间卡死；jycao2 #43 切集绿闪、#47 吞最后 2 秒；yangbin #218 seek 音画不同步 | 下一集接管 + 下下集预热；保留最后一帧；连播倒计时可取消；进度 ±10s 保存 |
| 升级与签名冲突 | 开发签名不能覆盖正式包，卸载即丢本机数据（N3urda/aston/HGTV）；自动更新回退事故（yangbin #302）；更新弹窗挡播放 | 签名校验 + 断点续传 + 多镜像 + 回前台续装 + 未知来源引导；冲突不盲卸；播放中不弹；热更带 `.attempt` 回滚 |
| 第三方互动限制 | 退出登录反而可用（N3urda #181）；第三方发评论被设为“仅自己可见”（GuoDuo FAQ） | 对评论/弹幕“仅自己可见”给出说明；不依赖第三方写能力做核心卖点 |
| 平台限制 | 鸿蒙 4.3 纯净模式/未知来源/仅认 TV 版；灵犀指向对未适配应用异常；WebView2/HEVC 扩展缺失；DNS 拦 `snssdk.com` 致注册失败 | 提供安装指引与诊断；方向键优先三模输入；播放诊断暴露 DNS/注册/解码状态 |
| 竖屏短剧在 16:9 大屏 | 什么值得买复盘评论：“竖屏剧在 16:9 电视就是黑边小窗”“低码率越大越糊”“剧不全、无相关推荐” | 竖屏居中 + 动态模糊/纯黑背景（或放大画幅 + 氛围背景）；横屏漫剧铺满；桌面竖屏收窄窗口；标注真实清晰度上限 |
| 假包与数据不互通 | 下载站同包名不同签名、网盘/公众号更新招骂；悬浮小电视进度不同步手机；换包名丢数据与登录态 | 官方签名与校验说明；应用内校验更新；云同步进度；包名与签名长期稳定 |
| 内容检索局限 | N3urda #25 TV 搜不到手机能搜到的剧；#227 无选季；HGTV 多季/合集 ID 残缺；lvguo-core #71 分类不全/搜索缺类型/刷剧缺三态 | 搜索增强（首字母/联想/类型过滤）、多季兜底、同 IP 相关作品、内容分型全端暴露 |

## 5. 社区与平台事实（安装 / 使用）

- **华为智慧屏 / 鸿蒙 4.x**：HarmonyOS 2–4 可通过 U 盘根目录、华为分享、智慧生活 App、应用市场安装 APK；4+ 按来源单独授权“安装外部来源应用”并可能需退出纯净模式；官方要求装 TV 版（手机版可能装失败/闪退/遥控器无法控制），三方兼容性不保证。灵犀指向遥控对未适配应用会出现点击无响应、滑动无效、黑屏/闪屏/画面重叠，官方建议关指向改用方向键。
- **Android 车机**：B 站有“红果大屏搜索版”演示（免广告、手动搜索、全屏播放、字幕/清晰度可调，靠网盘/迅雷安装）；比亚迪横屏方案为系统自动旋转、强制横屏 App（无障碍）或分屏；腾势车机可装第三方 App。未发现红果客户端对方向盘键/旋钮的专门适配。
- **用户评价关键词**：免广告、遥控简单、老人小孩可用、手机扫码搜剧/遥控好评；吐槽集中在源失效、手机端加载慢、遥控打字慢、安装入口藏得深、竖屏黑边、低码率糊。

## 6. 对绿果多端重设计的可执行借鉴

### P0（先定规范与基础设施）
1. **焦点/输入状态机规范**（TV、智慧屏、车机共用文档）：分区路由、焦点与滚动记忆、返回优先级、控件隐藏焦点归还、弹窗默认聚焦、指针/方向键/触控三模输入。
2. **统一设计 token**：主题色板、10-foot 字号、5% 安全边距、海报比例、焦点描边+底色、三档 UI 缩放/长辈模式；播放页恒纯黑、玻璃只做壳。
3. **内容分型全端暴露**：短剧 / AI 真人 / 漫剧三类筛选接入分类、搜索、刷剧；core 侧已有分类类型与 `videoTypePreferences`，搜索侧补类型过滤参数。
4. **游客一等公民**：本地库为真相源、登录仅云同步、账号上限与降级写入明示；可评估补本地收藏/预约。

### P1（手机 / 平板 / 车机 Flutter）
5. **手势规格**：竖滑切集、横滑跟手预览 seek、长按 2×、长按下滑锁倍速、双指清屏、24/30 集分段选集、无级变速与快捷倍速面板；车机改成单击直达 + 大触控。
6. **预载交接**：`PlayerSession` 持有下一集控制器直接交接（0ms）+ 下下集预热；首屏只等首帧（目标 ≤700ms）；详情页预热首集；8s 停滞重试；空响应冷却。
7. **沉浸式视觉**：继续观看置顶 + 进度角标 + 查看全部；详情主按钮“继续第 N 集”；竖屏 9:16 不裁切 + 模糊背景；主题/时段自动切换；平板多列侧栏，不做整体缩放。
8. **车机专属**：全屏隐藏系统栏、自动横竖屏、单击直达、历史前置、夜间深色、大触控 ≥56dp、方向盘媒体键、音频焦点、行车安全暂停与驻车恢复。

### P2（TV / 智慧屏 Java 壳与 Windows）
9. **TV/智慧屏**：`InputRouter` 三模输入（方向键焦点 / 指针 hover-click-scroll / 触控）；手机扫码遥控 + 扫码输词 + 数字键盘/A–Z 键盘；诊断页（WebView/解码器/接口自检）；智慧屏用 `hongguo-tv-huawei-screen` 的 targetSdk 30 + v1/v2 签名经验。
10. **更新体系**：应用内更新签名/摘要校验 + 多镜像 + 断点续传 + 回前台续装 + 未知来源引导；Core 热更保留 SHA/魔数/ABI/`.attempt` 回滚；播放中不弹更新。
11. **Windows**：PotPlayer/mpv 键位、可改键、窗口几何记忆、显示器断开回退、Per-Monitor V2、置顶/迷你窗、可隐藏侧栏模块、诊断页。
12. **播放兜底矩阵**：HTML5→Media3→MPV/软解；ByteVC2 不进入默认档（core 已跳过）或按需转码；HEVC 失败降级并提示。

## 7. 许可证与合规提醒

- **本项目协议**：代码采用 GPL-3.0；对外分发时整体继续以 GPL-3.0 开源，需提供对应源码。
- **兼容性结论**：
  - `GPL-3.0-only` / `GPL-3.0-or-later` 项目（N3urda/hongguoTV、aston314/hongguo-tv、lvguo 系、jycao2、seanshigit、tsukiyo-zero、10268697/lvguo-Android、OOIUa 等）：**可直接复用、移植、修改代码**。
  - `Apache-2.0` 项目（openhongguo、Media3 等）：可并入 GPLv3，保留版权与 NOTICE 声明、附带许可证副本。
  - `MIT`（HGTV 主仓，注意其 `MediaCrypto.kt` 单独标注 GPL-3.0-only）：可兼容使用，保留版权与许可声明。
  - 闭源 / 仅 Releases / 无明确许可证的项目（hongguo-player、P5UEDGK 等）：**不复制代码**，仅可参考公开描述、界面与交互设计。
- **署名与公开声明要求（每次移植代码必须做）**：
  1. 在根目录 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md) 登记：来源项目、仓库链接、许可证、引用的 commit/tag、使用文件/模块、修改说明。
  2. 保留原版权与许可证声明；如整目录/文件移植，复制原 LICENSE 或在其旁注明；涉及 GPL-3.0-only 的代码注明 `GPL-3.0-only`。
  3. 在移植文件的头部（或模块说明）注明来源与修改日期，不删除原作者署名。
  4. 新增的衍生代码仍按 GPL-3.0 分发，README/发行包附第三方声明。
- **现有先例**：`hosts/android-tv/THIRD_PARTY_NOTICES.md` 已记录 TV 播放模块中适配自 `N3urda/hongguoTV`（commit `18c37c2`，GPL-3.0-only）的签名与请求代码，源文件位于其 `tv-playback-module/`——后续移植沿用同一格式。
- **建议可直接移植/借鉴的重点对象**：`aston314/hongguo-tv` 的 `docs/tv-design.md` 焦点分区思路（文档可借鉴，代码亦可）、`wowzhhlm/hongguo-tv-huawei-screen` 的智慧屏 4.3 适配（targetSdk 30、v1+v2 签名）、`10268697/lvguo-Android` 的 Compose 播放页手势、`OOIUa/hongguo-android` 的手势与预加载、`jycao2/hongguoTV` 的接口自检/手机遥控交互、`openhongguo` 的错误分级与契约检查思路。移植前按上面 4 步登记。
- 非开源/下载站二次打包版本存在安全与封号风险，不纳入参考。

## 8. 调研覆盖与主要来源

- 覆盖：GitHub 仓库/Issue/Release/设计文档/源码目录；掘金、CSDN、什么值得买、分享迷、豆瓣、B站、华为官方支持/开发者问答、荣耀支持、ZOL/有赞/PChome 问答等网页可索引内容。酷安、贴吧未检索到可核验的公开讨论。
- 局限：部分闭源项目仅能依据发行说明/文章描述；个别 star/下载量读数随时间与来源不同（已标“约”）；`Amor5207/mujian`、`Amor5207/guodong` 与红果的关系未确认；未做抓包级协议验证。
- 主要来源：
  - [N3urda/hongguoTV](https://github.com/N3urda/hongguoTV) · [#119 限流](https://github.com/N3urda/hongguoTV/issues/119) · [PHONE_CONTROL.md](https://github.com/N3urda/hongguoTV/blob/main/docs/PHONE_CONTROL.md)
  - [aston314/hongguo-tv](https://github.com/aston314/hongguo-tv) · [tv-design.md](https://github.com/aston314/hongguo-tv/blob/main/docs/tv-design.md) · [player-actions.md](https://github.com/aston314/hongguo-tv/blob/main/docs/player-actions.md) · [hongguo-tv-releases](https://github.com/aston314/hongguo-tv-releases)
  - [jycao2/hongguoTV](https://github.com/jycao2/hongguoTV)
  - [pan8664716/HGTV](https://github.com/pan8664716/HGTV) · [#12 车机 HEVC](https://github.com/pan8664716/HGTV/issues/12) · [#156 签名失败](https://github.com/pan8664716/HGTV/issues/156)
  - [wowzhhlm/hongguo-tv-huawei-screen](https://github.com/wowzhhlm/hongguo-tv-huawei-screen) · [seanshigit/hongguoTV-livingroom](https://github.com/seanshigit/hongguoTV-livingroom) · [tsukiyo-zero/hongguoTV](https://github.com/tsukiyo-zero/hongguoTV) · [henson957/Hongguo-player-TV](https://github.com/henson957/Hongguo-player-TV)
  - [10268697/lvguo-Android](https://github.com/10268697/lvguo-Android) · [OOIUa/hongguo-android](https://github.com/OOIUa/hongguo-android) · [Arlene206/lvguo-core-pure](https://github.com/Arlene206/lvguo-core-pure) · [81199000/GuoDuo](https://github.com/81199000/GuoDuo) · [never88gone/THLRedGuo](https://github.com/never88gone/THLRedGuo) · [yuyi2023/hongguo-harmony](https://github.com/yuyi2023/hongguo-harmony) · [enginJie/guoapp](https://github.com/enginJie/guoapp)
  - [beilunyang/openhongguo](https://github.com/beilunyang/openhongguo) · [Amor5207/lvguo-core](https://github.com/Amor5207/lvguo-core) · [Amor5207/lvguo-mobile](https://github.com/Amor5207/lvguo-mobile)
  - [yangbin1322/hongguo-player](https://github.com/yangbin1322/hongguo-player) · [jackotom/hongguo-drama](https://github.com/jackotom/hongguo-drama) · [margbug01/MyDouyin](https://github.com/margbug01/MyDouyin) · [zfdang/hongguo-open-player](https://github.com/zfdang/hongguo-open-player) · [kid941005/hongguo-web](https://github.com/kid941005/hongguo-web) · [dddmiku/hongguo-desktop](https://github.com/dddmiku/hongguo-desktop) · [P5UEDGK/hongguo-desktop-releases](https://github.com/P5UEDGK/hongguo-desktop-releases)
  - [掘金：红果短剧 TV/桌面项目盘点](https://juejin.cn/post/7711653850579861530) · [什么值得买：红果上电视复盘](https://post.smzdm.com/p/a956ep5e/) · [分享迷 HGTV/红果TV](https://www.fenxm.com/1603.html)
  - [华为支持：灵犀指向遥控三方应用说明](https://consumer.huawei.com/cn/support/content/zh-cn15974895/) · [华为支持：应用安装失败](https://consumer.huawei.com/cn/support/content/zh-cn15773624) · [荣耀支持：智慧屏应用管理](https://www.honor.com/cn/support/content/zh-cn12201/)
  - [B站：车机演示（红果大屏搜索版）](https://www.bilibili.com/video/BV1CHx56yEBW) · [豆瓣：平板体验讨论](https://m.douban.com/group/topic/327948967/) · [PotPlayer 快捷键](https://www.potplayer-cn.com/potplayer-shortcuts-guide) · [mpv manual](https://mpv.io/manual/master/)

