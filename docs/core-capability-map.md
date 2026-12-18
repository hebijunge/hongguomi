# lvguo-core 能力地图（v1.5.0 / ABI v1）

> 依据源码逐项核对：`core/src/*`、`sdk/lvguo_core.h`、`sdk/API_SPEC.md`、`sdk/UPDATE_SPEC.md`、`core/tests/*`（2026-12-18）。
> 统计口径：可调用 **Action 共 99 个名称** = 95 个独立能力 + 4 个别名（`core.options.set`、`danmaku.list`、`downloads.merge`、`downloads.merge.status`）；`sdk/API_SPEC.md` 未收录其中一部分（见第 13 节）。

## 1. 概览

| 项 | 值 |
| --- | --- |
| 版本 / ABI | `CORE_VERSION=1.5.0`、`CORE_ABI_VERSION=1`（`core/src/config.rs`） |
| crate 形态 | `lvguo-core`：`cdylib` + `staticlib` + `rlib`；Android 目标额外编入 JNI |
| 业务入口 | 全部收敛到 `AppCore::dispatch(action, params)`（`core/src/runtime.rs`），C-ABI / JNI / HTTP RPC 共用同一条代码路径 |
| 平台标识（`current_target_id`） | `android-arm64-v8a`、`android-armeabi-v7a`、`ohos-arm64-v8a`、`ohos-x86_64`、`ios-aarch64`、`ios-aarch64-sim`、`ios-x86_64-sim`、`windows-x86_64`、`windows-x86`、`macos-aarch64`、`macos-x86_64`、`linux-x86_64`、`linux-x86`、`linux-aarch64`、`linux-armv7` |
| 关键依赖 | tokio（统一多线程 Runtime）、reqwest（rustls-tls）、aes/ctr/cbc、sha2/md-5、flate2、serde、jni（仅 Android） |
| 无强制登录 | 浏览/搜索/详情/播放/下载默认可用；登录仅用于云同步（收藏/历史/预约/发评弹幕等写操作） |

## 2. 对外入口与回调

### 2.1 C-ABI（`core/src/lib.rs`，实导出 11 个；头文件 `sdk/lvguo_core.h` 声明 10 个）

| 函数 | 说明 |
| --- | --- |
| `lvguo_core_abi_version()` | 返回 ABI 主版本（1） |
| `lvguo_core_version()` | 返回版本字符串（静态只读，不可释放） |
| `lvguo_init(config_json)` | 初始化全局单例，参数为 `CoreInitConfig` JSON；也接受纯目录字符串或 NULL（默认目录 `<data_local_dir>/Lvguo`）；返回 `{ok,data:{version,abiVersion,target,mediaBaseUrl,dataDir}}` |
| `lvguo_call(action, params_json)` | 同步执行任意 Action，返回 `{ok:true,data}` 或 `{ok:false,error}`；字符串需 `lvguo_free` |
| `lvguo_start_http(bind_addr, static_dir, caps_json)` | 启动内嵌 HTTP/1.1 服务，返回 `{addr, baseUrl}`；重复调用返回已有地址（`start_http` 幂等）；`caps_json` 反序列化为 `HostCapabilities` |
| `lvguo_register_asset_provider(cb)` | 注册宿主内嵌静态资源回调（path → bytes/mime），命中返回 1 |
| `lvguo_register_native_player(cb)` | 注册宿主原生播放器回调（输入播放参数 JSON，输出响应 JSON）；注册成功即置 `capabilities.nativePlayer=true` |
| `lvguo_media_revive()` | 本地媒体解密服务在原端口重新监听（移动端/车机回前台） |
| `lvguo_shutdown()` | 关闭 Tokio Runtime、媒体服务、下载调度器 |
| `lvguo_free(ptr)` / `lvguo_free_string(ptr)` | 释放堆字符串；`lvguo_free_string` 为兼容别名，**头文件未声明** |

注意：`init_core` 为进程级单例——首次初始化后再次调用会直接返回已有实例（新配置被忽略），宿主必须只初始化一次。

### 2.2 JNI（`core/src/jni_bridge.rs`，仅 `target_os = "android"` 编入）

包名/类名固定为 `ink.pengfei.lvguo.core.CoreBridge`，5 个静态方法：

- `nativeAbiVersion() -> int`、`nativeVersion() -> String`
- `nativeInit(configJson) -> String`：未传 `hostKind` 时默认 `"android-tv"`；**强制 `low_memory = true`**；返回 `{ok,data:{version,abiVersion,target,mediaBaseUrl,dataDir}}`
- `nativeCall(action, paramsJson) -> String`
- `nativeShutdown() -> void`

### 2.3 鸿蒙 NAPI（`sdk/harmony/lvguo_core_napi.cpp`，保留不启用）

`abiVersion()`、`version()`、`init(configJson)`、`call(action, paramsJson)`（异步）、`callSync`、`startHttp(bindAddr, staticDir?, capsJson?)`、`reviveMedia()`、`shutdown()`，共 8 个导出。

### 2.4 内嵌 HTTP RPC 与本地服务（`core/src/http_server.rs` + `media_server.rs`）

| 端点 | 说明 |
| --- | --- |
| `POST /api/call` | 通用 RPC：`{"action","params"}`；Web 隔离模式下拦截受保护 Action（见 4.3） |
| `GET /api/capabilities` | 返回宿主能力 JSON（`HostCapabilities`） |
| `GET /api/ping` / `GET /healthz` | 存活探测；`/healthz` 返回 version/abiVersion/target |
| `GET /api/*`（80+ 条 REST） | 内容/账号/评论/弹幕/历史/收藏/下载/更新/诊断等；详见 `sdk/API_SPEC.md` 与第 4 节 |
| `GET /img?u=<https 图片 URL>` | 图片代理：仅允许 `*.fqnovelpic.com`、`*.byteimg.com`、`*.douyinpic.com`、`*.pstatp.com`、`*.snssdk.com`、`*.douyincdn.com`，单图 ≤ 8 MiB |
| `GET/HEAD /media/:vid.mp4?q=<清晰度>&online=1` | 本地解密流媒体网关（见第 5 节） |
| `POST /api/native/play` | 触发宿主注册的原生播放器回调（Web 隔离下 403） |
| `GET /api/diagnostics?probe=1` | 诊断：core 版本/平台/uptime、进程内存、下载统计、可选上游与更新服务连通性探测；隔离模式下脱敏 |
| 其余路径 | 先查宿主资产回调 → 再查外置静态目录 → SPA 路由回退 `/pc/index.html`；SPA 路由白名单：`/`、`/home`、`/feed`、`/rank`、`/category`、`/mine*`、`/detail/*`、`/related/*`、`/creator*`、`/play`、`/settings`、`/search`、`/downloads` |

