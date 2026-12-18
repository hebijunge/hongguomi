# 智慧屏指针 / 遥控事件探测记录（S3.1）

> 目标：在**华为智慧屏 4.3** 实机上抓一次 `MotionEvent` / `KeyEvent` 真实序列，确认灵犀指向遥控（指针）
> 与普通遥控器（方向键）的事件形态，据此定型 `hosts/android-tv/src/ink/pengfei/lvguo/ui/InputRouter.java`
> 的 hover / click / scroll 分支。
>
> 探针实现：`hosts/android-tv/src/ink/pengfei/lvguo/ui/PointerProbe.java`（tag `LvguoPointerProbe`）。
> 默认关闭，不影响正式日志；仅在 `SharedPreferences` 开关 `pointer_probe=true` 时输出。

---

## 0. 状态

- [x] 探针代码已接入（`PlaybackHostActivity` / `RootActivity` / `LoginActivity` 的 `dispatchTouchEvent`、
      `dispatchGenericMotionEvent`、`dispatchKeyEvent`；装饰视图 hover 兜底监听）。
- [x] 文档模板与决策检查表已建立（本文件）。
- [ ] **待真机抓取**：在华为智慧屏 4.3 上完成第 2 节全部操作并填写第 3 节记录。
- [ ] 待真机确认后按第 4 节结论复核 `InputRouter` 的 axis 符号与事件分支（尤其是 `AXIS_VSCROLL/HSCROLL` 方向、
      点击是否表现为 `ACTION_DOWN/UP`、指针点击是否会触发系统“聚焦音效/放大”）。

---

## 1. 开启探针与抓取命令

开启方式（任选其一）：

1. 应用内：`设置 → 关于 → 输入事件探针 → 开启`（立即生效，重启后保留；再点一次关闭）。
2. 调试桥（debuggable 包）：写入 `lvguo` SharedPreferences 的 `pointer_probe=true`。

抓取命令（PC 侧，设备已 `adb connect` 或 USB 调试）：

```bash
adb logcat -c
adb logcat -s LvguoPointerProbe *:S > pointer-probe.log
# 在智慧屏上按第 2 节操作；完成后 Ctrl+C
```

记录行格式（每行一条事件）：

```
<stage> action=<NAME>(masked) source=0x<hex>(<FLAGS>) tool=<FINGER|MOUSE|...> cls=<classification>
  ptrs=<n> x=.. y=.. raw=..,.. axisX=.. axisY=.. vscroll=.. hscroll=.. z=.. buttons=0x.. meta=0x..
  down=<ms> at=<ms>
```

- `stage`：`touch`（`dispatchTouchEvent`）/ `generic`（`dispatchGenericMotionEvent`）/
  `decorHover`（View 层 hover 兜底）/ `key`、`rootKey`、`loginKey`（按键）/ `loginTouch`、`loginGeneric`。
- `source` 同时给出十六进制值与 Source 标志名（`MOUSE`、`TOUCHSCREEN`、`DPAD`、`TOUCHPAD`、`POINTER` 等）。
- `action`：`DOWN/UP/MOVE/CANCEL`、`HOVER_ENTER/HOVER_MOVE/HOVER_EXIT`、`SCROLL`、
  `BTN_PRESS/BTN_RELEASE` 等。
- 坐标：`x/y` 为窗口坐标，`raw` 为屏幕绝对坐标；`axisX/axisY` 为 `MotionEvent.getAxisValue(AXIS_X/Y)`。
- 滚轮：`vscroll` / `hscroll` 为 `AXIS_VSCROLL` / `AXIS_HSCROLL` 原始值（含符号与小数步进）。

---

## 2. 真机操作步骤（按顺序，每步之间可停顿 1 秒）

> 建议先进入首页（默认焦点在内容区），逐项操作并同步在日志旁记下现象（是否高亮、是否滚动、是否点击成功）。

