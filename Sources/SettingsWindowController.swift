import AppKit

final class SettingsWindowController: NSWindowController {
    private let store: QuotaStore
    private let deepSeekField = NSSecureTextField()
    private let miniMaxField = NSSecureTextField()
    private let sub2APIKeyField = NSSecureTextField()
    private let baseURLField = NSTextField()
    private let accountIDField = NSTextField()
    private let statusLabel = UI.label(
        "",
        size: 11,
        color: .secondaryLabelColor
    )

    init(store: QuotaStore) {
        self.store = store
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 540),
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

        let credentials = UI.vstack(
            [
                UI.label("API 凭据", size: 15, weight: .semibold),
                UI.label(
                    "密钥只保存在本机 \(store.configFileDisplayPath)（权限 0600），不会写入日志，也不会发送到这三个接口之外。",
                    size: 11,
                    color: .tertiaryLabelColor,
                    wraps: true
                ),
                fieldGroup(
                    title: "DeepSeek API Key",
                    hint: store.environmentHasKey("DEEPSEEK_API_KEY")
                        ? "环境变量已配置 · 留空使用"
                        : "仅保存在本机",
                    field: deepSeekField
                ),
                fieldGroup(
                    title: "MiniMax API Key",
                    hint: store.environmentHasKey("MINIMAX_API_KEY")
                        ? "环境变量已配置 · 留空使用"
                        : "仅保存在本机",
                    field: miniMaxField
                ),
                fieldGroup(
                    title: "Sub2API Admin Key",
                    hint: store.environmentHasKey("SUB2API_ADMIN_KEY")
                        ? "环境变量已配置 · 留空使用"
                        : "仅保存在本机",
                    field: sub2APIKeyField
                ),
            ],
            spacing: 11,
            alignment: .width
        )

        let service = UI.vstack(
            [
                UI.label("Sub2API 服务", size: 15, weight: .semibold),
                fieldGroup(
                    title: "服务地址",
                    hint: "默认 \(AppConfig.defaultSub2APIBaseURL)",
                    field: baseURLField
                ),
                fieldGroup(
                    title: "OpenAI 账号 ID",
                    hint: "默认 \(AppConfig.defaultSub2APIAccountID)",
                    field: accountIDField
                ),
                UI.label(
                    "“查询重置卡”只 GET 同一额度地址，不会调用消耗重置卡的接口。",
                    size: 11,
                    color: .tertiaryLabelColor,
                    wraps: true
                ),
            ],
            spacing: 11,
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
        let footer = UI.hstack(
            [statusLabel, UI.spacer(), cancel, save],
            spacing: 8
        )

        let stack = UI.vstack(
            [credentials, UI.hairline(), service, footer],
            spacing: 16,
            alignment: .width
        )
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 540, height: 540))
        window?.contentView = root
        root.widthAnchor.constraint(equalToConstant: 540).isActive = true
        root.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 22),
        ])
        root.layoutSubtreeIfNeeded()
        let height = ceil(stack.fittingSize.height + 44)
        window?.setContentSize(NSSize(width: 540, height: height))
    }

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
        for field in [baseURLField, accountIDField] {
            field.translatesAutoresizingMaskIntoConstraints = false
            field.font = .systemFont(ofSize: 13)
            field.bezelStyle = .roundedBezel
        }
        baseURLField.placeholderString = AppConfig.defaultSub2APIBaseURL
        accountIDField.placeholderString = String(AppConfig.defaultSub2APIAccountID)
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
        return UI.vstack([header, field], spacing: 5, alignment: .width)
    }

    private func reloadFields() {
        let config = store.config
        deepSeekField.stringValue = config.deepseekAPIKey
        miniMaxField.stringValue = config.minimaxAPIKey
        sub2APIKeyField.stringValue = config.sub2apiAdminKey
        baseURLField.stringValue = config.sub2apiBaseURL
        accountIDField.stringValue = String(config.sub2apiAccountID)
        setStatus("", color: .secondaryLabelColor)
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

        do {
            try store.applySettings(config)
            deepSeekField.stringValue = deepSeekKey
            miniMaxField.stringValue = miniMaxKey
            sub2APIKeyField.stringValue = sub2APIKey
            baseURLField.stringValue = baseURL
            accountIDField.stringValue = String(accountID)
            setStatus("已保存，正在刷新额度…", color: .systemGreen)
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