## 3. 初始化配置（`CoreInitConfig`，camelCase）

| 字段 | 说明 |
| --- | --- |
| `dataDir` | 数据目录；空则 `<系统数据目录>/Lvguo` |
| `hostKind` | 宿主标识；`"web"` 触发多用户会话隔离；`"android-tv"` 走低内存线程裁剪；`"pc"` 在能力默认值里点亮 desktop/download |
| `updateMode` | `default / custom / disabled`（可选） |
| `customUpdateUrl` | 自建核心更新清单 URL（可选） |
| `lowMemory` | 低内存档：Tokio worker 2–4、线程栈 4 MiB（默认 worker `clamp(2,8)`、栈 8 MiB） |
| `appVersion` | 宿主客户端版本（供 `app.update.check` 默认版本与展示） |
| `appUpdateUrl` | 客户端更新检查地址（留空用默认或由 `updateBaseUrl` 推导） |
| `updateBaseUrl` | 自建统一更新基址：推导 `{base}/api/v1/core/check` 与 `{base}/api/v1/desktop/check` |
| `options` | 见下表（全部可选，`{}` 即默认行为；`core.info` 可读、`core.set_options` 可热改） |

### 3.1 `CoreOptions` 全部 42 项（`supportedOptions`）

| 分组 | 参数（默认值 / 范围） |
| --- | --- |
| 媒体 / CENC | `hevcLevelPatch`（`auto`/`always`/`never`，修正上游虚标 HEVC Level 6.2）；`mediaServerEnabled`（true）；`mediaServerBind`（`127.0.0.1:0`）；`mediaMetaTtlSecs`（90，10–600）；`mediaMetaMaxEntries`（16，4–128）；`mediaConnectTimeoutSecs`（10，3–60）；`mediaChunkTimeoutSecs`（25，5–120） |
| 缓存 TTL（秒，0 禁用；范围 0–3600，`channelsCacheTtlSecs` 上限 86400） | `suggestCacheTtlSecs`（120）、`danmakuCacheTtlSecs`（600）、`detailCacheTtlSecs`（600）、`feedCacheTtlSecs`（180）、`channelsCacheTtlSecs`（1800）、`seriesReviewsCacheTtlSecs`（120）、`relatedWorksCacheTtlSecs`（600）、`discoveryCacheTtlSecs`（300）、`celebrityCacheTtlSecs`（600）、`bookDirectoryCacheTtlSecs`（600） |
| 内容策略 | `categoryMaxRounds`（4，1–8，分类串行补页轮数）；`suggestMode`（`fused`/`app`/`web`）；`suggestWebTimeoutMs`（1500，300–10000）；`seriesReviewsMode`（`auto`/`web`/`app`）；`seriesReviewsTimeoutMs`（10000，1000–30000）；`seriesReviewsBaseUrl`（`https://hongguoduanju.com`）；`searchBookstoreTab`（2，0–20）；`searchHotLimit`（20，1–50）；`celebrityPageSize`（20，1–50）；`shareBaseUrl`（`https://novelquickapp.com`）；`msgPageSize`（20，1–50）；`videoTypePreferences`（推荐流透传串，缺省 `"[]"`，支持数组/对象/JSON 字符串） |
| 网络 / DNS | `fastDns`（`auto`/`on`/`off`，环境变量 `LVGUO_FAST_DNS` 可预置）；`fastDnsServers`（自定义上游，默认 223.5.5.5 / 119.29.29.29 / 180.76.76.76，回退 8.8.8.8 / 1.1.1.1）；`httpTimeoutSecs`（30，5–120）；`proxyUrl`（HTTP/SOCKS 代理，空为直连） |
| 弹幕 | `danmakuMaxPages`（40，1–100）；`danmakuMaxItems`（10000，50–50000） |
| 下载 | `downloadDir`（默认系统下载目录/Lvguo）；`downloadConcurrency`（2，1–8）；`downloadThreadsPerTask`（4，1–16）；`downloadTimeoutSecs`（60，10–300） |
| 账号 / 更新 / 设备画像 | `defaultCountryCode`（`+86`）；`updateBaseUrl`；`deviceProfile`（局部覆盖 versionCode/versionName/deviceBrand/deviceManufacturer/deviceType/osVersion/osApi/channel/resolution/dpi/romVersion/ua） |

### 3.2 运行时热改（`core.set_options`）

- 请求直接传 options 字段，或包在 `{"options":{...}}`；返回 `{ok, options, appliedLive, requiresRestart}`。
- 热生效项包括：`hevcLevelPatch`、DNS 模式/服务器、内容缓存与策略（`content.update_options`）、媒体服务 TTL/上限/超时（`update_policy`）、`downloadDir/downloadConcurrency/downloadThreadsPerTask`、以及 `updateBaseUrl / updateMode / customUpdateUrl / appUpdateUrl`（带 SSRF 校验、DISABLED 模式下不静默联网）。
- 调用级覆盖：任意非 `accounts.*`/`logout` Action 可在 `params` 传 `accountId` 临时借用指定账号槽位；`detail/seasons` 支持 `fresh/forceRefresh`；`danmaku` 支持 `forceRefresh`；`suggest` 支持 `mode/limit/forceRefresh`；`category.list` 支持 `maxRounds`；登录轮询/验证支持 `addAccount`。