| # | 操作 | 关注点 |
| --- | --- | --- |
| 1 | 静止 2 秒后，把指针**缓慢移动**到首页第 1 张海报卡上并停住 | 是否有 `HOVER_ENTER/HOVER_MOVE`？`source`/`tool`？坐标是绝对还是相对？是否出现 hover 高亮？系统是否显示指针？ |
| 2 | 指针在两张海报卡之间来回移动，再移到空白背景 | `HOVER_EXIT` 是否出现？`AXIS_X/Y` 是否为绝对坐标？ |
| 3 | 指针停在**海报卡**上，单击（按下/抬起） | 点击表现为 `DOWN/UP`(touch) 还是 `BTN_PRESS/RELEASE`(generic) 还是两者都有？`toolType` 是 `MOUSE` 还是 `FINGER`？是否直接打开详情？焦点是否同步到该卡？ |
| 4 | 返回首页后，指针停在**搜索按钮**上单击 → 进入搜索页，点搜索输入框、点九宫格/字母键盘 3 个键、点“搜索” | 输入框/键盘点击是否生效？是否误弹系统 IME？ |
| 5 | 在首页内容区用指针遥控**上下滚轮**（纵向滚页） | `SCROLL` 的 `AXIS_VSCROLL` 数值与符号（滚轮向下滚是 + 还是 -）？页面是否向下滚？ |
| 6 | 指针停在“继续观看”横向行上，滚轮上下（以及如有左右滚轮/横向拨动则左右） | 是否产生 `AXIS_HSCROLL`？`AXIS_VSCROLL` 是否用于行横向滚动？方向是否正确？连续滚动是否加速？ |
| 7 | 指针停在“为你推荐”网格上，滚轮上下到底 | 页面/网格是否滚动？底部自动加载下一页是否触发？ |
| 8 | 进入详情页：指针点击“播放/继续”、剧集格、收藏、简介展开、评论入口 | 各控件点击是否生效并同步焦点？详情页上下滚轮是否滚简介/选集？ |
| 9 | 进入播放页：指针移到画面上 | 是否有 `HOVER_*`？HUD（标题/进度条/按钮）是否被呼出？是否抢焦点？4 秒无操作是否自动隐藏并把焦点还给画面？ |
| 10 | 播放页：指针点击进度条不同位置，按住左右拖动后松手 | 是否产生 `DOWN/MOVE/UP`？是否预览时间并松手 seek？拖动时画面/进度条是否正常？ |
| 11 | 播放页：指针点击播放/暂停、上一集/下一集、选集、倍速、清晰度、弹幕、追剧、更多 | 点击是否生效？`SCROLL` 滚轮在 HUD 显示时是否执行 ±10s？ |
| 12 | 播放页打开选集面板：指针点季标签、分段、集数格；滚轮滚集数网格 | 点击集数是否切集？滚轮是否滚集数网格 / 横向季栏？ |
| 13 | 播放页打开倍速条（quickBar）：指针点某个倍速 chip、滚轮左右 | 点击是否生效？滚轮是否横向滚倍速条？ |
| 14 | 用**普通遥控器方向键**：上下左右、OK、返回、菜单键 | 是否出现 `key`/`rootKey` 日志？`source` 是否为 `DPAD`/`GAMEPAD`？方向键流程是否与 3.3.6 完全一致、无误触 hover？ |
| 15 | 按**返回 / 主页 / 菜单**键（遥控器及系统） | 事件是否到达 `rootKey`/`key`？`KEYCODE_BACK/HOME/MENU` 的实际 keyCode 与来源？是否被系统先消费？ |
| 16 | 退出播放页回到详情/首页，重复一次指针 hover + 点击 | hover 高亮是否清除/恢复？焦点是否回到原卡片？ |
| 17 | 打开任意弹窗（如 设置→关于→软件更新/选择弹窗、退出确认、数字密码框）：指针 hover/点击/滚轮 | 弹窗内是否 hover 高亮？滚轮是否滚选项列表？点击“取消/关闭”后焦点是否回原控件？ |
| 18 | 手机号/扫码登录页：指针点击顶部「暂不登录」、Tab、输入框、发送验证码 | 登录页点击是否全部生效？输入框点击是否正常弹 IME/可输入？ |

> 说明：若智慧屏开启「纯净模式 / 未适配指向」导致事件完全丢失，请记录“无任何日志输出”的现象，
> 并在系统设置中关闭“指向遥控/灵犀指向”再试一次，保留两组对比。

---

## 3. 记录模板（抓取一次完整过程后填写）

### 3.1 设备与环境

| 项目 | 记录 |
| --- | --- |
| 设备型号 / 系统版本 | 例：华为智慧屏 V75 Pro / HarmonyOS 4.3.x（Android 兼容层 API ?） |
| 遥控器类型 | 灵犀指向遥控 / 普通蓝牙遥控 / 手机智慧生活遥控 |
| 指针模式 | 指向开启 / 关闭 |
| App 版本 / Core 版本 | `3.3.6 / core 1.5.0`（或实际） |
| 抓取时间与操作者 | |
| 日志文件 | `pointer-probe.log`（随 issue 附上或摘录第 3.2 节） |

### 3.2 事件样本（从 logcat 原样摘录，每类至少 2 行）

