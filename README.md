# 额度条 · QuotaBar

极致精简的 macOS 原生状态栏额度查询应用：纯 AppKit、无第三方依赖、无后台服务、无 Dock 图标。默认面板内容区 **352 × 282 pt**（v1.1 为 300 × 205）；可在设置中开关供应商、切换 Codex 样式，配置 DeepSeek 总额度与状态栏模式（数值 / 彩色圆环 / 纯白圆环 / 仅图标）。

<img src="Resources/AppIcon-1024.png" width="128" alt="额度条应用图标">

应用图标：深蓝圆角底上的三层同心圆环，蓝 / 粉 / 青对应 DeepSeek / MiniMax / Sub2API；`AppIcon.icns` 已随构建放入应用包。

![额度条弹窗（浅色）](docs/previews/popover-light.png)

![额度条弹窗（深色）](docs/previews/popover-dark.png)

低额度与错误态：[浅色](docs/previews/popover-low-light.png)、[深色](docs/previews/popover-low-dark.png)；空配置态：[浅色](docs/previews/popover-empty-light.png)、[深色](docs/previews/popover-empty-dark.png)。

## 新版面板：卡片化重做

数据元素与旧版一致（三块平台数据、刷新/设置、平台名、主数值、`周剩余`、`… 后重置`、`… 张重置卡`、条件出现的错误提示），改变的是表面、层级和排版：

- **平台标识**：每块左侧有 32pt 的白色圆角徽标，里面是平台的官方 logo（矢量 SVG，AppKit 直接绘制），外圈用品牌色描边。
- **主题色**：每块的渐变底色、logo 后面的光晕、logo 徽标左下角露出的一角水印、额度条、`周剩余` / 币种等小字、时钟和钱包图标、重置卡数量文字都用该平台的品牌色（DeepSeek 蓝、MiniMax 玫红、Sub2API 青）。深浅色各有一套取值，集中在 `Theme.Palette`。
- **卡片表面**：三块数据层从 `NSGlassEffectView` 改为自绘的 `CardView`——品牌色纵向渐变、1pt 高光描边、14pt 连续圆角；面板本身仍是系统 `NSPopover` 的 Liquid Glass 材质。
- **额度条**：三张卡片底边各有一条 3pt 满宽进度条，填充长度表示**已使用量**：MiniMax 与 Sub2API 为 `100% − 周剩余%`，DeepSeek 为 `1 − 主余额 ÷ 总额度`；已使用 ≥ 80%（剩余 ≤ 20%）时换成警示色。上方文字仍显示周剩余 / 余额，悬停卡片时 tooltip 会写明“底部进度条表示已使用 x%”。
- **顶部标题栏**：左侧是状态灯（全部成功为绿、有失败为橙、查询中为灰）、标题“额度条”和更新时间，右侧是刷新、设置两个 26pt 圆形按钮。
- **两行网格**：logo 右侧左列是平台名和副行（DeepSeek 为“账户余额”，其余为重置时间）；右列是主数值，币种 / “周剩余”单位放到数值正下方并统一靠右。重置时间显示为相对倒计时（如 `6 天 14 小时后重置`）；Sub2API 在后面追加一个可点击的 `- N 张重置卡`，不再占用标题旁的位置；DeepSeek 不再显示次级 USD 余额。logo 与文字块垂直居中在同一条水平线上。
- **字体层级**：主数值用圆体等宽数字 22pt，平台名 13.5pt semibold，副行和说明文字 11pt，单位和“周剩余”10pt。面板宽度为 352pt（v1.1 为 300pt），保证放大后的平台名、相对重置时间和行内重置卡数量都能排下。
- **留白**：按 macOS 的 8pt 节奏放宽——面板外边距 14pt、卡片间距 10pt、卡片内边距上下 10pt / 左右 14pt，logo 与文字间距 12pt；顶部圆形按钮 28pt、文字胶囊高 24pt。设置窗口外边距 28pt / 24pt，卡片内边距 16pt / 18pt，分组间距 12–18pt。