## 4. Action 全表（99 个名称 = 95 独立能力 + 4 别名）

> 公共约定：任意非 `accounts.*`/`logout` 的 Action 可带 `accountId` 临时指定账号槽位；错误统一返回 `{ok:false,error}`；登录态相关写操作未登录时返回明确错误。

### 4.1 系统 / 配置 / 更新 / 网络（11 个名称）

| Action | 关键参数 | 能力摘要 |
| --- | --- | --- |
| `core.info` | — | 版本、ABI、target、appVersion、mediaBaseUrl、dataDir、capabilities、options、supportedOptions、multiAccount（Web 隔离时脱敏 dataDir/proxy/downloadDir/mediaServerBind/updateBaseUrl） |
| `core.set_options`（别名 `core.options.set`） | options 字段 / `{options:{...}}` 及 `updateMode/customUpdateUrl/appUpdateUrl` | 运行时热改配置与更新渠道，返回 `appliedLive/requiresRestart` |
| `core.update.status` | — | 更新渠道、当前/最新版本、staged 文件状态、lastError 等（隔离时清空路径与 URL） |
| `core.update.check` | `autoDownload`（默认 true） | 拉取清单，校验后可选下载并原子落盘到 `core_hot/` |
| `core.update.channel` | `mode`（default/custom/disabled）、`customUrl` | 切换更新源槽位 |
| `core.update.rollback` | — | 删除待生效热更文件，下次启动回退基线 |
| `app.update.check` | `appVersion`、`url` | 检查宿主安装包更新；支持按 `version/os/arch` 查询；禁用渠道返回 `disabled:true` |
| `app.update.download` | `url`、`assetName` | 下载宿主安装包到 `<dataDir>/updates/<安全文件名>`（`.part` 流式写入，≤512 MiB，<1 KiB 判残缺）；不做哈希/签名校验（宿主负责） |
| `dns.probe` | `host`（默认上游内容域名） | 并发解析 + 多 IPv4 TCP 443 测速排序 |
| `dns.config` | `mode`（auto/on/off）、`clearCache` | 读写 FastDNS 模式与清缓存 |

### 4.2 内容浏览与详情（15 个名称）

| Action | 关键参数 | 能力摘要 |
| --- | --- | --- |
| `home` | `filterIds`、`videoTypePreferences` | 聚合返回 `continue`（登录取云端→失败/游客取本地，最多 12 条）、`channels`（推荐 16；上游 tab 含 36 漫剧 / 39 真人剧时追加）、`forYou/cell/session` |
| `foryou` | `channel`、`offset`、`cell`、`session`、`filterIds`、`videoTypePreferences` | 分页推荐流，返回 `page/next cell/session`；内存缓存受 `feedCacheTtlSecs` 控制 |
| `rank` | `board`（空=热播 `ranklist_hot_play_sc`；推荐 `ranklist_hot_sc`；另有 `ranklist_new_rank_sc`）、`offset`、`session` | 榜单分页 |
| `category.options` | `type`（空=all） | 返回 `types`（仅保留 `all/human/comic_series_rank/ai_playlet`）与当前类型的筛选维度 `boards`（含分组/选项） |
| `category.list` | `type`、`board`、`selected{}`、`offset`、`session`、`maxRounds` | 多维组合筛选列表；按 `categoryMaxRounds` 串行补页并去重 |
| `search` | `q`（≤100 字）、`page` | App 搜索 + 官网公开搜索补充去重；纯首字母/拼音走联想直达剧集，无匹配不回落“猜你喜欢”；**无内容类型过滤参数** |
| `suggest` | `q`、`mode`、`limit`、`forceRefresh` | 返回 `items`（联想词）+ `series`（直达剧卡），fused/app/web 三源策略 |
| `detail` | `id`、`lite`、`fresh/forceRefresh`、`accountId` | 详情 + 全部集 + 演职员 + 分季 + 进度/收藏/预约标记；`serialStatus`（finished/ongoing/upcoming/unknown）、`statusText`、`collectCount`；自动注册创作者 hash id；非 lite 时合并登录态收藏/历史/预约；**加载后后台预热第 1 集 1080p CENC 索引** |
| `seasons` | `id`、`quick`、`fresh/forceRefresh` | 同专辑多季列表 |
| `book.info` | `series`/`id` | 原著资料（书名/作者/封面/简介/标签/阅读量/字数/章节数/评分/完结状态） |
| `related.works` | `id` | 官方同 IP/系列作品扁平列表（含 albumId、seasonIndex、upcoming 等） |
| `creator.works` | `id`/`name`/`kind`/`encryptedId`/`page` | 演员/创作者作品列表；hash 创作者 id 由 core 内部注册表维护 |
| `creator.profile` | `id`/`name`/`kind`/`role`/`avatar`/`encryptedId` | 创作者主页资料 |
| `play` | `vid`、`q`、`fresh`、`prefetch` | 返回 `gears`（definition/codec/宽高/size）、选中的 `definition/width/height`、`mediaUrl`、`localFile`；已下载本地文件直接走本地；`fresh` 清媒体索引缓存；`prefetch=true` 预热 CENC 索引 |
| `share.resolve` | `q`/`url`/`text` | 解析分享口令/短链/网页链接，返回 `bookId/itemId/resolvedUrl` |

### 4.3 互动：评论 / 弹幕 / 扩展能力（42 个名称）

**评论（7）**：`comments`（`id`+`vid` 决定分集评论或整剧剧评；整剧支持 `mode/source` 与 `offset/count`，分集用 `cursor`；自动标记本会话 `isMine`）、`comments.replies`（同上分页/模式，`commentId`+`seriesId`）、`comments.send`（`id,vid,text,images[],emojiScene`）、`comments.reply`（`seriesId,vid,commentId,text,images[],emojiScene`）、`comments.upload`（`data` base64、`name`、`mime`）、`comments.like`（`commentId`/`id`、`liked`/`like`）、`comments.delete`（`commentId`/`id`）。