```text
# 1) 指针移动（hover）
<粘贴 LvguoPointerProbe 行>

# 2) 指针单击（按下 / 抬起 / 或 button）
<粘贴>

# 3) 纵向滚轮
<粘贴>

# 4) 横向滚轮 / 横向拨动（如有）
<粘贴>

# 5) 方向键（DPAD_UP/DOWN/LEFT/RIGHT/CENTER）
<粘贴>

# 6) 返回 / 主页 / 菜单键
<粘贴>

# 7) 播放页指针移入 / 点击进度条
<粘贴>
```

### 3.3 观测结论表

| 问题 | 实测结论 | 依据（日志行/操作编号） |
| --- | --- | --- |
| 指针移动的 `source`（`SOURCE_MOUSE`? `SOURCE_TOUCHSCREEN`? `SOURCE_TOUCHPAD`?） | | |
| 指针移动的 `actionMasked`（`HOVER_MOVE`? `MOVE`?） | | |
| `toolType`（`TOOL_TYPE_MOUSE`? `FINGER`?） | | |
| 坐标是绝对（`AXIS_X/Y` 随位置变化）还是相对位移 | | |
| 是否能 hover（有 `HOVER_*` 事件） | | |
| 指针点击的表现：`DOWN/UP`（触摸模拟）还是 `BUTTON_PRESS/RELEASE` | | |
| 点击时 `source` 是否变为 `TOUCHSCREEN`、`toolType` 是否变为 `FINGER` | | |
| 纵向滚轮 axis：`AXIS_VSCROLL` 数值范围、方向符号（向下滚为正/负）、是否有 `AXIS_HSCROLL` | | |
| 横向滚轮/横向拨动：`AXIS_HSCROLL` 数值与方向 | | |
| 播放页指针移入是否产生 hover / 是否只是 touch | | |
| 方向键 / 返回 / 主页 / 菜单键的 keyCode 与 `source` | | |
| 指针点击时系统是否出现“聚焦放大/音效/焦点跳动”副作用 | | |
| 未适配现象（点击无响应 / 滑不动 / 黑屏闪屏等） | | |

---

## 4. 映射决策检查表

根据第 3 节结论逐项打勾，决定 `InputRouter` 的分支；如与当前实现不符，按“对应动作”调整。

### 4.1 hover 分支

- [ ] **结论 A**：指针移动为 `ACTION_HOVER_MOVE`（通常 `SOURCE_MOUSE`/`TOOL_TYPE_MOUSE`，绝对坐标）
      → 走现有 `InputRouter.beforeDispatchGenericMotion` 的 `HOVER_*` 分支，命中测试用 `rawX/rawY` +
      `getLocationOnScreen`，overlay 画 ring；不抢焦点。**（当前实现默认路径）**
- [ ] **结论 B**：指针移动为 `ACTION_MOVE`（触摸模拟，无 `HOVER_*`）
      → `beforeDispatchTouch` 需在 `ACTION_MOVE`（未按下）时也做 hover 高亮；并确认 `ACTION_DOWN/UP` 成对；
      若移动是相对位移（`AXIS_X/Y` 几乎不变、只有 `AXIS_RELATIVE_X/Y` 或 `AXIS_HSCROLL/VSCROLL`），
      则需按 `HOVER` 改为累积相对位移驱动一个虚拟光标。**（当前未实现相对位移虚拟光标，需按实测补）**
- [ ] **结论 C**：指针模式被系统关闭/事件完全丢失 → 记录“无日志”，文档提示用户改用方向键，不强行适配。

### 4.2 click 分支

- [ ] **结论 A**：点击为 `ACTION_DOWN/UP`（即使 `source=SOURCE_MOUSE`、`toolType=MOUSE`）
      → 走现有 `beforeDispatchTouch`：抬手时 `findInteractiveAt` → `requestFocusFromTouch()` 同步焦点；
      可点击控件由系统回调 `OnClickListener`；仅 key 驱动的控件补发 `DPAD_CENTER`。
      需确认：**点击是否被系统同时转换成焦点移动/音效**；若出现“点击一次触发两次”（系统先在 ACTION_DOWN 聚焦
      并触发 focus 切换 + 我们的 click），则把同步焦点提前到 `ACTION_DOWN` 或仅在 `hasFocus()` 为 false 时同步。
- [ ] **结论 B**：点击为 `ACTION_BUTTON_PRESS/BUTTON_RELEASE`（`dispatchGenericMotionEvent`）
      → 需在 `InputRouter.beforeDispatchGenericMotion` 增加 `ACTION_BUTTON_PRESS`（`BUTTON_PRIMARY`）分支：
      用 `rawX/rawY` 找目标 → 同步焦点 → `performClick()`（对 `isClickable()`），
      或对 `!isClickable()` 补发 `DPAD_CENTER`。**（当前仅探测记录，未实现按钮分支，待实测确认后补）**