面板因此从 300 × 205 变为 **352 × 282 pt**（空配置态 352 × 252；低额度带错误态 352 × 300）。

### 显示开关、DeepSeek 总额度与状态栏模式

- **供应商显示开关**：设置页按供应商分组，每张卡片右上角的“显示”开关决定它是否出现。关闭后保留该供应商的密钥与地址配置，但不再发起请求，也不会出现在面板或状态栏；状态灯、更新时间与状态栏摘要只统计显示的供应商。全部关闭时，面板显示“没有显示的供应商”，状态栏只保留图标。
- **DeepSeek 总额度与进度条**：设置页的 DeepSeek 卡片新增“总额度”输入，默认 `100`，必须是大于 0 的数字，按主余额币种计。DeepSeek 卡片底部进度条填充比例 = `1 − 主余额 ÷ 总额度`（已使用量，截到 0–100%），已使用 ≥ 80% 时变警示色；状态栏内圈圆环仍按主余额 ÷ 总额度（剩余量）绘制。
- **Sub2API 的 Codex 样式**：Sub2API 转发的其实是 Codex 时，打开卡片内的“Codex 样式”开关，标题从 Sub2API 改为 OpenAI，logo 从 Sub2API 换成 Codex 的云朵 `>_` 标识，渐变底色、光晕、额度条和小字主题色也从青色换成 Codex 的薰衣草蓝；关闭开关后恢复原样。
- **状态栏显示模式**：设置页提供“数值 / 彩色圆环 / 纯白圆环 / 仅图标”四段选择。“数值”显示 `¥17.95 · 92% · 27%` 摘要（只包含已打开的供应商）；“彩色圆环”在菜单栏绘制三层同心圆环，由内到外依次是 DeepSeek、MiniMax、Sub2API 的剩余占比，沿用各供应商主题色（Codex 样式时外圈用 Codex 主题色；隐藏的供应商与对应的圆环一起省略，未取得数据时只显示轨道）；“纯白圆环”保持相同的三层数据与轨道，仅把全部描边统一为固定白色（`NSColor.white`，轨道 24% 不透明；适合深色菜单栏）；“仅图标”只保留柱状图。左键打开面板、右键菜单在所有模式下不变。
- **设置页重排**：按供应商分组的卡片（640 × 900 pt），包含每家的凭据、显示开关、DeepSeek 总额度与 Sub2API 的服务设置；屏幕可用高度不足时在窗口内滚动。状态栏模式用分段控件选择。预览：[浅色](docs/previews/settings-light.png)、[深色](docs/previews/settings-dark.png)。
- **新增预览**：Codex 样式 [浅色](docs/previews/popover-codex-light.png)、[深色](docs/previews/popover-codex-dark.png)；隐藏 MiniMax 后的精简面板 [浅色](docs/previews/popover-filtered-light.png)、[深色](docs/previews/popover-filtered-dark.png)；同心圆环放大示意 [浅色](docs/previews/status-rings-light.png)、[深色](docs/previews/status-rings-dark.png)；新增的[纯白圆环放大示意](docs/previews/status-rings-white-dark.png)。

### 标识来源与商标

四个 logo（含可选的 Codex 标识）的来源和适配方式见 [Resources/ATTRIBUTION.md](Resources/ATTRIBUTION.md)。它们是各自权利人的商标，这里只用来指明数据来自哪个平台或样式；公开发布或分发前请先确认各家的商标使用条款。

## v1.1：极简 + 液态玻璃

> 历史记录：以下描述 v1.1 的状态。玻璃数据层和玻璃按钮已被上面的卡片化重做替换。