**弹幕（4 个名称：`danmaku`/`danmaku.list` 同义，`danmaku.send`、`danmaku.like`）**：`danmaku` 参数 `id,vid,startMs,durationMs,count=90,cursor,all,forceRefresh`——未传 cursor 默认 `all:true` 拉取全集合并结果（含 `offsetMs/likes/plusOnes/liked/isMine`）；`all:false` 或传 cursor 单窗分页；`danmaku.send`（`id,vid,text,offsetMs,color,mode`，需登录）；`danmaku.like`（`commentId/id,liked`）。

**搜索发现（5）**：`search.hot`、`search.hot_tags`、`search.cue`（`tab,limit,fresh`）；`search.rank_list`（`fresh`）；`search.users`（`q,page,count`）。

**演员/用户（9）**：`celebrity.list`（`listType=hot|all|creators`、`seriesId`、`offset`、`count`、`fresh`）、`user.profile`、`user.basic_info`、`user.comments`、`user.relations`（`relationType` 2 公开/1 需登录）、`user.follow`（需登录）、`user.works`（红果号作品分页 `cursor/hasMore`）、`user.read_stat`、`user.preferences`。

**详情扩展（6）**：`detail.rank`、`video.recommend_books`、`category.daily_rank`、`book.multi_detail`（最多 30 个 id）、`book.extra`、`book.directory`。

**分享短链（2）**：`share.short_url`（`target/url` 或 `seriesId/id`）、`share.info`（`groupId/seriesId/id`）。

**剧评写（3）**：`reviews.send`（`bookId/id,text,score 1..=10`）、`reviews.like`（`bookId,commentId,like`）、`reviews.delete`（`commentId`）。

**其他（6）**：`ugc.emoticons`（`keyword,offset,count`）、`bookshelf.check`（`bookId/id`）、`bookshelf.topping`、`msg.unread`、`msg.notifications`、`msg.interactions`（`offset,count`）。

> 以上读接口支持 `fresh/forceRefresh` 强刷缓存；写接口均需登录红果账号；均同时有 REST 路由（见 `sdk/API_SPEC.md` 与第 5 节）。

### 4.4 账号、登录与跨端同步（17 个名称）

| Action | 关键参数 | 能力摘要 |
| --- | --- | --- |
| `me` | — | 登录状态、`accountId`、`accountsCount`、`profile`、`daysLeft`；游客返回 `loggedIn:false, accountId:"guest"`；每 6 小时自动心跳 |
| `accounts.list` | — | `activeId` + 账号槽位列表（`id/uid/name/avatar/vip/active/daysLeft/lastUsedAt`） |
| `accounts.switch` | `accountId`（或 `"guest"`） | 免密切换槽位/游客态 |
| `accounts.remove` | `accountId` | 移除槽位（不影响云端）；移除当前账号则回游客 |
| `login.qr.start` | — | 获取二维码 Base64 + 轮询 token |
| `login.qr.poll` | `token`、`addAccount` | 状态 `waiting/scanned/confirmed/expired/canceled`；`addAccount` 新增槽位且同 UID 自动合并去重 |
| `login.phone.send` | `phone`、`sessionId` | 发送验证码；支持 `defaultCountryCode` |
| `login.phone.login` | `sessionId`、`code`、`addAccount` | 短信登录；需二次验证返回 `status:"mfa"` |
| `login.phone.verify` | `sessionId`、`addAccount` | 确认风控上行短信并完成登录 |
| `logout` | — | 仅退出当前活跃槽位回游客，其它槽位保留 |
| `history.list` | `limit`（默认 100） | 登录走云端历史（失败报错），游客走本地库 |
| `history.delete` | `seriesId` | 删除本地 + 云端（登录时） |
| `favorites.list` / `favorite.set` | `seriesId, add` | 云端收藏读写（未登录：list 返回空、set 报错） |
| `reservations.list` / `reservation.set` | `online, seriesId, add` | 云端预约读写（同上） |
| `progress.report` | `seriesId, vid, index, positionMs, title, cover, episodeCount` | 本地先写 + 云端上报（失败返回 `localOnly:true` 不报错） |

### 4.5 多线程离线下载（14 个名称：12 独立 + 2 别名）

| Action | 关键参数 | 能力摘要 |
| --- | --- | --- |
| `download.list` / `download.summary` | — | 任务瘦身列表（含实时速度）/ 活跃任务数 |
| `download.add` | `seriesId, seriesTitle, cover, vid, episodeIndex, episodeTitle, definition`（`quality` 别名） | 添加单集任务；自动选清晰度、按剧建子目录 |
| `download.add_batch` | `items[]`（`AddDownloadRequest` 数组） | 批量添加；非 worker 进程（如独立播放器进程）写入 `download_inbox/*.json` 由主进程消费 |
| `download.action` | `id`、`action`、`removeFile` | 支持 `pause / resume / retry / cancel / delete / pause_all / resume_all / clear_completed` |
| `download.delete_batch` | `ids[]`、`removeFile`（默认 false） | 批量删除任务与可选文件，返回 `deleted/items` |
| `download.settings.get` / `download.settings.set` | `DownloadSettings` | 见第 6 节 |
| `download.local` | `vid` | 查询已完成本地文件路径 |
| `download.open` | `id` | 调用系统文件管理器定位（按平台） |
| `download.merge`（别名 `downloads.merge`） | `seriesId`/`id`、`outputName`、`engine=auto|native|ffmpeg`、`progressToken` | 将≥2 个已完成分集无损合并为 `<剧名>_全集.mp4`（`+faststart`）；Android/iOS 默认纯 Rust native，桌面 auto 优先 ffmpeg、缺失自动降级 native |
| `download.merge.status`（别名 `downloads.merge.status`） | `progressToken` | 合并进度：status/engine/completedEpisodes/totalEpisodes/bytesWritten/totalBytes/percent/outputPath/error |

