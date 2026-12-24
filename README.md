# 额度条 · QuotaBar

极致精简的 macOS 原生状态栏额度查询应用：纯 AppKit、无第三方依赖、无后台服务、无 Dock 图标。面板内容区 **330 × 255 pt**（v1.1 为 300 × 205）。

![额度条弹窗（浅色）](docs/previews/popover-light.png)

![额度条弹窗（深色）](docs/previews/popover-dark.png)

低额度与错误态：[浅色](docs/previews/popover-low-light.png)、[深色](docs/previews/popover-low-dark.png)；空配置态：[浅色](docs/previews/popover-empty-light.png)、[深色](docs/previews/popover-empty-dark.png)。

## 新版面板：卡片化重做

数据元素与旧版一致（三块平台数据、刷新/设置、平台名、主数值、`周剩余`、`… 重置`、`查询重置卡 · N`、条件出现的错误提示），改变的是表面、层级和排版：

- **平台标识**：每块左侧有 32pt 的白色圆角徽标，里面是平台的官方 logo（矢量 SVG，AppKit 直接绘制），外圈用品牌色描边。
- **主题色**：每块的渐变底色、logo 后面的光晕、logo 徽标左下角露出的一角水印、额度条、`周剩余` / 币种等小字、时钟和钱包图标、重置卡按钮描边都用该平台的品牌色（DeepSeek 蓝、MiniMax 玫红、Sub2API 青）。深浅色各有一套取值，集中在 `Theme.Palette`。
- **卡片表面**：三块数据层从 `NSGlassEffectView` 改为自绘的 `CardView`——品牌色纵向渐变、1pt 高光描边、14pt 连续圆角；面板本身仍是系统 `NSPopover` 的 Liquid Glass 材质。
- **额度条**：MiniMax 与 Sub2API 卡片底边有一条 3pt 满宽额度条，填充为品牌色，剩余 ≤ 20% 时换成警示色。它只是把已有的“周剩余”画成一条线，不新增数值。
- **顶部标题栏**：左侧是状态灯（全部成功为绿、有失败为橙、查询中为灰）、标题“额度条”和更新时间，右侧是刷新、设置两个 26pt 圆形按钮。
- **两行网格**：logo 右侧固定两行——左列是平台名和副行（DeepSeek 为“账户余额”，其余为重置时间），右列是主数值和副行（其他币种 / 重置卡按钮）。logo 是一个整体，全部文字是另一个整体，两者垂直居中在同一条水平线上。
- **字体层级**：主数值用圆体等宽数字 22pt，平台名 13.5pt semibold，副行和说明文字 11pt，单位和“周剩余”10pt。面板宽度从 300 加到 330pt，保证放大后的重置时间和重置卡按钮能放在同一行。

面板因此从 300 × 205 变为 **330 × 255 pt**（空配置态 330 × 236）。

### 标识来源与商标

三个 logo 的来源和适配方式见 [Resources/ATTRIBUTION.md](Resources/ATTRIBUTION.md)。它们是各自权利人的商标，这里只用来指明数据来自哪个平台；公开发布或分发前请先确认各家的商标使用条款。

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
| DeepSeek 主余额 + 币种 + 其他币种余额 | 直接回答“余额多少”；保留 API 实际返回的 USD/CNY，不私自换算或相加；CNY 优先，其余币种不隐藏 | 所有货币值归组在右侧：主余额大号对齐，其他币种在同一数值组下方右对齐；不占左侧平台名位置 |
| `% + 周剩余` | 精确回答“周额度还剩多少”；“周剩余”消除“已用/可用”的歧义 | 右侧主数值，与 DeepSeek 金额同一视线位置，方便纵向扫读 |
| `… 重置` | 回答“什么时候刷新”；没有倒计时也足够 | 平台名下方第二行、小字号；先看数值再看时间，符合优先级 |
| `查询重置卡 · N` 胶囊按钮 | 重置卡查询的唯一入口；同时显示当前可用张数 N，省掉独立计数、状态和说明行 | 嵌在 Sub2API 块第二行右侧，与重置时间同一行；按钮必须紧跟所属平台，tooltip 写明“只读查询，不会消耗卡片”，有到期时间时也只在 tooltip 展示 |
| 条件出现的错误提示 | 仅在失败时告诉用户原因，不能静默失败 | 出现在受影响的数据块内、对应数值下方；正常态不占高度 |
| 条件替换的 spinner / “查询中…” | 请求进行中的反馈；不额外增加组件 | 刷新按钮原地换为 spinner；尚无旧数据的平台块内用一行小字说明 |

