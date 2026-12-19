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


## 逐项验证记录（root 真机 vkwgij6tlnxw7xws）

| 批次 | 项目 | 验证方式 | 结果 |
| --- | --- | --- | --- |
| 1 | `foryou` 首页推荐 | debug 包启动后首页有内容、可滚动 | 通过 |
| 1 | `search` 搜索 | 搜索 `love` 返回 7 部剧，卡片与详情按钮正常 | 通过 |
| 1 | `detail` + `play` | 点「立即播放」后视频出画面、进度条出现 | 通过 |
| 1 | `me` / `history.list` / `favorites.list` / `reservations.list` | 未登录状态，无法验证云端读写 | 待登录验证 |
| 1 | `favorite.set` | 未执行写入，未验证 | 待验证 |
| 1 | `core.update.*` | 设置页显示 1.6.0；检查/回滚按钮未实际点击 | 待验证 |

> 设备 `ro.debuggable=0` 且为 user 构建，应用日志被系统过滤，因此以 UI 可见结果和截图作为验证证据，不使用 logcat 作为判定依据。


## 手机端补测记录（root 真机，官方红果 App 已登录）

| 项目 | 结果 |
| --- | --- |
| 扫码登录二维码显示 | 通过 |
| 一键跳转红果官方 App | 通过 |
| 从官方 App 切回后登录态 | 通过（用户确认登录正常） |
| 首页推荐 | 通过 |
| 搜索/详情/播放 | 通过（见第一批） |


## Core 推荐登录后补测（debug 10028）

- 登录态下默认「推荐」页改走 Core `foryou`，不再使用 hongguo-android 原 Java 网关。
- root 真机安装 debug 10028 后，首页出现完整推荐卡片（试播·第1集、标题、简介、热度），UI 无「加载推荐失败」。
- 结论：登录态推荐链路已按 Core 打通。


## Core 能力接入补测（debug 10029）

| 能力 | 验证方式 | 结果 |
| --- | --- | --- |
| `suggest` | 搜索框输入 `love`，观察联想词 | 通过：返回 LOVE、扑通扑通LOVE、双向Secretlove 等 |
| `foryou` | 已登录首页推荐 | 通过：首页显示剧集与「立即播放」 |
| `login.qr.start` / `login.qr.poll` | 扫码登录 + 一键跳转官方 App | 通过（用户确认） |
| `app.update.check` / `core.update.*` | 设置页入口与版本显示 | 入口可见，按钮未逐项点击 |


## 首页频道 Core 化验证（debug 10031）

- `HomeChannelPager` 的 feed 与 catalogue 回调均改为 Core `foryou` / `category.list`，不再使用 `accounts::recommendations` 旧网关。
- Core `category.list` type 使用 `human`（真人剧）与 `comic_series_rank`（漫剧）。
- root 真机已登录验证：真人剧显示「立即播放 · 全 87 集」；漫剧显示「立即播放 · 全 149 集」，均可加载。
