# lvguo-core 上游能力建议 / Issue 提案清单

> 用途：向 `Amor5207/lvguo-core` 提 Issue / PR 的候选能力池。原则：保持 ABI v1 兼容、只增不改、旧宿主默认行为不变、每个能力带可验证验收。
> 依据：`docs/core-capability-map.md`、`docs/hongguo-third-party-survey.md`、本轮多端改造中沉淀的增量。

## 1. 提 Issue 模板（建议沿用仓库现有风格）

```markdown
### 背景 / 使用场景
（哪一端、什么体验痛点，例如：TV 找不到某类型剧 / 游客无法本地收藏）

### 现状
（当前 Action 名称与行为、缺少的参数/字段）

### 建议方案
- 新增/扩展 Action：`xxx`（参数、返回、默认值）
- 兼容性：ABI v1 不变；缺省参数保持旧行为
- 涉及模块：`core/src/...`

### 验收标准
- [ ] 单测：...
- [ ] 宿主验证：...
```

标签建议：`enhancement`、`core`、`api`、`multi-platform`（若有）；涉及具体端加 `tv` / `mobile` / `pc`。

## 2. 本仓已实现并验证，可直接提上游 PR/Issue 的 8 项

| # | 能力 | 建议 API / 行为 | 价值 |
| --- | --- | --- | --- |
| A1 | 能力协商 v2 | `HostCapabilities` 增 `hostKind/formFactor/inputMode/multiWindow/pictureInPicture/lowMemory`（camelCase，serde default）；`android-car` 等 Android 形态走低内存线程档 | 多端宿主声明形态与能力，Web/诊断按端展示 |
| A2 | 诊断与一键自检 Action | `core.diagnostics {probe}`、`core.selfcheck`（local→media→home→search→suggest→play，逐步耗时/错误，8s 超时）；Web 隔离拦截/脱敏 | 原生 TV/Flutter 壳也能自检，不再只有 HTTP 路由 |
| A3 | 搜索内容类型过滤 | `search.contentType`（`short_play/ai_playlet/comic/human` 或上游类型 ID；上游无参数时按结果过滤、无结果回退不过滤）；`/api/search` 同步；文档说明真实行为 | 对应社区 #71：短剧/AI真人/漫剧筛选 |
| A4 | 游客本地收藏 / 预约 | 未登录时 `favorite.set/favorites.list`、`reservation.set/reservations.list` 读写加密 `library.json`（`{version,history,favorites,reservations}`），登录后尝试合并上传，失败保留本地 | 游客一等公民，弱网/不愿登录也能留数据 |
| A5 | 媒体批量预热 | `media.prefetch {items:[{vid,q}]}` + `media.prefetch.status`；`q` 缺省 1080p，去重；查询元信息缓存就绪 | 下一集/下下集预载、起播加速 |
| A6 | 下载策略增强 | `DownloadSettings` 增 `wifiOnly`、`storageQuotaMb`（0 不限，normalize 上限 1,048,576 MB）；排队前与探测体积后二次配额校验，超限返回可读错误不崩溃 | 车机/平板存储保护；Wi-Fi 策略由宿主配合 pause_all |
| A7 | 应用更新完整性与续传 | `app.update.check` 解析可选 `sha256`（64hex）/`signature`；`app.update.download` `.part` + Range 续传、206 Content-Range 校验、sha256 校验失败删临时包保留旧包；新增 `app.update.status` 持久化 | 对应社区更新丢包/假包痛点 |
| A8 | 错误分级与冷却 | `play`/`search` 失败返回结构化 `errorCode/retryAfterMs`（空响应/限流/签名失败）；`play` 同 `vid` 短冷却成功后清除 | 抑制重试风暴，对应 openhongguo/N3urda #119 限流经验 |

## 3. 调研发现的缺口建议新增（上游尚未覆盖，可按优先级提 Issue）