**因此移除的 UI**：面板标题、更新时间文字、品牌徽章、账户/Tokens 副标题、已用百分比、倒计时、进度条、独立重置卡计数与“暂无可用重置卡”说明、页脚自动刷新说明、退出按钮。退出仍在右键菜单；自动刷新与只读语义在文档/工具提示中。新版卡片底边的额度条只把“周剩余”画成一条线，不新增数值，也不占额外行。旧的状态栏长 tooltip 也移除了：它重复了面板内容，并可能悬停后遮挡面板；只保留简洁的无障碍说明。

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
  "didPrompt": true
}
```

- 应用以 `0600` 权限原子写入配置，父目录为 `0700`；可用 `QUOTABAR_CONFIG_PATH` 覆盖路径。
- 这是有意的无依赖方案：没有 Keychain、遥测、崩溃上报或第三方网络库；密钥不会写入日志。
- 设置窗口只接受 HTTPS 的 Sub2API 服务地址；保存时会校验地址与正整数账号 ID，然后清空旧快照并重新查询全部平台。
- 设置窗口预览：[浅色](docs/previews/settings-light.png)、[深色](docs/previews/settings-dark.png)。

## 数据口径

| 平台 | 请求 | 展示与解析 |
| --- | --- | --- |
| DeepSeek | `GET https://api.deepseek.com/user/balance`，`Authorization: Bearer …` | 取 `balance_infos[].total_balance`；保留 API 返回的每个币种，CNY 优先作为主余额，其余币种在同一数值组下方显示；`is_available=false` 时附加“不可用”。 |
| MiniMax | `GET https://api.minimax.cn/backend/account/token_plan/remains_percent`，`Authorization: Bearer …` | 在 `model_remains` 中优先选 `general`。**剩余百分比 = 100 − `current_weekly_used_percent`**；也兼容显式剩余百分比、total−used、剩余/总数计数。重置时间取 `weekly_end_time`（毫秒时间戳），缺失时用 `weekly_remains_time`（毫秒倒计时）。 |
| Sub2API | `GET {baseURL}/api/v1/admin/openai/accounts/{accountID}/quota`，`x-api-key: …` | **剩余百分比 = 100 − `data.rate_limit.primary_window.used_percent`**；重置时间取 `reset_at`，缺失时用 `reset_after_seconds`。 |
| Sub2API 重置卡 | 同一个只读 `GET` 额度地址 | 取 `data.rate_limit_reset_credits.available_count`，以及可选的 `credits[].expires_at`（仅进 tooltip）。**不调用 `POST …/reset-quota`，不会消耗任何重置卡。** |

补充：

- 三个请求均为 HTTPS，单次超时 60 秒，使用 ephemeral `URLSession`（不落盘缓存、不带 Cookie）；错误只显示简短类别（如密钥无效、超时、网络不可用）。
- 刷新失败会保留上次成功结果并标出错误；不会因为单次失败清空已有数据。
- 周额度展示的是**剩余**，不是已用；标题明确写“周剩余”。
- 子按钮“查询重置卡 · N”每次点击都只发起同一只读 GET，不发送任何写操作；失败时保留上次张数，错误显示在块内。

## 小体积与资源

实测环境：Apple Silicon（arm64）、macOS 27.3、Swift 6.4（Command Line Tools）。体积为新版面板构建结果，内存与 CPU 为 v1.1 的实测值（新版未重测）：

| 项目 | 结果 |
| --- | --- |
| 可执行文件 | 约 **316 KB** |
| `.app` 整包 | 约 **340 KB**（含三个 SVG 标识） |
| `footprint` 物理内存 | 约 **24 MB**（v1.1 实测，空闲、弹窗未打开时） |
| 空闲 CPU | **0.0%**（v1.1 实测） |
| 面板内容区 | **330 × 255 pt**（空配置态 330 × 236） |
| 面板可见元素 | 16 个标签，3 个按钮，3 个 logo；空配置态 9 个标签，3 个按钮，3 个 logo |
| 刷新负载 | 启动一轮 + 驻留每 5 分钟一轮；打开面板超过 60 秒未查询时补一轮 |
| 设置窗口内容区 | 540 × 494 pt（未改布局） |