- 内容区从 **360 × 543** 缩到 **300 × 205 pt**，高度减少约 62%。
- 字体整体缩小：主余额/周剩余 29 → 18.5 pt，平台名 14 → 11.5 pt，重置时间 11 → 9.2 pt，辅助币种 11 → 9.1 pt。
- 可见 UI 从 **29 个标签 + 4 个按钮** 降到 **13 个标签 + 3 个按钮**（空配置态：7 个标签 + 3 个按钮）。
- 原生玻璃：三块数据层是 `NSGlassEffectView`（带极轻品牌色 tint），刷新、设置、查询重置卡也是玻璃控件（`GlassButton: NSGlassEffectView`）；共 **6 个液态玻璃表面**，使用 `.regular` 与 macOS 27 的交互式玻璃反馈；面板本身继续使用系统 `NSPopover` 的 Liquid Glass 材质。
- 最低系统因此提升到 **macOS 26**（`NSGlassEffectView` 的系统要求）。

### UI 必须性审计

原则：没有不可替代的信息或操作就删除；保留的每个元素只看它服务的那一个问题。

| 保留的元素 | 为什么必须存在 | 为什么必须在这个位置 |
| --- | --- | --- |
| 状态栏柱状图 + `¥17.95 · 92% · 27%` | 状态栏应用的常驻价值：不打开面板就能扫到三个核心数值 | 菜单栏是唯一始终可见的位置；顺序与面板三块数据完全一致 |
| 右上刷新按钮 | 立即重新查询的唯一可见入口；请求中原地变成 spinner，不新增进度元素 | 全局动作，不属于任何平台；放顶部右侧，不打断从上到下的数据扫描 |
| 右上设置按钮 | 填写/更换 API Key、Sub2API 地址和账号 ID 的唯一可见入口 | 同样是全局动作，与刷新并列在同一行 |
| 三块数据卡 | 用独立表面区分三个数据归属；新版用品牌色渐变和描边区分 | 固定顺序 DeepSeek → MiniMax → Sub2API，与菜单栏摘要一致 |
| 平台名称（DeepSeek / MiniMax / Sub2API） | 没有它就无法知道数值属于哪个平台 | 每块左上，作为该数据块的扫描起点 |
| DeepSeek 主余额 + 币种 | 直接回答“余额多少”；只显示 API 返回的主余额与币种（CNY 优先），不再显示次级 USD 余额 | 数值靠最右，币种在数值正下方右对齐 |
| 主数值 + `周剩余` | 精确回答“周额度还剩多少”；“周剩余”消除“已用/可用”的歧义 | 数值靠最右，“周剩余”在数值正下方右对齐，与 DeepSeek 的金额与币种对齐 |
| `6 天 14 小时后重置` | 回答“还有多久重置”；相对倒计时比固定日期更直观 | 平台名下方第二行、小字号；先看数值再看时间，符合优先级；tooltip 仍保留具体日期时间 |
| `N 张重置卡` 行内文字 | 重置卡查询的唯一入口；同时显示当前可用张数 N，省掉独立计数、状态和说明行 | 紧跟在 Sub2API 的相对重置时间之后，用“ - ”连接，不再占用标题旁；点击只读查询，tooltip 写明“不会消耗卡片”，有到期时间时也只在 tooltip 展示 |
| 条件出现的错误提示 | 仅在失败时告诉用户原因，不能静默失败 | 出现在受影响的数据块内、对应数值下方；正常态不占高度 |
| 条件替换的 spinner / “查询中…” | 请求进行中的反馈；不额外增加组件 | 刷新按钮原地换为 spinner；尚无旧数据的平台块内用一行小字说明 |

**因此移除的 UI**：面板标题、更新时间文字、品牌徽章、账户/Tokens 副标题、已用百分比、旧版数字进度条、独立重置卡计数与“暂无可用重置卡”说明、页脚自动刷新说明、退出按钮，以及标题旁的“查询重置卡 · N”胶囊按钮。退出仍在右键菜单；自动刷新与只读语义在文档/工具提示中。新版卡片底边的进度条改为**已使用量**，上方数字仍是周剩余/余额，不新增数字也不占额外行。旧的状态栏长 tooltip 也移除了：它重复了面板内容，并可能悬停后遮挡面板；只保留简洁的无障碍说明。

状态栏提示也做了同样处理：旧的长 tooltip 移除（只保留简洁的无障碍说明），因为它重复面板内容且可能悬停后遮挡面板。

## 安装与使用