| # | 能力 | 问题 / 动机 | 建议设计 | 优先级 |
| --- | --- | --- | --- | --- |
| B1 | 下载事件流 / 后台完成通知 | 现在只能轮询 `download.list`，TV/车机后台下载没有推送，完成通知缺数据 | 新增 `download.events`（HTTP SSE / 可选轮询游标 `download.progress`）或 `download.watch` 轮询游标返回增量任务状态 | 高 |
| B2 | 缓存管理与离线模式 | 图片/弹幕/媒体索引/TTL 缓存无法统计与清理；离线场景仍会打上游 | 新增 `cache.stats`、`cache.clear {scope}`；`core.set_offline_mode {enabled}`（仅用本地已下载/本地库，上游请求直接返回本地错误码） | 高 |
| B3 | 播放路由自检与多路径健康统计 | 社区高频 `VIDEO_MODEL_EMPTY`、签名失败、部分机型/剧不播，无法定位是哪条路由/域名 | `core.diagnostics` 增加 `routes` 各上游路径成功/耗时/最近错误；`core.selfcheck` 支持 `deep` 逐路由试播；`play` 返回实际命中路由与失败原因 | 高 |
| B4 | 设备档案与限流退避 | 匿名设备限流、播放模型只返回一次（openhongguo/N3urda #119） | 设备档案持久化已有基础上增加：错误分类 `rateLimited`、自动退避/轮换策略可配（`options.deviceRotation: off/auto`）、`core.info` 展示注册/限流状态；不改变默认行为 | 高 |
| B5 | 多端播放进度与跨端续播增强 | 同账号多端进度冲突、端标识缺失、离线队列 | `progress.report` 支持 `deviceId/clientSessionId`、批量离线进度数组；`history.merge` 支持指定合并策略（latest/highest）；`detail` 返回每端最近进度（可选） | 中高 |
| B6 | 结构化错误码 + 可本地化文案 key | 错误字符串中文硬编码，宿主无法做英文/多语言与差异化提示 | 统一返回 `{ok:false, code:"RATE_LIMITED", message, retryAfterMs, params}`；保留旧 `error` 字段兼容 | 中高 |
| B7 | 媒体/解码辅助信息 | 车机不支持 HEVC、ByteVC2 被跳过但前端不知道原因、清晰度上限不透明 | `play` 返回 `recommendedDefinition`、`fallbackDefinition`、每档 `compatible`（基于 ByteVC2/HEVC 过滤）；`detail` 可回传推荐首播档 | 中高 |
| B8 | 图片代理 Action 化 + 本地封面缓存 | 原生壳无法复用 `/img?u=` 白名单代理与缓存 | 新增 `core.fetch_image {url}`（返回 base64/临时文件路径）及封面磁盘缓存/清理；与现有域名白名单、8 MiB 上限一致 | 中 |
| B9 | 生命周期与状态查询 | `lvguo_media_revive` 只是 C-ABI 导出，JNI/NAPI 未直接暴露；`init_core` 重复调用会忽略新配置；媒体端口健康不可查 | 新增 `core.lifecycle {action: media_revive|shutdown|status}`；`core.info` 增加 `mediaServer: {running, addr, bound}`；明确/支持安全 re-init（或新增 `core.reset`） | 中 |
| B10 | SDK 官方 Flutter FFI 封装 | lvguo-mobile 里的 `dart:ffi` 多 isolate 池实现可复用，但未作为 SDK 发布 | 在 `sdk/flutter/` 提供官方 FFI 包（init/call/热更加载/.attempt 回退/媒体 revive），与 `sdk/android|ios|harmony` 对齐 | 中 |
| B11 | 推荐流负反馈与内容过滤 | 社区提到剧不全/推荐不准；目前只能正向透传偏好 | 新增 `foryou.feedback`（不感兴趣/屏蔽作者/屏蔽剧，若上游支持）、`foryou.reset`；`videoTypePreferences` 提供枚举常量与校验接口 | 中 |
| B12 | DNS / 网络增强 | FastDNS 只探测 IPv4；无 DoH；代理热改语义不清晰 | 增加 IPv6(AAAA) 节点测速可选、DoH 可选、`proxyUrl` 明确是否热生效（或统一 requiresRestart）；`core.info` 暴露代理/DNS 生效状态 | 中低 |
| B13 | 测试与开发体验 | `cargo test --workspace` 默认触发真实外网 e2e；无 mock fixture | 将 `extended_api_e2e` 标记 `#[ignore]` 或环境变量 gate；提供 `core --mock-fixtures` 供 UI 开发；Action schema 导出（JSON）生成 API_SPEC | 中 |
| B14 | 运营配置 / 多端 UI 辅助 | 三壳 UI 各自维护首页主题、弹幕默认、频道顺序 | 新增 `app.config`（可由更新服务下发）：首页频道排序、短剧/AI真人/漫剧默认筛选项、弹幕默认参数；客户端能力不足时自动隐藏 | 中低 |
| B15 | 弹幕/评论增强 | 第三方写评论“仅自己可见”、离线发送失败无重试队列、弹幕窗口增量可再优化 | `danmaku.send` 本地待发队列/重试（或返回明确限制码）；`comments` 返回 `visibility` 字段说明；`danmaku` 支持按窗口游标订阅/增量拉取 | 中低 |
| B16 | 数据导出 / 迁移 | 换机/重装/多端迁移本地历史与离线片单困难 | `library.export` / `library.import`（加密备份，不带 Cookie 或可选带登录态）；`accounts.export` 需谨慎（敏感凭据） | 低中 |
| B17 | 低内存分级与资源控制 | `lowMemory` 只有布尔；TV/车机/低端平板需要更细分 | `options.memoryProfile: normal/low/ultra`，可配 `workerThreads`、`mediaMetaMaxEntries`（已有）、并发预载上限 | 低中 |