- [ ] **结论 C**：点击时 `source` 变成 `TOUCHSCREEN` / `toolType=FINGER` → 正常触摸路径，无需额外处理；
      但仍需验证指针点击后 `requestFocusFromTouch()` 是否成功调用 `requestFocus()`（若失败则改用
      `post(target::requestFocus)` 并检查 `isInTouchMode`）。

### 4.3 scroll 分支

- [ ] 记录 `AXIS_VSCROLL` 向下滚的符号：`< 0`（当前 `InputRouter` / `FocusScrollView` / `HScrollRow` 按
      “向下滚 = 负值 → 内容向下滚动” 实现；若实测相反，统一调整三处 `-v` 符号与 `HScrollRow` 的 `-v`）。
- [ ] 记录 `AXIS_HSCROLL` 向右滚的符号：当前按“正值 → 内容向右（scrollX 增大）”实现；若相反，调整
      `InputRouter.scrollContainer` 与 `HScrollRow.onGenericMotionEvent` 中的 `h` 符号。
- [ ] 确认滚轮步进值（`vscroll` 是 ±1 还是 ±0.1/±120）：当前 `SCROLL_STEP_DP = 96dp` × 加速倍率
      （连续 180ms 内 +0.45，上限 3.2×）；若 ±120 则需按比例缩小或改为按像素累积。
- [ ] 确认滚轮事件 `source` 是否为 `SOURCE_MOUSE`，是否出现在 `dispatchGenericMotionEvent`
      （若出现在 `dispatchTouchEvent` 的 `ACTION_SCROLL`，`beforeDispatchTouch` 需补同样分发）。
- [ ] 确认智慧屏指针遥控是否同时发 `AXIS_VSCROLL` 到横向行（HScrollRow 当前把纵向滚轮映射为横向滚动并带加速；
      横向已到头时交给外层纵向 ScrollView）。
- [ ] 播放页滚轮：确认 HUD 隐藏时滚轮呼出 HUD、HUD 显示时滚轮执行 ±10s seek 是否符合预期
      （如需改为音量/清晰度，调整 `PlaybackHostActivity.onPointerScroll`）。

### 4.4 回归检查（Android TV 模拟器 + 智慧屏）

- [ ] 方向键全流程（首页→搜索→详情→选集→播放→暂停/进度/切集→登录/设置）与 3.3.6 一致，无焦点丢失。
- [ ] 指针 + 方向键混用：hover 高亮与焦点视觉一致；方向键后 hover 高亮清除；点击后方向键从该控件继续。
- [ ] 弹窗内 hover/点击/滚轮正常；关闭后焦点回到触发控件；默认焦点非危险项（`TvDialog.confirm` 取消、
      `FavoriteActions` 取消、`LoginPrompt` 暂不登录）。
- [ ] 播放页 4s 空闲隐藏控制条并把焦点还给视频（`scheduleHide` 4000ms）；隐藏后上下键可重新接管。
- [ ] 每页返回恢复最后焦点与滚动位置（`RootActivity.restorePageState` / `mPageScroll`）。
- [ ] 指针使用时不触发系统“聚焦音效/放大”（`InputRouter` hover 不调用 `requestFocus`，仅 overlay 画 ring；
      若点击时系统仍有音效，记录并评估在点击同步焦点时临时静音或改用 View hover 描边）。

---

## 5. 与其他条目相关的实测记录

- **S3.4 安装/更新**：智慧屏 4.3 上 U 盘/文件管理/华为分享安装是否成功；应用内更新能否拉起系统安装器；
  若不能，是否出现「已下载，请手动安装」弹窗并展示 `Android/data/ink.pengfei.lvguo/files/updates/update-*.apk`
  路径（`UpdateManager.showManualInstall` / `UpdateInstaller.manualApkPath`）。记录是否需要退出纯净模式、
  允许未知来源。
- **S3.5 诊断**：`设置 → 关于 → 接口自检 / 播放诊断` 是否能用方向键与指针分别触发；页面展示
  每步 `ok/ms/error`；对应 logcat 标签 `LvguoDiagnostics`。
- **build_apk.py**：本仓库无真机时已完成静态 + 构建验证（`targetSdk 30`，apksigner v1+v2 均开启，
  universal APK 含 arm64-v8a + armeabi-v7a）；真机安装/更新仍需按本节勾选。