环境：**macOS 26 或更新版本**、Command Line Tools（`swiftc` 可用）；不需要 Xcode 工程。

```bash
cd QuotaBar
./build.sh --install --run
```

- `./build.sh`：仅构建到 `build/额度条.app`
- `./build.sh --install`：安装到 `/Applications/额度条.app`
- `./build.sh --install --run`：安装并启动
- 默认按本机架构构建（本机为 arm64）；Intel 构建：`ARCH=x86_64 ./build.sh`（未在 Intel 实机验证）
- 调试参数：`--show-popover` 启动后自动打开面板；`--light` / `--dark` 强制该次实例的浅色/深色外观（用于截图/验证）。

**本机已完成安装并启动**：`/Applications/额度条.app`。无 Dock 图标，在菜单栏右侧的柱状图图标；左键打开面板，右键出现菜单。配置位于 `~/.config/quotabar/config.json`（权限 `0600`，目录 `0700`）。

### 密钥与配置

| 环境变量 | 用途 |
| --- | --- |
| `DEEPSEEK_API_KEY` | DeepSeek Bearer Token |
| `MINIMAX_API_KEY` | MiniMax Bearer Token |
| `SUB2API_ADMIN_KEY` | Sub2API 管理密钥（`x-api-key`） |

优先级：设置中保存的非空 Key > 环境变量。Finder 启动不会继承 `~/.zshrc`，日常使用请在设置窗口保存，或写入配置文件。

`~/.config/quotabar/config.json`：

```json
{
  "deepseekAPIKey": "…",
  "minimaxAPIKey": "…",
  "sub2apiAdminKey": "…",
  "sub2apiBaseURL": "https://sub2api.darkred.vip:8888",
  "sub2apiAccountID": 5,
  "didPrompt": true,
  "showDeepSeek": true,
  "showMiniMax": true,
  "showSub2API": true,
  "sub2apiCodexStyle": false,
  "statusBarMode": "numbers",
  "deepseekTotalQuota": 100
}
```

- 应用以 `0600` 权限原子写入配置，父目录为 `0700`；可用 `QUOTABAR_CONFIG_PATH` 覆盖路径。
- 这是有意的无依赖方案：没有 Keychain、遥测、崩溃上报或第三方网络库；密钥不会写入日志。
- 显示开关 `showDeepSeek` / `showMiniMax` / `showSub2API` 缺省为 `true`，`sub2apiCodexStyle` 缺省为 `false`，`statusBarMode` 缺省为 `"numbers"`（可选 `"numbers"` / `"rings"` / `"whiteRings"` / `"iconOnly"`；`"rings"` 为彩色圆环，`"whiteRings"` 为纯白单色圆环），`deepseekTotalQuota` 缺省为 `100`；旧配置没有这些键时按默认读取。上一版的 `showStatusBarQuota` 布尔会迁移到对应模式（`true` → `"numbers"`，`false` → `"iconOnly"`）。
- 设置窗口只接受 HTTPS 的 Sub2API 服务地址；保存时会校验地址与正整数账号 ID，然后清空旧快照并只重新查询已打开的供应商。
- 设置窗口预览：[浅色](docs/previews/settings-light.png)、[深色](docs/previews/settings-dark.png)。

## 数据口径