## 4. 可直接复制的 3 个 Issue 草案

### Issue 1：search 支持按内容类型（短剧 / AI真人 / 漫剧）过滤

**标题**：`feat(core): search 支持 contentType 筛选与统一类型枚举`

目前 `home.channels` 可返回 36 漫剧 / 39 真人剧，`category.options` 有 `all/human/comic_series_rank/ai_playlet`，`foryou` 支持 `videoTypePreferences`，但 `search` 只有 `q/page`，三端 UI 无法做类型筛选（关联 #71）。建议 `search` 增加可选 `contentType`（`short_play / ai_playlet / comic / human` 或上游 ID），上游支持则透传，否则按结果元数据过滤且无结果回退不过滤；同时导出统一枚举与 `/api/search` 参数说明。验收：`contentType=comic` 仅返回漫剧类结果；不传时行为与现在一致。

### Issue 2：新增 `core.diagnostics` / `core.selfcheck` 并复用 `/api/diagnostics`

**标题**：`feat(core): 为 JNI/FFI 宿主提供统一诊断与一键自检 Action`

现在只有 HTTP `/api/diagnostics`；Android TV（JNI）与 Flutter（FFI）壳无法复用，设置页无法做“接口自检/播放诊断”。建议新增 `core.diagnostics {probe}`（含 core/target/hostKind、媒体端口、DNS、设备注册、更新连通性；Web 隔离脱敏）与 `core.selfcheck`（local→media→home→search→suggest→play，逐步 ok/ms/error，单步 8s 超时）；`/api/diagnostics` 内部复用同一实现；`/api/call` 在 Web 隔离下拦截 `core.selfcheck`。验收：FFI 可直接调用并拿到结构化步骤结果。

### Issue 3：游客本地收藏 / 预约与登录合并

**标题**：`feat(core): 未登录时 favorite/reservation 降级到加密本地库并在登录后合并上传`

当前游客只有本地历史（`library.json`），`favorites.list` 返回空、`favorite.set` 报错、预约同样要求登录；与“免强制登录、游客一等公民”的定位不一致。建议 `library.json` 扩展 `favorites/reservations`（保持 `LVG1:` 加密与旧格式兼容），未登录时这些 Action 读写本地；登录后读取云端并尝试把本地条目合并上传，失败保留本地并返回 `local/pendingLocal` 标记；`logout` 保持现有清理语义。验收：游客收藏/预约增删查可用；登录后合并展示且不丢数据。

### 备选 Issue 4：应用更新完整性与断点续传

**标题**：`feat(core): app.update 增加 sha256/签名校验、Range 续传与 app.update.status`

`app.update.download` 目前只校验 URL/体积，不支持续传/摘要校验；社区多次出现下载中断重下、假包/签名不一致。建议 `check` 解析可选 `sha256/signature`，`download` 支持 `.part` + Range 续传并在完成后校验 sha256（失败删临时包保留旧包），新增 `app.update.status` 持久化进度；`signature` 校验可由宿主或 core 提供可选公钥校验。验收：篡改 sha 被拒；断网后能续传；旧包不被破坏。

## 5. 提 Issue/PR 的注意事项