## 5. HTTP REST 接口与 Web 多用户隔离

### 5.1 REST 路由分组（`core/src/http_server.rs`，完整映射见 `sdk/API_SPEC.md`）

- **无状态/能力**：`/api/ping`、`/healthz`、`/api/capabilities`、`/api/call`、`/api/diagnostics`、`/api/native/play`
- **账号**：`/api/me`、`/api/accounts`、`/api/accounts/switch|remove`、`/api/login/start|poll`、`/api/login/phone/send|login|verify`、`/api/logout`
- **浏览/内容**：`/api/home`、`/api/foryou`、`/api/rank`、`/api/category/options`、`/api/category`、`/api/search`、`/api/suggest`、`/api/detail`、`/api/seasons`、`/api/book/info`、`/api/related/works`、`/api/creator/works|profile`
- **评论/弹幕**：`/api/comments`、`/api/comments/send|reply|upload|replies|like|delete`、`/api/danmaku`、`/api/danmaku/send|like`
- **播放与进度**：`/api/play`、`/api/history`、`/api/history/delete`、`/api/favorites`、`/api/favorite`、`/api/reservations`、`/api/reservation`、`/api/progress`
- **下载**：`/api/download/list|summary|add|add-batch|delete-batch|action|settings|open|merge|merge/status`（含 `/api/downloads/merge*` 别名）
- **分享/发现/用户/剧评/通知**：`/api/share/resolve|short-url|info`、`/api/search/hot|hot-tags|cue|rank-list|users`、`/api/celebrity/list`、`/api/detail/rank`、`/api/video/recommend-books`、`/api/category/daily-rank`、`/api/book/multi-detail|extra|directory`、`/api/user/profile|works|basic-info|comments|relations|follow|read-stat|preferences`、`/api/reviews/send|like|delete`、`/api/ugc/emoticons`、`/api/bookshelf/check|topping`、`/api/msg/unread|notifications|interactions`
- **更新/DNS**：`/api/core/update`、`/api/core/update/check|channel|rollback`、`/api/app/update/check|download`、`/api/dns/probe|config`
- **静态**：`/` → `/pc/index.html`；`/play` → `/pc/play.html`；其余静态资源来自宿主回调或外置目录，SPA 路由回退；`/img` 图片代理；`/media/:vid.mp4` 媒体网关。

### 5.2 Web 多用户会话隔离（仅 `hostKind == "web"` 启用）

- 首次请求下发 `Set-Cookie: lvguo_sid=<加密令牌>; Path=/; Max-Age=31536000; HttpOnly; SameSite=Lax`（反代 `X-Forwarded-Proto: https` 时加 `Secure`）；令牌经 `secret::seal_token` 加密+MAC，伪造/篡改视为新会话。
- 每个 sid 独立 `AccountVault`，数据目录 `<dataDir>/sessions/<sid>/`（权限 0700）；内存缓存最多 128 个会话（超限淘汰最久未活跃）；磁盘每小时清理 >30 天目录，最多保留 2000 个；旧版根目录 `session.json/library.json` 迁移到 `sessions/legacy/`。
- **`/api/call` 403 拦截 Action**：`core.set_options`/`core.options.set`、`core.update.channel|check|rollback`、`app.update.check|download`、全部 `download.*`（含别名）、`dns.probe|config`。
- 对应 REST 路由全部 403（下载、DNS、Core/App 更新、native/play）；`core.info` 脱敏 `dataDir/proxyUrl/downloadDir/mediaServerBind/updateBaseUrl`；`core.update.status` 清空路径与 URL；`/api/diagnostics` 下载统计清零、不探测网络/内存进程信息按隔离分支处理。
- `/media/:vid.mp4` 与 `/api/play` 在隔离模式**不读宿主机已下载文件**；`/img` 图片代理不走隔离判定（有域名白名单）。

## 6. 媒体解密、播放与 CENC

### 6.1 本地流式媒体网关（`media_server.rs`）

- 独立 TCP 监听（默认 `127.0.0.1:0`，可配 `mediaServerBind` / 关闭 `mediaServerEnabled=false`）；`media_url(vid, q)` 生成 `http://<bind>/media/<vid>.mp4?q=<清晰度>`；支持 `lvguo_media_revive()` 在原端口复活；`shutdown` 关闭。
- **选源策略**：`play` 先取 `gears`，`pick_gear` 跳过 ByteVC2 编码，优先精确清晰度（按编码兼容度排序），否则最佳 H.264（short side ≤ 1080），否则最佳兼容档；每个 Gear 带 `main_url / backup_url / backup_urls`，按 CDN 健康度（EWMA TTFB + 连续失败冷却）排序重试。
- **播放路由**：默认 `videotab → single → dynamic → legacy` 四条上游模板（`PlaybackConfig.routes`），均带 v5 签名；`Content::play` 解析清晰度列表。
- **流式解密**：只拉 `moov` 与头部 ≤256 KiB 建立 `CencIndex`（元信息缓存默认 TTL 90s、最多 16 条），后续按 `Range` 向上游边拉边用 AES-128-CTR 按采样偏移原地解密并透传，支持任意 Seek；并发首帧/预热共享 `watch` 合并；带连接/分块超时配置。
- **本地离线优先**：`/media/:vid.mp4` 在未传 `online=1` 且非 Web 隔离时，若下载器存在已完成本地文件则直接磁盘分块 Range 输出（不占内存）；`/api/play` 同样优先返回 `localFile`（除非 `fresh=true`）。
- **预热**：`detail` 加载后自动 `prefetch` 第 1 集 1080p；`play` 传 `prefetch=true` 预热 CENC 索引；`mediaMetaMaxEntries` 可调。
- **HEVC Level 修正**：`hevcLevelPatch`（auto/always/never）在解密流中改写 `hvcC` 与 SPS，修正上游虚标 Level 6.2，兼容 Media3；`CencIndex` 支持 HEVC trailing split。