| 平台 | 请求 | 展示与解析 |
| --- | --- | --- |
| DeepSeek | `GET https://api.deepseek.com/user/balance`，`Authorization: Bearer …` | 取 `balance_infos[].total_balance`；只显示主余额，CNY 优先（没有 CNY 时取第一个币种），次级的 USD 等余额不再显示；`is_available=false` 时在数值列下方显示“不可用”。状态栏内圈圆环按主余额 ÷ `deepseekTotalQuota`（剩余）绘制；卡片底部进度条按 `1 − 主余额 ÷ deepseekTotalQuota`（已使用量）绘制。 |
| MiniMax | `GET https://api.minimax.cn/backend/account/token_plan/remains_percent`，`Authorization: Bearer …` | 在 `model_remains` 中优先选 `general`。**剩余百分比 = 100 − `current_weekly_used_percent`**；也兼容显式剩余百分比、total−used、剩余/总数计数。重置时间取 `weekly_end_time`（毫秒时间戳），缺失时用 `weekly_remains_time`（毫秒倒计时）。 |
| Sub2API | `GET {baseURL}/api/v1/admin/openai/accounts/{accountID}/quota`，`x-api-key: …` | **剩余百分比 = 100 − `data.rate_limit.primary_window.used_percent`**；重置时间取 `reset_at`，缺失时用 `reset_after_seconds`。 |
| Sub2API 重置卡 | 同一个只读 `GET` 额度地址 | 取 `data.rate_limit_reset_credits.available_count`，以及可选的 `credits[].expires_at`（仅进 tooltip）。**不调用 `POST …/reset-quota`，不会消耗任何重置卡。** |

补充：

- 所有请求均为 HTTPS，单次超时 60 秒，使用 ephemeral `URLSession`（不落盘缓存、不带 Cookie）；错误只显示简短类别（如密钥无效、超时、网络不可用）。关闭的供应商不发起请求。
- 刷新失败会保留上次成功结果并标出错误；不会因为单次失败清空已有数据。
- 周额度数字展示的是**剩余**，不是已用；标题明确写“周剩余”。卡片底部进度条表示**已使用量**：MiniMax/Sub2API 为 `100 − 周剩余%`，DeepSeek 为 `1 − 余额 ÷ deepseekTotalQuota`；已使用 ≥ 80% 时进度条变警示色。
- 重置时间显示为相对倒计时（如 `6 天 14 小时后重置`），具体日期时间放在 tooltip 里；Sub2API 的副行以“ - N 张重置卡”结束。
- 状态栏圆环模式固定内圈 DeepSeek、中圈 MiniMax、外圈 Sub2API；每圈弧长按**剩余占比**绘制（DeepSeek 为余额 ÷ 总额度），隐藏的供应商不画；圆环口径与卡片进度条的已使用量不同。彩色圆环沿用各供应商主题色；纯白圆环是固定白色的单色版本，数据和几何完全相同，适合深色菜单栏。
- 副行中的“N 张重置卡”每次点击都只发起同一只读 GET，不发送任何写操作；失败时保留上次张数，错误显示在块内。

## 小体积与资源

实测环境：Apple Silicon（arm64）、macOS 27.3、Swift 6.4（Command Line Tools）。体积为新版面板构建结果，内存与 CPU 为 v1.1 的实测值（新版未重测）：

| 项目 | 结果 |
| --- | --- |
| 可执行文件 | 约 **351 KB** |
| `.app` 整包 | 约 **2.1 MB**（含四个 SVG 标识与 `AppIcon.icns`） |
| `footprint` 物理内存 | 约 **24 MB**（v1.1 实测，空闲、弹窗未打开时） |
| 空闲 CPU | **0.0%**（v1.1 实测） |
| 面板内容区 | 默认 **352 × 282 pt**（空配置态 352 × 252；隐藏 MiniMax 的 Codex 视图 352 × 208；全部隐藏 352 × 136） |
| 面板可见元素 | 默认全显示：15 个标签，3 个按钮，3 个 logo；空配置态 9 个标签，3 个按钮，3 个 logo |
| 刷新负载 | 启动一轮 + 驻留每 5 分钟一轮；只查询已打开的供应商；打开面板超过 60 秒未查询时补一轮 |
| 设置窗口内容区 | 640 × 900 pt（可用高度不足时滚动） |

没有嵌入 SwiftUI 或第三方库；界面全部是 AppKit 控件，卡片、额度条和按钮表面由 `CardView` / `ChipButton` 用 Core Animation 图层绘制。功能图标用系统 SF Symbols，图片资源是 `Resources/` 里的四个 SVG 平台标识（共约 7.4 KB）与 `AppIcon.icns` 应用图标（约 1.7 MB，另存 1024px 的 `AppIcon-1024.png`），随构建复制进 `.app/Contents/Resources`。

## 验证