- 保持 **ABI v1 与旧 Action 默认行为不变**；新增字段一律 `#[serde(default)]`；新 Action 只增不改。
- 每项附单测 + 宿主验证步骤；涉及 Web 隔离要同步 `/api/call` 禁止列表与 `/api/diagnostics` 脱敏。
- 本轮本仓实现可直接作为参考实现（`core/src/diagnostics.rs`、`models.rs`、`runtime.rs`、`updater.rs`、`downloader.rs`、`upstream/content.rs`、`upstream/account.rs`、`media_server.rs`），提上游前建议按上游最新 main 重新 rebase，并遵循 GPL-3.0 署名。
- 调研类（匿名限流、评论可见性、ByteVC2/HEVC 兼容）建议在 Issue 中贴清现象、机型/版本与最小复现，不要只给结论。

## 6. 第二批：便利性能力建议（方便我们自己用 / 多端开发）

### 6.1 给多端开发与接入省事

| # | 能力 | 为什么方便 | 建议设计 |
| --- | --- | --- | --- |
| C1 | `core.batch` 批量 Action | 详情页一次要调 `detail`+`seasons`+`play`+`comments`，三端各自拼装多次 FFI/HTTP 往返；冷启动慢 | 请求 `{calls:[{id,action,params}]}`；并发/顺序执行返回 `{results:{id:{ok,data|error}}}`；单项失败不影响其它；保留旧单调用 |
| C2 | `core.actions` 自描述（Action schema） | API_SPEC 已经落后于代码（`creator.*`、`comments.send` 等未写）；三端与 AI 生成客户端容易写错参数 | 新增 `core.actions` 或随二进制内嵌 JSON schema，列出每个 Action 参数/返回/默认值/是否需登录/Web 隔离规则；SDK 可据此生成 TS/Dart/Kotlin 类型 |
| C3 | 官方 `sdk/flutter` FFI 包 | `apps/mobile` 里已有 4 Isolate 池 + 热更加载 + `.attempt` 回退 + `reviveMedia` 的成熟实现，但第三方接入需重写 | 抽成 `sdk/flutter/` 包：`init/getDeviceContext/call/callAsync/startHttp/revive/hot-core load`，与 `sdk/android|ios|harmony` 对齐，可在 pub 或 git 依赖 |
| C4 | `play` 一步续播 / 按剧集播放 | 车机“一键继续第 N 集”、TV 首页直达都要客户端先 `detail`+`history`+`play` 三步；车机尤其绕 | `play {seriesId, resume:true}` 或 `{seriesId, episodeIndex}`：core 内部查历史/选集/清晰度，直接返回 `vid/definition/mediaUrl/positionMs/index/episodes`；`vid` 老用法不变 |
| C5 | `detail` 轻量首屏 `lite` 增强 | TV/低端车机首屏详情+超多集数据大、解析慢；目前 `lite` 仅少拉收藏进度 | `detail {lite:true, episodeRange:[0,20]}` 或返回 `episodeTotal` + 分页选集接口；首屏只下发必要字段，其余按需拉 |
| C6 | 数据备份/迁移 `data.export` / `data.import` | 换机、重装、TV↔手机迁移只能重登重收藏；家庭多设备难同步 | 导出加密 zip（`library.json` 历史/收藏/预约、下载清单、设置，可选是否含登录态）；`import` 校验后合并；可与 `core.diagnostics` 脱敏规则一致 |
| C7 | `core.warmup` 启动预热 | 冷启时首页/选择器/设备注册/DNS 已可并行的东西串行等待，首屏慢 | `core.warmup {scope:["selector","feed","dns","device"]}` 立即返回，后台预热并返回完成事件/状态；`core.selfcheck` 可复用 |
| C8 | 可配上游覆盖 `options.apiOverrides` | 自建反代、测试环境、镜像站/网络排障只能改源码重编 | `options.apiOverrides`（host 镜像、超时、自定义播放路由表），默认空即现状；`core.info` 展示生效路由来源；也可做灰度新接口 A/B |
| C9 | 调试日志环 `core.debug.logs` | 用户反馈“播不了”只能靠猜；TV/车机没法 adb | `options.debugLog: true` 开启环形日志（最近 N 条：Action 名、耗时、路由、错误码，脱敏 Cookie/Token）；`core.logs.tail {lines}` 导出，配合自检一起发给开发者 |