### 6.2 CENC 与 MP4 模块

- `cenc/spade.rs`：`spade_to_key(spade_b64)` 从加密参数推导 16 字节密钥；`cenc/mp4.rs`：`CencIndex`（建索引、区间 `transform`、HEVC split）、`decrypt_mp4 / decrypt_mp4_with_options`（整文件解密供下载落盘）。
- `mp4_merge.rs`：纯 Rust 无损重封装拼接（无 ffmpeg）：仅 `moov` 入内存（≤64 MiB）、`mdat` 256 KiB 流式拷贝、输出 `+faststart`（ftyp+moov 在前）、支持 >4GB `co64`、合并前校验轨道结构/编码/分辨率/采样率/声道/timescale 一致性、按集进度回调。

## 7. 下载系统

- **数据模型**（`models.rs`）：`DownloadTask`（id/seriesId/seriesTitle/cover/vid/episodeIndex/episodeTitle/definition/totalBytes/downloadedBytes/speedBytesPerSec/chunks[{index,start,end,downloaded}]/status/savePath/partPath/error/createdAt/updatedAt/etag/encrypted/spadeA）；`TaskStatus`：`queued | downloading | paused | completed | failed | canceled`。
- **设置**（`DownloadSettings`，camelCase）：`downloadDir`（默认系统下载目录/`Lvguo`）、`maxConcurrent`（2，normalize 后 1–4）、`threadsPerTask`（4，1–8）、`speedLimitKbps`（0=不限速，全局令牌桶 `limiter.rs`）、`preferredQuality`（`1080p`）、`autoRetryCount`（3，≤10）、`createSeriesSubdir`（true）、`notifyOnComplete`（true）、`autoResumeOnStart`（true）。持久化于 `<dataDir>/download_settings.json`、任务于 `<dataDir>/downloads.json`。
- **下载流程**：`add` 解析源→HTTP Range 多线程分段写到 `.part`→完成后 CENC 解密/重封装写最终文件；支持断点续传（chunks + ETag）、自动重试、按剧子目录、并发调度与全局限速；完成路径可供 `/media` 与 `download.local` 查询。
- **多进程**：`worker_enabled=false` 的进程（例如独立播放器进程）把批量请求原子写入 `<dataDir>/download_inbox/*.json`，由主进程 `ingest_inbox` 消费。
- **整剧合并**：`download.merge` 需要同一 `seriesId` ≥2 个已完成分集；输出 `<剧名>_全集.mp4`（`+faststart`）；`auto` 在 Android/iOS 走 native，桌面优先 `ffmpeg -c copy`、缺 ffmpeg 自动降级 native；`MergeJobStatus` 保留最多 64 条进度记录并支持 `progressToken` 查询；`delete_batch` 可选删文件；`clear_completed` 清完成项。
- **平台打开**：`download.open` 调用系统文件管理器（各平台命令封装）。

## 8. 账号体系、加密与数据

- **多账号槽位**（`accounts.rs`）：索引 `<dataDir>/accounts.json`；根目录旧 `session.json/library.json` 视为 `default` 槽位（零迁移）；新增账号在 `<dataDir>/accounts/<slot_id>/`；`guest` 表示游客；槽位元数据含 `id/uid/name/avatar/vip/active/daysLeft/lastUsedAt`；同一 UID 重复登录自动合并刷新凭据；`logout` 只清当前槽位并回游客；`accounts.remove` 删槽位不影响云端；Web 隔离时每个 sid 拥有独立 vault（见 5.2）。
- **登录**：扫码（`login.qr.start/poll`，二维码来自 `hongguoduanju.com`，状态机 waiting/scanned/confirmed/expired/canceled）；手机号（`defaultCountryCode`、`login.phone.send/login`，需风控二次验证时 `status:"mfa"` → `login.phone.verify` 上报上行短信）；支持 `addAccount` 新增/合并。`me` 每 6 小时自动心跳，返回会员 `daysLeft`。
- **本地记录与云同步**：游客 `history.list` 读本地 `library.json`；登录后读云端历史并 `apply_progress` 合并本地进度；`progress.report` 始终先写本地 `LocalProgressRow`，登录时上报云端（失败返回 `localOnly:true`），有 `flush_dirty_progress` 重试；`history.delete` 本地+云端删除；收藏/预约当前仅云端（未登录 list 空、set 报错）。
- **落盘加密**（`secret.rs`）：AES-256-CTR + HMAC-SHA256，文件前缀 `LVG1:`；每目录随机主密钥 `.lvguo_key`（0600，含 `.bak`）；`session.json`/`session.json.bak`、`library.json` 等密文落盘；旧明文读取后下次写入自动迁移；`seal_token/open_token` 用于 Web 会话 Cookie；校验失败按空处理不崩溃。
- **设备身份**：`DeviceStore` 持久化 `device.json`（设备画像可被 `options.deviceProfile` 局部覆盖）；`UserJar` 持久化 `session.json(.bak)`；登录态/心跳/资料刷新由 `upstream/auth.rs`、`upstream/account.rs` 处理。

## 9. 更新系统

### 9.1 单文件 Core 热更新（`updater.rs`、`sdk/UPDATE_SPEC.md`）