没有嵌入 SwiftUI 或第三方库；界面全部是 AppKit 控件，卡片、额度条和按钮表面由 `CardView` / `ChipButton` 用 Core Animation 图层绘制。图标用系统 SF Symbols，唯一的图片资源是 `Resources/` 里的三个 SVG 平台标识（共约 6 KB），随构建复制进 `.app/Contents/Resources`。

## 验证

```bash
./test.sh        # 41 项解析 / 配置 / 权限测试，离线，可重复
./preview.sh [目录]
                 # 用固定快照离线渲染面板（浅色/深色/低额度/空配置），不联网、不需要密钥；logo 从仓库的 Resources 读取
./probe.sh       # 用应用自己的 URLSession 客户端实际请求三组接口（只读）
./ui-test.sh build/ui-final
                 # 实际请求额度 → 构建真实 AppKit 视图 → 布局歧义/越界检查 →
                 # 程序化点击查询重置卡、刷新全部、设置并检查 store 状态 → 空配置态
```

- 41/41 测试通过。
- 新版面板：`./build.sh` 构建通过；`./preview.sh` 渲染出 330×255（空配置 330×236）的浅色/深色/低额度/空配置图；用空配置 store 离线验证了刷新、设置按钮确实触发 store 与回调，三个按钮的 target/action 都指向面板控制器（重置卡按钮在未配置密钥时按设计禁用）。
- 新版未做的验证：没有重跑 `ui-test.sh`（需要真实密钥和联网），也没有重新截取真实窗口——本次环境没有屏幕录制权限，无法用 `screencapture -l` 捕获窗口。因此 README 里的面板图现在是 `preview.sh` 的离线渲染，弹窗底色用近似的纯色代替系统玻璃。logo 在离线渲染里走的是仓库 `Resources/` 路径；从 `.app` 包内读取的路径已确认文件随构建复制到位，但没有实际启动应用核对。
- 安装包中的路径与权限：`~/.config/quotabar` 为 `0700`，`config.json` 为 `0600`；源码/归档密钥泄漏扫描为 0。
- 桌面自动化（CUA）对“额度条”的授权请求曾超时，因此未做鼠标级点击录屏；窗口出现在屏幕/尺寸由系统窗口信息确认，按钮动作由上述 AppKit 视图 harness 实测。本机应用当前保持运行，可直接点击菜单栏图标确认。
- 说明：`ui-test.sh` 的离屏 PNG 仅用于布局验证；设置页图也是离屏渲染。

## 目录

```
QuotaBar/
├── Sources/
│   ├── QuotaModels.swift          数据模型与三平台解析
│   ├── QuotaAPI.swift             ephemeral URLSession 网络层
│   ├── QuotaConfig.swift          配置读写与 0600/0700 权限
│   ├── QuotaStore.swift           状态、任务去重、刷新/重置卡查询
│   ├── UIHelpers.swift            主题、格式化、卡片/额度条/按钮、基础布局
│   ├── PopoverViewController.swift  300×241 面板（按快照渲染）
│   ├── SettingsWindowController.swift  设置窗口
│   ├── AppDelegate.swift          状态栏、右键菜单、popover、定时器
│   └── main.swift                 AppKit 入口
├── Tests/
│   ├── main.swift                 解析/配置测试
│   └── UIHarness.swift            布局与按钮接线测试（不含 API 假数据）
├── Tools/probe.swift              端到端接口探针
├── Tools/Preview.swift            固定快照的离线面板渲染
├── Resources/                     三个平台 SVG 标识 + 来源说明
├── docs/previews/                 面板与设置页的离线渲染图
├── Info.plist                     1.1.0（build 2），最低 macOS 26
├── build.sh / test.sh / probe.sh / ui-test.sh / preview.sh
└── README.md
```

## 已知边界

- 构建目标仍是 macOS 26；新版面板不再依赖 `NSGlassEffectView`，但没有在更低系统上验证过。
- MiniMax 的 `remains_percent` 是账号后端接口；若字段改名或结构变化，会显示明确的错误，不会崩溃。
- 只读查看器：没有重置/扣卡/修改账户状态的功能；重置卡按钮也只读取。
- 配置中的密钥为明文保存（0600、目录 0700）；若本机有多个用户共用同一账号，建议改用环境变量。
- 本机为 arm64 构建；`ARCH=x86_64` 脚本入口保留，但未在 Intel 实机验证。
