import AppKit

final class PopoverViewController: NSViewController {
    private let store: QuotaStore
    private let onOpenSettings: () -> Void
    var onPreferredSizeChange: ((NSSize) -> Void)?

    private var contentStack: NSStackView?
    private var contentConstraints: [NSLayoutConstraint] = []
    private var lastHeight: CGFloat = 0

    init(
        store: QuotaStore,
        onOpenSettings: @escaping () -> Void
    ) {
        self.store = store
        self.onOpenSettings = onOpenSettings
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadView() {
        let root = NSView(frame: NSRect(
            x: 0,
            y: 0,
            width: Theme.width,
            height: 220
        ))
        root.translatesAutoresizingMaskIntoConstraints = false
        root.widthAnchor.constraint(equalToConstant: Theme.width).isActive = true
        view = root
        render()
    }

    var preferredSize: NSSize {
        guard let contentStack else {
            return NSSize(width: Theme.width, height: 180)
        }
        view.layoutSubtreeIfNeeded()
        let height = ceil(contentStack.fittingSize.height + Theme.outerPadding * 2)
        return NSSize(width: Theme.width, height: max(120, height))
    }

    func reloadFromStore() {
        guard isViewLoaded else { return }
        render()
    }

    @objc private func refreshAllPressed() {
        store.refreshAll()
    }

    @objc private func settingsPressed() {
        onOpenSettings()
    }

    @objc private func resetCreditsPressed() {
        store.queryResetCredits()
    }

    // MARK: - Layout

    private func render() {
        if let old = contentStack {
            NSLayoutConstraint.deactivate(contentConstraints)
            old.removeFromSuperview()
            contentConstraints = []
        }

        let stack = UI.vstack(
            [
                actionsRow(),
                deepSeekTile(),
                miniMaxTile(),
                sub2APITile(),
            ],
            spacing: 5,
            alignment: .width
        )
        view.addSubview(stack)
        contentConstraints = [
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Theme.outerPadding),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Theme.outerPadding),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: Theme.outerPadding),
        ]
        NSLayoutConstraint.activate(contentConstraints)
        contentStack = stack

        view.layoutSubtreeIfNeeded()
        let size = preferredSize
        if abs(size.height - lastHeight) > 0.25 {
            lastHeight = size.height
            onPreferredSizeChange?(size)
        }
    }

    /// Only two global actions live outside the data tiles. They sit at the top
    /// right so they never interrupt the top-to-bottom scan of the three values.
    private func actionsRow() -> NSView {
        let refreshTip = store.latestSuccess.map {
            "刷新全部 · \(Format.updated($0))"
        } ?? "刷新全部"
        let refresh = GlassButton.icon(
            symbol: "arrow.clockwise",
            tooltip: refreshTip,
            accessibilityLabel: "刷新全部",
            loading: store.anyLoading,
            target: self,
            action: #selector(refreshAllPressed)
        )
        let settings = GlassButton.icon(
            symbol: "gearshape",
            tooltip: "设置",
            target: self,
            action: #selector(settingsPressed)
        )
        return UI.hstack([UI.spacer(), refresh, settings], spacing: 4)
    }

    // MARK: - DeepSeek

    private func deepSeekTile() -> NSView {
        let state = store.deepseek
        let tint = Theme.deepSeek.withAlphaComponent(0.09)

        guard let snapshot = state.value else {
            return statusTile(
                name: "DeepSeek",
                state: state,
                tint: tint,
                loadingText: "查询中…"
            )
        }

        let primaryIndex = snapshot.balances.firstIndex(where: { $0.currency == "CNY" }) ?? 0
        let primary = snapshot.balances[primaryIndex]
        let amount = UI.label(
            Format.balanceAmount(primary.total, currency: primary.currency),
            size: 18.5,
            weight: .semibold,
            monospacedDigits: true
        )
        let currency = UI.label(
            primary.currency,
            size: 8.2,
            weight: .medium,
            color: .secondaryLabelColor
        )
        amount.setContentCompressionResistancePriority(.required, for: .horizontal)
        currency.setContentCompressionResistancePriority(.required, for: .horizontal)
        let primaryRow = UI.hstack([amount, currency], spacing: 3, alignment: .lastBaseline)

        var secondaryParts = snapshot.balances.enumerated()
            .filter { $0.offset != primaryIndex }
            .map { Format.balanceWithCode($0.element) }
        if !snapshot.isAvailable {
            secondaryParts.append("不可用")
        }
        var valueRows: [NSView] = [primaryRow]
        if !secondaryParts.isEmpty {
            let secondary = UI.label(
                secondaryParts.joined(separator: " · "),
                size: 9.1,
                color: snapshot.isAvailable ? .secondaryLabelColor : Theme.warning,
                monospacedDigits: true
            )
            secondary.alignment = .right
            valueRows.append(secondary)
        }

        let valueStack = UI.vstack(valueRows, spacing: 0, alignment: .trailing)
        let row = UI.hstack(
            [providerName("DeepSeek"), UI.spacer(), valueStack],
            spacing: 6
        )

        var rows: [NSView] = [row]
        if let error = state.error {
            rows.append(UI.errorLabel(error))
        }
        let content = UI.vstack(rows, spacing: 3, alignment: .width)
        content.edgeInsets = Theme.tileInsets
        return glassTile(content, tint: tint)
    }

    // MARK: - MiniMax

    private func miniMaxTile() -> NSView {
        let state = store.minimax
        let tint = Theme.miniMax.withAlphaComponent(0.10)

        guard let weekly = state.value else {
            return statusTile(
                name: "MiniMax",
                state: state,
                tint: tint,
                loadingText: "查询中…"
            )
        }

        var rows: [NSView] = [
            weeklyTopRow(name: "MiniMax", weekly: weekly),
            resetRow(weekly.resetAt),
        ]
        if let error = state.error {
            rows.append(UI.errorLabel(error))
        }
        let content = UI.vstack(rows, spacing: 2, alignment: .width)
        content.edgeInsets = Theme.tileInsets
        return glassTile(content, tint: tint)
    }

    // MARK: - Sub2API

    private func sub2APITile() -> NSView {
        let state = store.sub2api
        let reset = store.resetCredits
        let tint = Theme.sub2API.withAlphaComponent(0.10)

        let countText = reset.info?.availableCount.map(String.init) ?? "—"
        let resetTitle = reset.isLoading ? "查询中…" : "查询重置卡 · \(countText)"
        let resetEnabled = store.sub2APIKey != nil
            && !reset.isLoading
            && !state.isLoading
        let resetButton = GlassButton.text(
            resetTitle,
            tooltip: resetButtonTooltip(),
            enabled: resetEnabled,
            target: self,
            action: #selector(resetCreditsPressed)
        )

        var rows: [NSView] = []
        var warnings: [String] = []

        if let weekly = state.value?.weekly {
            rows.append(weeklyTopRow(name: "Sub2API", weekly: weekly))
            rows.append(
                UI.hstack(
                    [resetDateLabel(weekly.resetAt), UI.spacer(), resetButton],
                    spacing: 6
                )
            )
            if let error = state.error { warnings.append(error) }
        } else {
            rows.append(providerName("Sub2API"))
            if state.isLoading {
                rows.append(loadingLabel())
            } else if let error = state.error {
                warnings.append(error)
            }
            rows.append(UI.hstack([UI.spacer(), resetButton], spacing: 0))
        }

        if let error = reset.error, !warnings.contains(error) {
            warnings.append(error)
        }
        for warning in warnings {
            rows.append(UI.errorLabel(warning))
        }

        let content = UI.vstack(rows, spacing: 2, alignment: .width)
        content.edgeInsets = Theme.tileInsets
        return glassTile(content, tint: tint)
    }

    private func resetButtonTooltip() -> String {
        var parts = ["只读查询重置卡，不会消耗卡片"]
        if let info = store.resetCredits.info {
            if let count = info.availableCount {
                parts.append("当前 \(count) 张可用")
            }
            if let expiry = info.earliestExpiry, (info.availableCount ?? 0) > 0 {
                parts.append("最早到期 \(Format.resetDate(expiry))")
            }
        }
        if let error = store.resetCredits.error {
            parts.append("上次查询失败：\(error)")
        }
        return parts.joined(separator: "；")
    }

    // MARK: - Shared pieces

    private func weeklyTopRow(name: String, weekly: WeeklyQuota) -> NSView {
        let percent = UI.label(
            Format.percent(weekly.remainingPercent),
            size: 18.5,
            weight: .semibold,
            monospacedDigits: true
        )
        percent.setContentCompressionResistancePriority(.required, for: .horizontal)
        let caption = UI.label(
            "周剩余",
            size: 8.5,
            weight: .medium,
            color: .secondaryLabelColor
        )
        caption.setContentCompressionResistancePriority(.required, for: .horizontal)
        let value = UI.hstack([percent, caption], spacing: 3, alignment: .lastBaseline)
        return UI.hstack([providerName(name), UI.spacer(), value], spacing: 6)
    }

    private func resetRow(_ resetAt: Date?) -> NSView {
        UI.hstack([resetDateLabel(resetAt), UI.spacer()], spacing: 0)
    }

    private func resetDateLabel(_ resetAt: Date?) -> NSTextField {
        let text = resetAt.map { "\(Format.resetDate($0)) 重置" } ?? "重置时间未知"
        let label = UI.label(
            text,
            size: 9.2,
            color: resetAt == nil ? .tertiaryLabelColor : .secondaryLabelColor
        )
        label.toolTip = resetAt == nil
            ? nil
            : "重置时间按本机时区显示"
        return label
    }

    private func providerName(_ name: String) -> NSTextField {
        let label = UI.label(name, size: 11.5, weight: .semibold)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func loadingLabel() -> NSTextField {
        UI.label("查询中…", size: 9.2, color: .secondaryLabelColor)
    }

    private func statusTile(
        name: String,
        state: ProviderState<WeeklyQuota>,
        tint: NSColor,
        loadingText: String
    ) -> NSView {
        var rows: [NSView] = [providerName(name)]
        if state.isLoading {
            rows.append(UI.label(loadingText, size: 9.2, color: .secondaryLabelColor))
        } else if let error = state.error {
            rows.append(UI.errorLabel(error))
        }
        let content = UI.vstack(rows, spacing: 1, alignment: .width)
        content.edgeInsets = Theme.tileInsets
        return glassTile(content, tint: tint)
    }

    private func statusTile(
        name: String,
        state: ProviderState<DeepSeekSnapshot>,
        tint: NSColor,
        loadingText: String
    ) -> NSView {
        var rows: [NSView] = [providerName(name)]
        if state.isLoading {
            rows.append(UI.label(loadingText, size: 9.2, color: .secondaryLabelColor))
        } else if let error = state.error {
            rows.append(UI.errorLabel(error))
        }
        let content = UI.vstack(rows, spacing: 1, alignment: .width)
        content.edgeInsets = Theme.tileInsets
        return glassTile(content, tint: tint)
    }

    private func glassTile(_ content: NSView, tint: NSColor) -> NSGlassEffectView {
        let glass = NSGlassEffectView()
        glass.translatesAutoresizingMaskIntoConstraints = false
        glass.style = .regular
        glass.cornerRadius = Theme.tileRadius
        glass.tintColor = tint
        glass.contentView = content
        return glass
    }
}