```bash
./test.sh        # 69 项解析 / 配置 / 权限测试，离线，可重复
./display-test.sh
                 # 112 项显示/布局行为测试（mock API）：查询门控、状态栏数值与圆环数据、纯白圆环像素检查、卡片进度条使用量/警示阈值、设置页控件、总额度校验与回读、Codex 卡片标题联动、相对重置时间
./preview.sh [目录]
                 # 用固定快照离线渲染默认/低额度/空配置/Codex 样式/隐藏供应商/状态栏圆环示意/设置页，不联网、不需要密钥
./probe.sh       # 用应用自己的 URLSession 客户端实际请求三组接口（只读）
./ui-test.sh build/ui-final
                 # 实际请求额度 → 构建真实 AppKit 视图 → 布局歧义/越界检查 →
                 # 程序化点击查询重置卡、刷新全部、设置并检查 store 状态 → 空配置态
```

- `./test.sh` 69/69、`./display-test.sh` 112/112 通过；`./build.sh` 构建通过（可执行文件约 351 KB，整包约 2.1 MB）。
- `./preview.sh docs/previews` 渲染了默认、低额度、空配置、Codex 样式、隐藏 MiniMax、状态栏圆环示意（含纯白版本）与设置页的浅色/深色图；设置页尺寸 640 × 900 pt，在当前屏幕可见高度内无需滚动，可用高度不足时由 `NSScrollView` 滚动。
- 本轮未重跑 `ui-test.sh`（它需要真实密钥并联网）；README 里的面板与设置页图都是离线渲染，弹窗底色用近似纯色代替系统玻璃。
- `Resources/` 与构建产物 `.app/Contents/Resources` 均包含四个 SVG 标识与 `AppIcon.icns`，`Info.plist` 的 `CFBundleIconFile` 指向 `AppIcon`；离线测试验证了设置页的开关保存、回读与面板渲染。

## 目录

```
QuotaBar/
├── Sources/
│   ├── QuotaModels.swift          数据模型与三平台解析
│   ├── QuotaAPI.swift             ephemeral URLSession 网络层
│   ├── QuotaConfig.swift          配置读写与 0600/0700 权限
│   ├── QuotaStore.swift           状态、任务去重、刷新/重置卡查询
│   ├── UIHelpers.swift            主题、格式化、卡片/额度条/按钮、基础布局
│   ├── StatusBarRings.swift       状态栏三层同心圆环绘制与数据
│   ├── PopoverViewController.swift  352×282 默认面板（按快照渲染）
│   ├── SettingsWindowController.swift  设置窗口
│   ├── AppDelegate.swift          状态栏、右键菜单、popover、定时器
│   └── main.swift                 AppKit 入口
├── Tests/
│   ├── main.swift                 解析/配置测试
│   ├── DisplayTests.swift         显示开关/设置页/快照过滤测试（mock API）
│   └── UIHarness.swift            布局与按钮接线测试（不含 API 假数据）
├── Tools/probe.swift              端到端接口探针
├── Tools/Preview.swift            固定快照的离线面板渲染
├── Resources/                     四个 SVG 标识、AppIcon.icns / AppIcon-1024.png + 来源说明
├── docs/previews/                 面板与设置页的离线渲染图
├── Info.plist                     1.1.0（build 2），最低 macOS 26
├── build.sh / test.sh / display-test.sh / probe.sh / ui-test.sh / preview.sh
└── README.md
```

## 已知边界

- 构建目标仍是 macOS 26；新版面板不再依赖 `NSGlassEffectView`，但没有在更低系统上验证过。
- MiniMax 的 `remains_percent` 是账号后端接口；若字段改名或结构变化，会显示明确的错误，不会崩溃。
- 只读查看器：没有重置/扣卡/修改账户状态的功能；行内重置卡数量也只触发读取。
- 配置中的密钥为明文保存（0600、目录 0700）；若本机有多个用户共用同一账号，建议改用环境变量。
- 本机为 arm64 构建；`ARCH=x86_64` 脚本入口保留，但未在 Intel 实机验证。
