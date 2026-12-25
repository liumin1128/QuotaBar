import AppKit

final class SettingsWindowController: NSWindowController {
    private static let contentWidth: CGFloat = 640
    private static let horizontalPadding: CGFloat = 28
    private static let verticalPadding: CGFloat = 24
    private static let maxVisibleHeight: CGFloat = 900

    private let store: QuotaStore
    private let configFileDisplayPath: String
    private let deepSeekField = NSSecureTextField()
    private let miniMaxField = NSSecureTextField()
    private let sub2APIKeyField = NSSecureTextField()
    private let baseURLField = NSTextField()
    private let accountIDField = NSTextField()
    private let deepSeekTotalQuotaField = NSTextField()

    private let deepSeekVisibilitySwitch = NSSwitch()
    private let miniMaxVisibilitySwitch = NSSwitch()
    private let sub2APIVisibilitySwitch = NSSwitch()
    private let codexStyleSwitch = NSSwitch()
    private let statusBarModeControl = NSSegmentedControl(
        labels: ["数值", "彩色圆环", "纯白圆环", "仅图标"],
        trackingMode: .selectOne,
        target: nil,
        action: nil
    )

    private let statusLabel = UI.label(
        "",
        size: 11,
        color: .secondaryLabelColor
    )

    init(store: QuotaStore, configFileDisplayPath: String? = nil) {
        self.store = store
        self.configFileDisplayPath = configFileDisplayPath ?? store.configFileDisplayPath
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 600),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "额度条设置"
        window.isReleasedWhenClosed = false
        window.tabbingMode = .disallowed
        super.init(window: window)
        buildContent()
        reloadFields()
        window.center()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showAndActivate() {
        if window?.isVisible == false {
            reloadFields()
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeFirstResponder(deepSeekField)
    }

    private func buildContent() {
        configureSecretFields()
        configurePlainFields()
        configureSwitches()
        configureStatusBarModeControl()

        let intro = UI.vstack(
            [
                UI.label("额度条设置", size: 22, weight: .bold),
                UI.label(
                    "选择要显示的供应商、卡片样式和状态栏内容。密钥与设置只保存在本机 \(configFileDisplayPath)（权限 0600），不会写入日志，也不会发送到这三个接口之外。",
                    size: 11,
                    color: .secondaryLabelColor,
                    wraps: true
                ),
            ],
            spacing: 8,
            alignment: .width
        )

        let providers = UI.vstack(
            [
                sectionHeader(
                    "供应商",
                    caption: "关闭开关后，该供应商不再发起查询，也不会出现在面板和状态栏。"
                ),
                deepSeekCard(),
                miniMaxCard(),
                sub2APICard(),
            ],
            spacing: 12,
            alignment: .width
        )

        let statusBar = UI.vstack(
            [
                sectionHeader("状态栏"),
                statusBarCard(),
            ],
            spacing: 10,
            alignment: .width
        )

        let cancel = NSButton(title: "取消", target: self, action: #selector(cancelPressed))
        cancel.bezelStyle = .rounded
        cancel.keyEquivalent = "\u{1b}"

        let save = NSButton(title: "保存并刷新", target: self, action: #selector(savePressed))
        save.bezelStyle = .rounded
        save.keyEquivalent = "\r"
        save.setAccessibilityLabel("保存并刷新")
        save.widthAnchor.constraint(greaterThanOrEqualToConstant: 96).isActive = true

        statusLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let footer = UI.vstack(
            [
                UI.hairline(),
                UI.hstack([statusLabel, UI.spacer(), cancel, save], spacing: 8),
            ],
            spacing: 16,
            alignment: .width
        )

        let stack = UI.vstack(
            [intro, providers, statusBar, footer],
            spacing: 18,
            alignment: .width
        )

        let document = FlippedSettingsRootView(
            frame: NSRect(x: 0, y: 0, width: Self.contentWidth, height: 2000)
        )
        document.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(
                equalTo: document.leadingAnchor,
                constant: Self.horizontalPadding
            ),
            stack.trailingAnchor.constraint(
                equalTo: document.trailingAnchor,
                constant: -Self.horizontalPadding
            ),
            stack.topAnchor.constraint(
                equalTo: document.topAnchor,
                constant: Self.verticalPadding
            ),
        ])

        let screenHeight = NSScreen.main?.visibleFrame.height ?? 900
        let maxHeight = min(Self.maxVisibleHeight, max(480, screenHeight - 100))
        let scroll = NSScrollView(
            frame: NSRect(x: 0, y: 0, width: Self.contentWidth, height: maxHeight)
        )
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .automatic
        scroll.documentView = document
        scroll.autoresizingMask = [.width, .height]

        window?.contentView = scroll
        window?.setContentSize(NSSize(width: Self.contentWidth, height: maxHeight))

        // A window-backed layout pass gives wrapping labels their final widths.
        // Measure here (not before attachment), then fold the scroll view around
        // the real content height so no empty scroll area is left underneath.
        window?.contentView?.layoutSubtreeIfNeeded()
        document.layoutSubtreeIfNeeded()
        let contentHeight = ceil(stack.frame.maxY + Self.verticalPadding)
        document.frame = NSRect(
            x: 0,
            y: 0,
            width: Self.contentWidth,
            height: contentHeight
        )
        let visibleHeight = min(contentHeight, maxHeight)
        scroll.hasVerticalScroller = contentHeight > visibleHeight + 0.5
        window?.setContentSize(NSSize(width: Self.contentWidth, height: visibleHeight))
        window?.contentView?.layoutSubtreeIfNeeded()
    }

    // MARK: - Provider cards

    private func deepSeekCard() -> NSView {
        let keyGroup = fieldGroup(
            title: "API Key",
            hint: keyHint(environmentName: "DEEPSEEK_API_KEY"),
            field: deepSeekField
        )
        let totalQuotaGroup = fieldGroup(
            title: "总额度",
            hint: "默认 100",
            field: deepSeekTotalQuotaField
        )
        let fieldsRow = UI.hstack(
            [keyGroup, totalQuotaGroup],
            spacing: 12,
            alignment: .top
        )
        keyGroup.widthAnchor.constraint(
            equalTo: totalQuotaGroup.widthAnchor,
            multiplier: 2.6
        ).isActive = true

        return providerCard(
            name: "DeepSeek",
            subtitle: "账户余额",
            palette: Theme.deepSeek,
            toggle: deepSeekVisibilitySwitch,
            content: [fieldsRow]
        )
    }

    private func miniMaxCard() -> NSView {
        providerCard(
            name: "MiniMax",
            subtitle: "周剩余额度",
            palette: Theme.miniMax,
            toggle: miniMaxVisibilitySwitch,
            content: [
                fieldGroup(
                    title: "API Key",
                    hint: keyHint(environmentName: "MINIMAX_API_KEY"),
                    field: miniMaxField
                ),
            ]
        )
    }

    private func sub2APICard() -> NSView {
        let urlGroup = fieldGroup(
            title: "服务地址",
            hint: "默认 \(AppConfig.defaultSub2APIBaseURL)",
            field: baseURLField
        )
        let idGroup = fieldGroup(
            title: "OpenAI 账号 ID",
            hint: "默认 \(AppConfig.defaultSub2APIAccountID)",
            field: accountIDField
        )
        let serviceRow = UI.hstack([urlGroup, idGroup], spacing: 12, alignment: .top)
        urlGroup.widthAnchor.constraint(equalTo: idGroup.widthAnchor, multiplier: 2.1).isActive = true

        let codexIcon = LogoTileView(
            palette: Theme.codex,
            accessibilityLabel: "Codex 标识",
            side: 26
        )
        let codexTitle = UI.label("Codex 样式", size: 12.5, weight: .medium)
        let codexHint = UI.label(
            "转发的其实是 Codex 时打开，替换图标、标题与主题色",
            size: 11,
            color: .secondaryLabelColor
        )
        let codexText = UI.vstack(
            [codexTitle, codexHint],
            spacing: 2,
            alignment: .leading
        )
        let codexRow = UI.hstack(
            [codexIcon, codexText, UI.spacer(), codexStyleSwitch],
            spacing: 10
        )

        return providerCard(
            name: "Sub2API",
            subtitle: "周剩余额度",
            palette: Theme.sub2API,
            toggle: sub2APIVisibilitySwitch,
            content: [
                fieldGroup(
                    title: "Admin Key",
                    hint: keyHint(environmentName: "SUB2API_ADMIN_KEY"),
                    field: sub2APIKeyField
                ),
                serviceRow,
                UI.hairline(),
                codexRow,
                UI.label(
                    "“查询重置卡”只 GET 同一额度地址，不会调用消耗重置卡的接口。",
                    size: 11,
                    color: .tertiaryLabelColor,
                    wraps: true
                ),
            ]
        )
    }

    private func providerCard(
        name: String,
        subtitle: String,
        palette: Theme.Palette,
        toggle: NSSwitch,
        content: [NSView]
    ) -> NSView {
        let logo = LogoTileView(
            palette: palette,
            accessibilityLabel: "\(name) 标识",
            side: 30
        )
        let title = UI.label(name, size: 15, weight: .semibold)
        let caption = UI.label(subtitle, size: 11, color: .secondaryLabelColor)
        let titleBlock = UI.vstack([title, caption], spacing: 2, alignment: .leading)
        let switchLabel = UI.label("显示", size: 11, color: .secondaryLabelColor)
        let switchGroup = UI.hstack([switchLabel, toggle], spacing: 6)
        let header = UI.hstack(
            [logo, titleBlock, UI.spacer(), switchGroup],
            spacing: 10
        )
        let inner = UI.vstack([header] + content, spacing: 12, alignment: .width)
        return SettingsCardView(content: inner)
    }

    private func sectionHeader(_ title: String, caption: String? = nil) -> NSView {
        var views: [NSView] = [UI.label(title, size: 15, weight: .semibold)]
        if let caption {
            views.append(
                UI.label(caption, size: 11, color: .secondaryLabelColor, wraps: true)
            )
        }
        return UI.vstack(views, spacing: 4, alignment: .width)
    }

    private func statusBarCard() -> NSView {
        let icon = UI.symbol("chart.bar.fill", pointSize: 16, color: .secondaryLabelColor)
        let title = UI.label("状态栏显示模式", size: 12.5, weight: .medium)
        let header = UI.hstack(
            [icon, title, UI.spacer(), statusBarModeControl],
            spacing: 10
        )
        let hint = UI.label(
            "数值显示额度摘要；彩色圆环由内到外依次为 DeepSeek、MiniMax、Sub2API，并沿用各供应商主题色；纯白圆环是固定白色的单色样式（适合深色菜单栏）；仅图标只保留柱状图。",
            size: 11,
            color: .secondaryLabelColor,
            wraps: true
        )
        let inner = UI.vstack([header, hint], spacing: 8, alignment: .width)
        return SettingsCardView(content: inner)
    }

    // MARK: - Fields and switches

    private func configureSecretFields() {
        let fields: [(NSSecureTextField, String)] = [
            (
                deepSeekField,
                store.environmentHasKey("DEEPSEEK_API_KEY")
                    ? "使用环境变量 DEEPSEEK_API_KEY"
                    : "粘贴 DeepSeek API Key"
            ),
            (
                miniMaxField,
                store.environmentHasKey("MINIMAX_API_KEY")
                    ? "使用环境变量 MINIMAX_API_KEY"
                    : "粘贴 MiniMax API Key"
            ),
            (
                sub2APIKeyField,
                store.environmentHasKey("SUB2API_ADMIN_KEY")
                    ? "使用环境变量 SUB2API_ADMIN_KEY"
                    : "粘贴 Sub2API Admin Key"
            ),
        ]
        for (field, placeholder) in fields {
            field.translatesAutoresizingMaskIntoConstraints = false
            field.placeholderString = placeholder
            field.font = .systemFont(ofSize: 13)
            field.bezelStyle = .roundedBezel
        }
    }

    private func configurePlainFields() {
        for field in [baseURLField, accountIDField, deepSeekTotalQuotaField] {
            field.translatesAutoresizingMaskIntoConstraints = false
            field.font = .systemFont(ofSize: 13)
            field.bezelStyle = .roundedBezel
        }
        baseURLField.placeholderString = AppConfig.defaultSub2APIBaseURL
        accountIDField.placeholderString = String(AppConfig.defaultSub2APIAccountID)
        deepSeekTotalQuotaField.placeholderString = quotaText(
            AppConfig.defaultDeepSeekTotalQuota
        )
        deepSeekTotalQuotaField.setAccessibilityLabel("DeepSeek 总额度")
        deepSeekTotalQuotaField.toolTip = "用于 DeepSeek 进度条，按主余额币种计算；默认 100"
    }

    private func configureSwitches() {
        let switches: [(NSSwitch, String)] = [
            (deepSeekVisibilitySwitch, "显示 DeepSeek"),
            (miniMaxVisibilitySwitch, "显示 MiniMax"),
            (sub2APIVisibilitySwitch, "显示 Sub2API"),
            (codexStyleSwitch, "使用 Codex 样式"),
        ]
        for (toggle, label) in switches {
            toggle.translatesAutoresizingMaskIntoConstraints = false
            toggle.controlSize = .regular
            toggle.setAccessibilityLabel(label)
            toggle.setContentHuggingPriority(.required, for: .horizontal)
            toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
            toggle.target = self
            toggle.action = #selector(displaySettingChanged(_:))
        }
    }

    private func configureStatusBarModeControl() {
        statusBarModeControl.translatesAutoresizingMaskIntoConstraints = false
        statusBarModeControl.target = self
        statusBarModeControl.action = #selector(displaySettingChanged(_:))
        statusBarModeControl.setAccessibilityLabel("状态栏显示模式")
        statusBarModeControl.setContentHuggingPriority(.required, for: .horizontal)
        statusBarModeControl.setContentCompressionResistancePriority(
            .required,
            for: .horizontal
        )
    }

    private func fieldGroup(
        title: String,
        hint: String,
        field: NSTextField
    ) -> NSView {
        let titleLabel = UI.label(
            title,
            size: 12,
            weight: .medium,
            color: .secondaryLabelColor
        )
        let hintLabel = UI.label(hint, size: 11, color: .tertiaryLabelColor)
        hintLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let header = UI.hstack(
            [titleLabel, UI.spacer(), hintLabel],
            spacing: 8
        )
        return UI.vstack([header, field], spacing: 6, alignment: .width)
    }

    private func keyHint(environmentName: String) -> String {
        store.environmentHasKey(environmentName)
            ? "环境变量已配置 · 留空使用"
            : "仅保存在本机"
    }

    private func statusBarSegment(for mode: StatusBarMode) -> Int {
        switch mode {
        case .numbers: return 0
        case .rings: return 1
        case .whiteRings: return 2
        case .iconOnly: return 3
        }
    }

    private func statusBarMode(for segment: Int) -> StatusBarMode {
        switch segment {
        case 1: return .rings
        case 2: return .whiteRings
        case 3: return .iconOnly
        default: return .numbers
        }
    }

    private func quotaText(_ value: Double) -> String {
        String(format: "%.10g", value)
    }

    private func reloadFields() {
        let config = store.config
        deepSeekField.stringValue = config.deepseekAPIKey
        miniMaxField.stringValue = config.minimaxAPIKey
        sub2APIKeyField.stringValue = config.sub2apiAdminKey
        baseURLField.stringValue = config.sub2apiBaseURL
        accountIDField.stringValue = String(config.sub2apiAccountID)
        deepSeekTotalQuotaField.stringValue = quotaText(config.deepseekTotalQuota)

        deepSeekVisibilitySwitch.state = config.showDeepSeek ? .on : .off
        miniMaxVisibilitySwitch.state = config.showMiniMax ? .on : .off
        sub2APIVisibilitySwitch.state = config.showSub2API ? .on : .off
        codexStyleSwitch.state = config.sub2apiCodexStyle ? .on : .off
        statusBarModeControl.selectedSegment = statusBarSegment(for: config.statusBarMode)
        setStatus("", color: .secondaryLabelColor)
    }

    @objc private func displaySettingChanged(_ sender: NSControl) {
        if !statusLabel.stringValue.isEmpty {
            setStatus("", color: .secondaryLabelColor)
        }
    }

    @objc private func savePressed() {
        let deepSeekKey = deepSeekField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let miniMaxKey = miniMaxField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let sub2APIKey = sub2APIKeyField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var baseURL = baseURLField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while baseURL.hasSuffix("/") { baseURL.removeLast() }
        let accountText = accountIDField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let totalText = deepSeekTotalQuotaField.stringValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")

        guard let deepSeekTotalQuota = Double(totalText),
              deepSeekTotalQuota.isFinite,
              deepSeekTotalQuota > 0 else {
            setStatus("DeepSeek 总额度必须是大于 0 的数字", color: .systemRed)
            return
        }
        guard let accountID = Int(accountText), accountID > 0 else {
            setStatus("OpenAI 账号 ID 必须是正整数", color: .systemRed)
            return
        }
        do {
            _ = try QuotaAPI.sub2APIURL(baseURL: baseURL, accountID: accountID)
        } catch {
            setStatus(
                "Sub2API 服务地址无效，需以 https:// 开头",
                color: .systemRed
            )
            return
        }

        var config = store.config
        config.deepseekAPIKey = deepSeekKey
        config.minimaxAPIKey = miniMaxKey
        config.sub2apiAdminKey = sub2APIKey
        config.sub2apiBaseURL = baseURL
        config.sub2apiAccountID = accountID
        config.didPrompt = true
        config.showDeepSeek = deepSeekVisibilitySwitch.state == .on
        config.showMiniMax = miniMaxVisibilitySwitch.state == .on
        config.showSub2API = sub2APIVisibilitySwitch.state == .on
        config.sub2apiCodexStyle = codexStyleSwitch.state == .on
        config.statusBarMode = statusBarMode(for: statusBarModeControl.selectedSegment)
        config.deepseekTotalQuota = deepSeekTotalQuota

        do {
            try store.applySettings(config)
            deepSeekField.stringValue = deepSeekKey
            miniMaxField.stringValue = miniMaxKey
            sub2APIKeyField.stringValue = sub2APIKey
            baseURLField.stringValue = baseURL
            accountIDField.stringValue = String(accountID)
            deepSeekTotalQuotaField.stringValue = quotaText(deepSeekTotalQuota)
            let anyVisible = config.showDeepSeek || config.showMiniMax || config.showSub2API
            setStatus(
                anyVisible ? "已保存，正在刷新额度…" : "已保存，当前没有显示的供应商",
                color: .systemGreen
            )
        } catch {
            setStatus("保存失败：\(error.localizedDescription)", color: .systemRed)
        }
    }

    @objc private func cancelPressed() {
        close()
    }

    private func setStatus(_ text: String, color: NSColor) {
        statusLabel.stringValue = text
        statusLabel.textColor = color
        statusLabel.toolTip = text.isEmpty ? nil : text
    }
}

/// The settings document is top-anchored in its scroll view, so its coordinate
/// system needs to be flipped to start at the top instead of the bottom.
private final class FlippedSettingsRootView: NSView {
    override var isFlipped: Bool { true }
}
