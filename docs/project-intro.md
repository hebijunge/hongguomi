# 红果迷 · 项目简介

**红果迷**是一个基于统一核心 `lvguo-core` 的开源多端短剧客户端，用一套业务内核覆盖 **手机、平板、车机、Android TV、华为智慧屏、Windows PC** 六种屏幕。

## 一句话介绍

> 一个核心、三个产品包、六种屏幕：免登录即可搜索与 1080p 播放，支持离线下载、多端云同步与单文件热更新。

## 三个产品包

| 产品 | 适用设备 | 包名 / 标识 | 形态 |
| --- | --- | --- | --- |
| **红果迷** | 手机、平板、车机 | `com.hongguomi.ajun` | Flutter 自适应通用应用（手机 / 平板 / 车机同一安装包） |
| **红果迷 TV / 智慧屏** | Android TV、投影盒子、华为智慧屏 4.3 | `com.hongguomi.ajun.tv` | Java 原生 + Media3 大屏应用 |
| **红果迷PC** | Windows 10/11 | 红果迷PC 安装程序 | Rust 薄宿主 + 共享 Web UI |

## 核心亮点

- **单一核心**：`lvguo-core`（1.6.0 / ABI v1）统一封装请求签名、设备注册、扫码/短信登录、内容检索、CENC 流式解密、多线程下载、账号云同步、应用更新与诊断；外层不接触任何签名与解密逻辑。
- **多屏体验**：
  - 手机/平板/车机：600 / 840dp 断点自适应 1/2/3 栏，横竖屏与分屏不重建播放器，`PlayerSession` 保活并在页面退出后暂停保热 5 分钟；PiP、音频焦点打断恢复、方向盘媒体键。
  - TV / 智慧屏：方向键焦点状态机 + 指针遥控三模输入（悬停、点击、滚轮），竖版 9:16 海报、5% 安全边距、扫码登录与手机遥控。
  - Windows：系统 WebView 无边框窗口、960×600 窄窗适配、窗口几何记忆、100%–200% DPI、`mpv` 硬解与 CAS/FSR/Anime4K 画质增强。
- **播放与离线**：本地流式解密网关边下边解（不落盘）、H.264 优先兼容选档、多线程断点下载、仅 Wi-Fi/存储配额、整剧 MP4 无损合并。
- **游客优先**：免登录可用；本地历史、收藏、预约均加密落盘（`LVG1:` AES-256-CTR + HMAC-SHA256），登录后与云端合并。
- **内容发现**：首页继续观看置顶、推荐 / 漫剧 / 真人剧 / AI 剧分型、多维分类筛选、搜索联想与类型筛选、剧评与时间轴弹幕。
- **可靠更新**：Core 单文件热更（SHA-256 + 二进制魔数 + ABI 校验 + 失败回滚），应用更新支持 SHA-256 校验与断点续传，诊断/自检原生可用。

## 技术架构

```text
TV / 智慧屏（Java + Media3）──JNI──┐
手机 / 平板 / 车机（Flutter）──FFI──┼── lvguo-core 1.6.0（Rust · C-ABI）
Windows PC（Rust 宿主 + Web UI）──C-ABI──┘
```

- **核心**：Rust `cdylib`，导出 11 个 C-ABI 函数、Android JNI 桥接与本地 HTTP RPC；业务统一为 99 个 Action + JSON。
- **数据**：`library.json` / `session.json` 等敏感文件本地加密，跨端通过账号云同步续播进度、收藏与预约。
- **发布**：`.github/workflows/release.yml` 支持 `v*`（客户端全家桶）与 `core-v*`（Core 单文件与热更清单）两条版本线。

## 适用人群

- 想在大屏电视、车机、平板、手机与 Windows 上统一追短剧的个人用户；
- 希望基于现成 Core 快速定制自己客户端的开发者（参照 `sdk/API_SPEC.md` 与 `sdk/lvguo_core.h`）。

## 文档导航

- [README](../README.md) · [多端方案](multi-platform-plan.md) · [Core 能力地图](core-capability-map.md) · [开工文档](implementation-guide.md) · [设计 token](design-tokens.md) · [体验基线](experience-baseline.md) · [可视化稿](multi-platform-mockup.html)

本项目以 GPL-3.0 开源，仅供个人学习与技术研究使用，与红果短剧及其关联公司无关。