### 6.2 给日常使用省事（用户可感知）

| # | 能力 | 为什么方便 | 建议设计 |
| --- | --- | --- | --- |
| C10 | “继续观看/未看完”筛选 | 历史列表混着看完没看完；TV 首页、车机首页只想展示没看完的 | `history.list {filter:"unfinished"}`（5%–95% 进度、按最近更新、排除完结已看完）；`home.continue` 支持 `limit/preferUnfinished`；结果带 `episodeCount/isFinished` |
| C11 | 自建片单 / 稍后看 `playlist.*` | 现有只有收藏/预约/历史，没有“稍后看/周末片单/给家人看的”分类 | 本地加密片单（增删改查/加剧/排序/封面取首剧），可选登录后同步；三端共用，导出随 `data.export` |
| C12 | `download.ensure` 智能续追 + 看后清理 | 追剧要手动选集下载；看过的离线集占空间还得手动清 | `download.ensure {seriesId, fromEpisodeIndex?, quality?}`：自动跳过已下载、只补未缓存集，按优先级入队；`download.cleanup_watched`（或设置项 `autoDeleteWatched`）自动清理已看完且已过期的离线文件 |
| C13 | 弹幕精简/抽稀输出 | TV/车机/低端平板一次 1 万条弹幕解析渲染压力大；核心已有“合并全集”，但格式还是全量对象 | `danmaku {format:"compact", maxItems, minLikes}`：返回紧凑数组或更少字段（时间/文本/颜色/模式/点赞），按点赞阈值抽稀；UI 叠加自己的密度控制 |
| C14 | 图片缩略图/尺寸变体 | 列表页全尺寸封面浪费流量与内存；低端车机解码大图卡顿 | `/img?u=&w=&q=` 或 `core.fetch_image {url,width,height}`：按需缩放缓存（WebP/JPEG），并暴露封面磁盘缓存统计/清理（与 B8 合并） |
| C15 | 网络自适应清晰度 `play {autoQuality:true}` | 用户不知道选哪档；车机移动网络下 1080p 卡顿 | 基于最近播放/下载吞吐与失败率返回推荐档位 `recommendedDefinition`（不持久化也可）；或 `core.network.estimate` 查询当前估算带宽 |
| C16 | `dataSaver` 省流模式 | 车机热点/流量卡时希望自动降清晰度、暂停下载、图片降质、减少预载 | `options.dataSaver`（或 Action 切换）：默认 720p、暂停非 Wi-Fi 下载、图片取缩略图、限制预载；`core.info` 透出；与 `wifiOnly` 配合 |
| C17 | 本地搜索历史与快捷搜索 | TV/车机打字慢，每次都要重新输；热搜是全网不是个人 | `search.history.list/add/delete/clear`（本地加密，含 typo 修正/去重）；`search.quick` 返回合并“个人历史+热词+追剧直达”一屏列表，方便遥控器直接选 |
| C18 | 运营配置 `app.config` | 首页频道顺序、短剧/AI真人/漫剧默认项、弹幕默认参数、主题默认值每端硬编码 | 由更新服务/custom 地址下发可选 JSON 配置（带缓存与失败回退默认），三端共享；不影响离线（`disabled` 忽略） |

> 优先级建议：C1/C2/C3/C4/C9 对我们多端开发和排障收益最大；C10/C11/C12/C13/C17 对用户日常使用收益最大。需要的话我可以按这个顺序挑一批继续提到上游。

## 7. 第三批：新方向与多端协同（尚未提 Issue）

