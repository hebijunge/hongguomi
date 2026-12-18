# Third-Party Notices / 第三方署名与开源声明

本项目（绿果 / lvguo-core 系列）整体以 **GNU General Public License v3.0（GPL-3.0）** 分发，见仓库根目录 [LICENSE](LICENSE)。

GPL-3.0 项目的代码可以直接复用、移植和修改到本项目中。为满足 GPL-3.0 与各上游许可证的署名义务，**每次移植第三方代码时必须在下方“移植代码登记表”中登记**，并保留原项目的版权与许可证声明。

## 规则

1. 允许复用/移植：GPL-3.0-only、GPL-3.0-or-later、Apache-2.0、MIT/BSD 等与 GPLv3 兼容的许可证；保留原版权、许可文本与 NOTICE（若有）。
2. 禁止复制：闭源 / 仅二进制发布 / 无明确许可证的项目（仅可参考公开的界面与交互设计）。
3. 每次移植记录：来源项目、仓库链接、许可证、commit/tag、使用位置、修改说明、登记日期。
4. 移植文件头部（或模块 README）加一行来源说明，例如：`Adapted from <repo> (commit <sha>, GPL-3.0-only); modified by lvguo contributors.`
5. 发行包/README 中引用本文件；新增衍生代码继续按 GPL-3.0 分发。

## 移植代码登记表

| 日期 | 来源项目 | 许可证 | 引用版本（commit/tag） | 使用位置 | 修改说明 |
| --- | --- | --- | --- | --- | --- |
| 既有 | [N3urda/hongguoTV](https://github.com/N3urda/hongguoTV) | GPL-3.0-only | `18c37c2` | `hosts/android-tv/`（`tv-playback-module/`，详见 `hosts/android-tv/THIRD_PARTY_NOTICES.md`） | 适配签名与请求代码 |
| 待补 | — | — | — | — | 移植时填写 |

## 仅参考设计（未复制代码）的候选来源

下列项目在方案与视觉设计中参考了公开的交互、布局或文档，**目前未复制源码**；若后续移植代码，请先移入上表登记。

| 项目 | 许可证 | 参考内容 |
| --- | --- | --- |
| [aston314/hongguo-tv](https://github.com/aston314/hongguo-tv) | GPL-3.0 | `docs/tv-design.md` 焦点分区状态机、返回层级、数字键盘 |
| [N3urda/hongguoTV](https://github.com/N3urda/hongguoTV) | GPL-3.0-only | TV 遥控键位、手机控制台、设置置顶更新项 |
| [jycao2/hongguoTV](https://github.com/jycao2/hongguoTV) | GPL-3.0（以仓库为准） | 手机遥控/触控板、接口自检、三档缩放、预载/冷却 |
| [pan8664716/HGTV](https://github.com/pan8664716/HGTV) | MIT（`MediaCrypto.kt` 为 GPL-3.0-only） | 弹幕聚合、多主题、局域网迁移思路 |
| [wowzhhlm/hongguo-tv-huawei-screen](https://github.com/wowzhhlm/hongguo-tv-huawei-screen) | 以仓库为准 | 华为智慧屏 4.3 适配（targetSdk 30、v1+v2 签名、解码器预热） |
| [10268697/lvguo-Android](https://github.com/10268697/lvguo-Android) | GPL-3.0 | Compose 播放页手势、七键底栏、休息提醒 |
| [OOIUa/hongguo-android](https://github.com/OOIUa/hongguo-android) | 以仓库为准 | 无级变速、长按倍速/锁速、清屏、分段选集、预载阈值 |
| [beilunyang/openhongguo](https://github.com/beilunyang/openhongguo) | Apache-2.0 | 错误分级 `retryAfter`、设备轮换、每日契约检查思路 |
| [kid941005/hongguo-web](https://github.com/kid941005/hongguo-web) | 以仓库为准 | 服务端 HLS 转码、Ed25519 OTA 思路 |
| [zfdang/hongguo-open-player](https://github.com/zfdang/hongguo-open-player) | 以仓库为准 | 8 秒停滞重试、长按倍速、结构化日志 |
| [PotPlayer 快捷键文档 / mpv manual](https://mpv.io/manual/master/) | 公开文档 | Windows 键位约定 |

> 注：本表“以仓库为准”的许可证请在移植前到对应仓库 LICENSE 文件复核并在登记表写明。

## 应用依赖的第三方组件

- Android TV 壳内置的 AndroidX Media3、Guava、Kotlin、ZXing 等组件声明见 [`hosts/android-tv/THIRD_PARTY_NOTICES.md`](hosts/android-tv/THIRD_PARTY_NOTICES.md)。
- Rust workspace 依赖（Cargo.lock）与 Flutter/Web 依赖的许可证清单在各发行包中随附。