- 渠道三档：`default`（`https://update.pengfei.ink/api/v1/core/check`）、`custom`（任意符合规范的 Manifest URL；`updateBaseUrl` 可推导 `/api/v1/core/check` 与 `/api/v1/desktop/check`）、`disabled`（不发任何更新网络请求）。渠道偏好落盘 `core_channel.json`。
- 检查请求：`GET <url>?target=<target>&version=<current>&abiVersion=1`（15s 超时）；Manifest 支持单一 `artifact` 或 `artifacts{target:...}`，字段 `schema/abiVersion/version/notes/publishedAt/update/artifact{filename,url,sha256,size}`。
- 校验链：`abiVersion == 1`；`update != false` 且版本号严格更新（点分比较）；`url` 必须为合法公网 http(s)（`is_safe_public_http_url`，拒绝回环/内网/链路本地/NAT64 等）；`sha256` 必须 64 位 hex；字节数与 `size` 一致；平台二进制魔数（ELF / PE / Mach-O）；单包 ≤128 MiB；通过后写入 `core_hot/<filename>`（Windows 先写 `.next.<ext>` 由宿主启动时替换）并记录版本。
- 状态字段（`CoreUpdateStatus`）：`mode, customUrl, defaultUrl, effectiveUrl, currentVersion, abiVersion, target, filename, hotPath, stagedExists, stagedVersion, latestVersion, latestNotes, updateAvailable, restartRequired, lastCheckAt, lastError`。
- 宿主侧协议：加载热更库前写 `.attempt` 标记、`lvguo_init` 健康返回后清除；连续两次失败自动删除热更文件回退基线；仅当热更版本严格高于基线才加载；Android 基线版本来自 `assets/core_version.txt`。`core.update.rollback` 可主动删除待生效热更文件。

### 9.2 宿主客户端更新（`app.update.check` / `app.update.download`）

- `check`：`GET <appUpdateUrl>?version=<cur>&os=<windows|macos|linux>&arch=<x86_64|x86|aarch64|armv7>`；解析 `hasUpdate/latestVersion/notes/releaseUrl/downloadUrl/assetName/assetSize`；未给 `appUpdateUrl` 时按自定义更新渠道基址推导或回落默认 `https://update.pengfei.ink/api/v1/desktop/check`；`disabled` 模式直接返回 `disabled:true`。
- `download`：公网 URL 校验；文件名清洗（仅 `[A-Za-z0-9._-]`）；流式写入 `<dataDir>/updates/<name>.part` 后原子改名；上限 512 MiB、<1 KiB 视为不完整；**不做 SHA/签名校验**（需宿主/安装器侧补齐）。
- 更新相关选项：`updateBaseUrl`、`appUpdateUrl`、`updateMode`、`customUpdateUrl` 均可在初始化或 `core.set_options` 中配置；`disabled` 状态下修改自定义地址不会静默切回联网。

## 10. 网络层、签名、缓存与稳定性

- **上游主机**：`CONTENT_HOST=api5-normal-sinfonlinea.fqnovel.com`、`CONTENT_HOST2=api3-normal-sinfonlinea.fqnovel.com`、`APP_HOST=https://api5-normal-sinfonlinea.fqnovel.com`、`SUBSCRIBE_HOST=https://reading.snssdk.com`；编译内置 23 个接口表项（detail、detail_batch、rank、album_videos、book_info、related_works、comments_book、comments_item、danmaku_list、danmaku_action、danmaku_add、comment_list、comment_add、comment_action、comment_del、comment_reply_add、comment_reply_list、search_tab、search_suggest、celebrity_list、celebrity_homepage、celebrity_works 等），含主/备 host 与默认请求模板。
- **签名模块**（`sign/`）：v5 播放/内容签名（`PlaybackSigner`、`gorgon_with_flags`、`helios`、`sm3` 等）、`argus`（x-argus）、`passport`（Passport 请求签名 + 设备注册/登录用）。全部封装在 core，宿主零签名逻辑；`deviceProfile` 影响注册、v5 Query、UA、x-medusa、x-argus。
- **FastDNS**（`fast_dns.rs`）：`auto`（Android/OHOS 默认启用，桌面/iOS 尊重系统 DNS）/`on`/`off`；环境变量 `LVGUO_FAST_DNS` 或 `options.fastDns` 预设；国内并发（223.5.5.5 / 119.29.29.29 / 180.76.76.76）→ 150ms 汇总 → 海外回退（8.8.8.8 / 1.1.1.1）；对最多 8 个 IPv4 做 TCP 443 测速排序，缓存 TTL 60–600s；支持自定义上游；失败回落系统 DNS。
- **HTTP 客户端**：reqwest + rustls-tls；统一超时 `httpTimeoutSecs`（默认 30s）；可选 `proxyUrl`；更新下载走单独的 SSRF 安全客户端（`build_safe_update_http_client`）。
- **缓存**：内存 TTL 缓存覆盖 selector/详情/季/演员/创作者、feed 分页、频道、弹幕、联想、剧评、原著/相关作品、发现类、用户资料、书籍目录等（TTL 均可配，见 3.1）；提供 `forget_detail`、`invalidate_danmaku`、`forget_suggest`、`forget_play` 等主动失效；`fresh/forceRefresh` 单次绕缓存。
- **错误与重试**：上游请求签名重试、主/备 host 回退、CDN 失败冷却；Web/原生共用统一 `{ok:false,error}` 语义。
- **线程模型**：单个多线程 Tokio Runtime；`lowMemory` / Android / `android-tv` 时 worker 2–4、否则 2–8；线程栈 4/8 MiB；阻塞任务（合并、文件）走 `spawn_blocking`。

## 11. 能力协商与宿主契约

`HostCapabilities`（`#[serde(rename_all="camelCase")]`，全部字段 `serde(default)`）：

`desktop`、`download`、`nativePlayer`、`gpuShaders`、`standalonePlayer`、`customTitlebar`、`coreUpdate`、`appVersion`、`coreVersion`、`target`。

- 初始化默认：`coreUpdate=true`，`coreVersion/target` 由 core 填充；`hostKind=="pc"` 额外置 `desktop=true, download=true`；`hostKind=="web"` 置 `isolate_sessions=true`（不自动改 caps，由 `lvguo-web` 传入 caps JSON）。
- `lvguo_start_http(..., caps_json)` 会整体替换能力对象（按 camelCase 反序列化）；`lvguo_register_native_player` 成功后置 `nativePlayer=true`；`capabilities()` 读取时强制刷新 `coreVersion/target`。
- 现有宿主注入示例：`hosts/pc`（desktop/download/nativePlayer=has_mpv/gpuShaders/standalonePlayer/customTitlebar/coreUpdate/appVersion）；`hosts/web`（仅 coreUpdate/appVersion）；TV 壳与 Flutter 壳直接走 JNI/FFI，不消费 caps（除自身诊断）。
- **面向多端方案的缺口**：缺少 `hostKind`、`formFactor`、`inputMode`、`multiWindow`、`pictureInPicture`、`lowMemory` 等字段（方案 P0 计划补充）。