| # | 能力 | 动机 / 场景 | 建议设计（要点） |
| --- | --- | --- | --- |
| D1 | 收藏/追更更新检测与追剧日历 | TV 首页想要“收藏有更新”货架；用户不知道追的剧何时更新 | `updates.check {limit?}` 批量/限流检查收藏+未看完剧的 `serialStatus`/新集/新季，缓存结果（TTL 如 30–60 分钟），返回 `[{seriesId, title, cover, reason: "new_episode"|"new_season"|"upcoming", index?, total?, updatedAt}]`；`upcoming.list` 聚合预约/待上线日期成追剧日历 |
| D2 | 播放接续 / 投屏码 `handoff` | 手机→TV 同秒续播、TV→车机接回；不登录也要能接 | `handoff.create {seriesId, vid?, index?, positionMs?, ttlSecs?}` 返回一次性 code/深链/二维码 payload（可签名、过期时间）；扩展 `share.resolve` 解析该 code 返回 `{seriesId, index, positionMs}`；配合 `play.series` 直接同秒播 |
| D3 | 下载前体积预估 | 用户不知道缓存整剧要多少空间/流量；车机存储紧张 | `download.estimate {items? | seriesId?, quality?, episodes?}` 基于 `Gear.size`（已存在）返回每集大小、总大小、预计剩余空间、超配额提示；不创建任务；与 #78/#89 配合 |
| D4 | 内容/弹幕/评论屏蔽词 | 社区多次建议弹幕屏蔽词（历史 #16）；各端各自实现无法同步 | 本地加密 `shield.list/add/remove/clear`（关键词/正则可选、剧名/作者屏蔽）；`danmaku`/`comments`/`search` 结果统一过滤并支持 `applyShield:false` 关闭；屏蔽词跨端共享、随 `data.export` 备份 |
| D5 | 本地观看统计 | “我的”页缺少观影周报/热力图；上游 `user.read_stat` 只覆盖登录且粒度不够 | `stats.watch {range: "7d"|"30d"|"all", timezone?}` 从本地进度/历史快照聚合：观看时长、完播集数、追剧数、每日分布、Top 剧；纯本地、游客可用 |
| D6 | 跨端偏好同步 `prefs.*` | 倍速/清晰度上限/弹幕参数/主题/跳过片头尾等设置各端各存一份（Web 存 cookie、Flutter 存 prefs） | `prefs.get/set/list` 命名空间键值（本地加密 + 随 `data.export`；可选账号云端存储若上游支持）；三端共享同一套播放/弹幕偏好，换端无感 |
| D7 | 统一事件流 `core.events` | download 进度、core_hot 暂存、登录态变化、后台任务完成全靠轮询；#78 只覆盖下载 | `core.events {sinceSeq, timeoutMs?}` 长轮询或 `GET /api/events` SSE 推送统一事件 `{seq, type, payload}`（`download.updated / core_update.staged / login.changed / update.available / task.done`）；环形缓冲 + 游标，Web 隔离按会话过滤 |
| D8 | 受限会话 / 遥控令牌 `remote.token` | TV 局域网手机遥控、扫码页面、投屏端各自实现鉴权，权限与过期不统一 | `remote.token.create {scopes:["search","play","control"], ttlSecs}` 返回短时 token；`remote.token.verify/revoke`；本地 HTTP `/api/call` 支持该 token 仅允许授权的只读/控制 Action，带频率限制；TV 壳 companion 页面直接复用 |
| D9 | 运行指标导出 `core.metrics` | Web/PC 长时间运行时无法监控缓存命中、Action 延迟、媒体网关错误、下载失败率；diagnostics 只是快照 | `core.metrics {format:"json"}`（可选 Prometheus 文本）返回计数器/直方图：Action 计数与 P50/P95 延迟、缓存命中/大小、`/media` 字节/错误/重试、下载速度/失败；内存固定容量、默认关闭或轻量 |
| D10 | 定时/条件下载任务 `download.schedule` | 车机/平板想“夜间 Wi-Fi 自动缓存/追更”，避免白天占带宽 | `download.schedule.set {window: "01:00-07:00", wifiOnly: true, seriesIds?: [...], maxSpeedKbps?}` / `get` / `clear`；Core 调度器在窗口内自动执行 `download.ensure` 类补集，窗口外暂停；与 #78/#89 配合 |
| D11 | 外部内容源适配器（RFC 方向） | 主源不可用/缺剧时社区项目常接多源（西饭/河马等），但各端重复做源适配；`apiOverrides` 只能覆盖同一协议 | 设计可选插件接口（宿主注册 resolver：搜索/详情/取流），核心统一在 `home/search/detail/play` 中按优先级聚合、标注 `source`；保持默认仅官方源。**需先讨论合规与接口边界，仅作为长期 RFC** |

> 优先级建议：D1（收藏有更新/追剧日历）、D2（自动接续 handoff）、D4（屏蔽词）用户感知最强；D3/D6/D7/D8 对多端落地最省事；D9/D10/D11 视运营与长期规划选择。
