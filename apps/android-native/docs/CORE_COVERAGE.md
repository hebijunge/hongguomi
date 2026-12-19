# 原生 Android 端 Core 能力覆盖审计

> 状态：第一阶段（内容/播放链路）已接入，账号/下载/诊断等仍由原有 Java 层提供或暂未使用。

## 已使用（代码中直接调用）

| 能力 | 位置 | 说明 |
| --- | --- | --- |
| `foryou` | `DramaRepository.discover` | 首页推荐流 |
| `search` | `DramaRepository.search` | 搜索 |
| `detail` | `DramaRepository.details` | 详情与剧集列表 |
| `play` | `DramaRepository.prepare` | 返回 Core 本地 CENC 解密流，交给 Media3 |
| `login.qr.start` | `AccountRepository.startCoreQrLogin` | 扫码登录二维码与一键跳转授权链接 `open` |
| `login.qr.poll` | `AccountRepository.startCoreQrLogin` | 轮询扫码登录状态；确认后 `refresh()` 账号资料 |
| `app.update.check` | `UpdateViewModel.check` | 应用更新检查优先走 Core，失败时回退旧源 |
| `core.update.status` / `core.update.check` / `core.update.rollback` | 设置页「核心更新」 | 显示 Core 版本/渠道/ABI 状态，支持检查热更与回滚 |

## 尚未使用（按优先级）

| 优先级 | 能力 | 建议 |
| --- | --- | --- |
| P0 | `accounts.list` / `accounts.switch` / `me` / `logout` | 当前账号状态仍由旧 Java/Web 层恢复，建议下一阶段把账号资料和账号切换迁到 Core |
| P0 | `favorites.list` / `favorite.set` / `history.list` / `reservations.list` / `reservation.set` / `progress.report` | 片单/历史/预约/进度是核心用户数据，应迁到 Core 统一格式 |
| P1 | `danmaku` / `danmaku.send` / `danmaku.like` | 弹幕读写迁到 Core，移除旧 OkHttp 客户端 |
| P1 | `download.*` / `download.local` / `download.merge` / `download.settings.*` | 离线下载迁到 Core，复用多线程、CENC 解密和纯 Rust 合并 |
| P1 | `app.update.*` / `core.update.*` | 应用与 Core 更新迁到 Core 的校验/断点续传/回滚链路 |
| P2 | `home` / `rank` / `category.options` / `category.list` / `suggest` / `seasons` | 发现页、榜单、分类、联想、多季列表迁到 Core，覆盖更完整内容能力 |
| P2 | `comments.*` / `reviews.*` / `creator.*` / `user.*` / `related.works` / `book.*` | 社区、演员、原著内容由 Core 提供，替换旧协议层 |
| P3 | `core.diagnostics` / `core.selfcheck` / `core.info` / `dns.*` / `media.prefetch` | 设置页诊断与性能预热，建议作为收尾增强 |

## 结论

当前是「Core 优先、旧层兜底」的最小可用接入：用户可见的首页推荐、搜索、详情、播放和一键授权已经走 Rust Core；但原生端仍保留大量 Java 协议代码，Core 全量能力尚未完全使用。后续按上表从 P0 开始迁移，每完成一类就删除对应旧层实现，避免双协议并存带来的行为分歧。