## 12. 数据目录布局（`dataDir`）

```text
<dataDir>/
├─ device.json                # 设备身份/注册画像
├─ session.json(.bak)         # 当前/默认槽位登录 Cookie（加密 LVG1:）
├─ library.json               # 本地历史/进度库（加密 LVG1:）
├─ .lvguo_key(.bak)           # 本地主密钥（0600）
├─ accounts.json              # 多账号槽位索引
├─ accounts/<slot_id>/        # 各账号槽位（同构 session/library）
├─ sessions/<sid>/            # Web 多用户会话目录（隔离模式）
├─ core_hot/                  # 单文件热更 core（+ version.txt / .attempt）
├─ core_channel.json          # 更新渠道偏好
├─ updates/                   # 宿主安装包下载目录
├─ downloads.json             # 下载任务持久化
├─ download_settings.json     # 下载设置
├─ download_inbox/            # 多进程批量下载投递
└─ danmaku/                   # 弹幕本地缓存（按 vid）
```

## 13. 已知边界、不一致与缺口（重设计时注意）

1. **文档漂移**：`sdk/API_SPEC.md` 未收录 `creator.works/profile`、`comments.send/like/delete/reply/upload`、`download.summary`、`app.update.download`、4 个别名及别名路由；`options.videoTypePreferences` 未列入选项表；`core.set_options` 额外接受 `updateMode/customUpdateUrl/appUpdateUrl` 未在 Spec 说明；`lvguo_core.h` 未声明 `lvguo_free_string`；README 称 C-ABI 9 个函数，实际导出 11 个。
2. **能力字段不足**：`HostCapabilities` 无形态/输入/多窗口/PiP/lowMemory 字段；Web 隔离下 `capabilities` 只靠宿主 caps_json 表达。
3. **内容分型现状**：`category.options` 已支持 `all / human / comic_series_rank / ai_playlet` 四类并返回对应筛选 boards；`home.channels` 可含 `16 推荐 / 36 漫剧 / 39 真人剧`；`home/foryou` 支持 `videoTypePreferences` 透传；但 `search` 无类型过滤参数（对应 lvguo-core #71 的“搜索缺类型/分类不全/刷剧三态”多为 UI 未暴露或搜索侧缺口）。
4. **游客能力边界**：历史有本地库；收藏、预约当前仅云端（需登录），游客无本地收藏/预约存储；与“游客一等公民”目标有差距。
5. **下载设置范围不一致**：`DownloadSettings::normalize` 将 `maxConcurrent` 钳到 1–4、`threadsPerTask` 1–8，而 `CoreOptions` 与 `apply_runtime_options` 允许 1–8 / 1–16；实际生效值可能被收紧。
6. **应用更新无完整性校验**：`app.update.download` 只校验 HTTPS 与体积（≤512 MiB / ≥1 KiB），不校验 SHA-256/签名，也不支持断点续传；相比 Core 热更的 SHA-256+魔数+ABI 校验明显更弱。
7. **图片代理未暴露为 Action**：`fetch_image` 只在 HTTP 侧 `/img?u=` 可用，纯 FFI/JNI 宿主需自行下载图片（白名单域名、8 MiB 上限）。
8. **初始化单例语义**：`init_core` 首次成功后再调用直接复用旧实例，新 `dataDir/options` 被忽略；宿主切数据目录需先 `shutdown`。
9. **JNI 默认值**：`nativeInit` 强制 `lowMemory=true` 且默认 `hostKind="android-tv"`；Flutter 端走 dart:ffi 可自定义。
10. **多端未覆盖能力**：无 Wi-Fi-only 下载、磁盘配额、后台下载通知、搜索类型过滤、离线收藏/预约、播放诊断聚合 Action；多端方案需在 Core 或壳层补齐（车机行车安全按确认范围仅做提示文案，不做拦截）。
11. **测试**：`core/tests/extended_api_e2e.rs`、`http_isolation_e2e.rs` 为真实网络/真实 TCP 行为测试，`cargo test --workspace` 可能触发外网请求；CI 需确认网络可用性或标注忽略。

## 14. 对多端重设计的结论

- **现有 Action 已覆盖六端全部核心业务**：首页/推荐/榜单/分类/搜索/详情/季/原著/演员/评论/弹幕/播放/下载/多账号/云同步/更新/诊断均有对应能力；手机/平板/车机/TV/智慧屏/Windows 六端无需重复实现协议或签名。
- **必须补的 Core 改动很小**（见方案 P0）：能力协商 v2 字段（hostKind/formFactor/inputMode/multiWindow/pictureInPicture/lowMemory）、`android-car` 低内存线程策略、可选内容类型过滤参数、下载策略增强（仅 Wi-Fi/配额/断点安装包）、应用更新完整性校验、游客本地收藏/预约（可选）。
- **壳层重点在体验**：分屏/旋转/PiP 状态保活（PlayerSession）、TV/智慧屏指针与方向键双模输入、车机大触控与行车安全、Windows 高 DPI/窗口记忆、统一设计 token 与量化验收（见 `docs/multi-platform-plan.md`）。
- **关键调用建议**：浏览用 `home/foryou/rank/category.*/search/suggest/detail/seasons`；播放用 `play` + `/media/:vid.mp4`（或 `localFile`）；进度用 `progress.report`；离线用 `download.*`；账号用 `login.qr.*`/`login.phone.*` + `accounts.*`；更新用 `core.update.*`/`app.update.*`；诊断用 `/api/diagnostics`。

