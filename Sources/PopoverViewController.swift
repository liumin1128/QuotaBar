import AppKit

/// Everything the panel draws, captured from the store at render time.
/// Rendering from a snapshot keeps the view testable without live network data.
struct PopoverSnapshot {
    var deepseek: ProviderState<DeepSeekSnapshot>
    var minimax: ProviderState<WeeklyQuota>
    var sub2api: ProviderState<Sub2APIQuota>
    var resetCredits: ResetCreditsState
    var anyLoading: Bool
    var latestSuccess: Date?
    var hasSub2APIKey: Bool

    init(
        deepseek: ProviderState<DeepSeekSnapshot>,
        minimax: ProviderState<WeeklyQuota>,
        sub2api: ProviderState<Sub2APIQuota>,
        resetCredits: ResetCreditsState,
        anyLoading: Bool,
        latestSuccess: Date?,
        hasSub2APIKey: Bool
    ) {
        self.deepseek = deepseek
        self.minimax = minimax
        self.sub2api = sub2api
        self.resetCredits = resetCredits
        self.anyLoading = anyLoading
        self.latestSuccess = latestSuccess
        self.hasSub2APIKey = hasSub2APIKey
    }

    @MainActor
    init(store: QuotaStore) {
        deepseek = store.deepseek
        minimax = store.minimax
        sub2api = store.sub2api
        resetCredits = store.resetCredits
        anyLoading = store.anyLoading
        latestSuccess = store.latestSuccess
        hasSub2APIKey = store.sub2APIKey != nil
    }
}

extension PopoverSnapshot {
    static let blank = PopoverSnapshot(
        deepseek: ProviderState<DeepSeekSnapshot>(),
        minimax: ProviderState<WeeklyQuota>(),
        sub2api: ProviderState<Sub2APIQuota>(),
        resetCredits: ResetCreditsState(),
        anyLoading: false,
        latestSuccess: nil,
        hasSub2APIKey: false
    )
}

struct PopoverActions {
    var refresh: () -> Void
    var openSettings: () -> Void
    var queryResetCredits: () -> Void
}

final class PopoverViewController: NSViewController {
    private let store: QuotaStore?
    private let fixedSnapshot: PopoverSnapshot?
    private let actions: PopoverActions
    var onPreferredSizeChange: ((NSSize) -> Void)?

    private var contentStack: NSStackView?
    private var contentConstraints: [NSLayoutConstraint] = []
    private var lastHeight: CGFloat = 0

    init(
        store: QuotaStore,
        onOpenSettings: @escaping () -> Void
    ) {
        self.store = store
        self.fixedSnapshot = nil
        self.actions = PopoverActions(
            refresh: { [weak store] in store?.refreshAll() },
            openSettings: onOpenSettings,
            queryResetCredits: { [weak store] in store?.queryResetCredits() }
        )
        super.init(nibName: nil, bundle: nil)
    }

    /// Renders a fixed snapshot; used by previews and tests without a store.
    init(snapshot: PopoverSnapshot, actions: PopoverActions) {
        self.store = nil
        self.fixedSnapshot = snapshot
        self.actions = actions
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
            height: 260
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
        actions.refresh()
    }

    @objc private func settingsPressed() {
        actions.openSettings()
    }

    @objc private func resetCreditsPressed() {
        actions.queryResetCredits()
    }

    private var snapshot: PopoverSnapshot {
        if let store { return PopoverSnapshot(store: store) }
        return fixedSnapshot ?? .blank
    }

    // MARK: - Layout

    private func render() {
        if let old = contentStack {
            NSLayoutConstraint.deactivate(contentConstraints)
            old.removeFromSuperview()
            contentConstraints = []
        }

        let state = snapshot
        let stack = UI.vstack(
            [
                headerRow(state),
                UI.vstack(
                    [
                        deepSeekCard(state),
                        miniMaxCard(state),
                        sub2APICard(state),
                    ],
                    spacing: Theme.tileSpacing
                ),
            ],
            spacing: Theme.tileSpacing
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

    /// Title and status on the left, the two global actions on the right, so
    /// the actions never interrupt the top-to-bottom scan of the three cards.
    private func headerRow(_ state: PopoverSnapshot) -> NSView {
        let refreshTip = state.latestSuccess.map {
            "刷新全部 · \(Format.updated($0))"
        } ?? "刷新全部"
        let refresh = ChipButton.icon(
            symbol: "arrow.clockwise",
            tooltip: refreshTip,
            accessibilityLabel: "刷新全部",
            loading: state.anyLoading,
            target: self,
            action: #selector(refreshAllPressed)
        )
        let settings = ChipButton.icon(
            symbol: "gearshape",
            tooltip: "设置",
            target: self,
            action: #selector(settingsPressed)
        )

        let dot = DotView(color: statusColor(state))
        dot.toolTip = statusTooltip(state)
        let title = UI.label("额度条", size: 12.5, weight: .semibold)
        let caption = UI.label(
            Format.updated(state.latestSuccess),
            size: 9.5,
            color: .secondaryLabelColor
        )
        let titleStack = UI.vstack([title, caption], spacing: 1, alignment: .leading)
        let identity = UI.hstack([dot, titleStack], spacing: 7, alignment: .centerY)

        return UI.hstack([identity, UI.spacer(), refresh, settings], spacing: 6)
    }

    private func statusColor(_ state: PopoverSnapshot) -> NSColor {
        if state.anyLoading { return .systemGray }
        let errors = [state.deepseek.error, state.minimax.error, state.sub2api.error]
            .compactMap { $0 }
        let complete = state.deepseek.value != nil
            && state.minimax.value != nil
            && state.sub2api.value != nil
        if !errors.isEmpty || !complete { return .systemOrange }
        return .systemGreen
    }

    private func statusTooltip(_ state: PopoverSnapshot) -> String {
        if state.anyLoading { return "正在查询" }
        let errors = [state.deepseek.error, state.minimax.error, state.sub2api.error]
            .compactMap { $0 }
        if let first = errors.first { return "有查询失败：\(first)" }
        let complete = state.deepseek.value != nil
            && state.minimax.value != nil
            && state.sub2api.value != nil
        return complete ? "三个平台均查询成功" : "尚有平台未配置"
    }

    // MARK: - DeepSeek

    private func deepSeekCard(_ state: PopoverSnapshot) -> NSView {
        let provider = state.deepseek
        let palette = Theme.deepSeek

        guard let snapshot = provider.value else {
            return statusCard(
                name: "DeepSeek",
                palette: palette,
                isLoading: provider.isLoading,
                error: provider.error
            )
        }

        let primaryIndex = snapshot.balances.firstIndex(where: { $0.currency == "CNY" }) ?? 0
        let primary = snapshot.balances[primaryIndex]
        let amount = UI.valueLabel(
            Format.balanceAmount(primary.total, currency: primary.currency)
        )
        let currency = UI.label(
            primary.currency,
            size: 8.5,
            weight: .semibold,
            color: palette.accentText
        )
        currency.setContentCompressionResistancePriority(.required, for: .horizontal)
        let headline = UI.hstack([amount, currency], spacing: 3, alignment: .lastBaseline)

        var secondaryParts = snapshot.balances.enumerated()
            .filter { $0.offset != primaryIndex }
            .map { Format.balanceWithCode($0.element) }
        if !snapshot.isAvailable {
            secondaryParts.append("不可用")
        }
        let footnote = UI.label(
            secondaryParts.joined(separator: " · "),
            size: 9.5,
            color: snapshot.isAvailable ? .secondaryLabelColor : Theme.warning,
            monospacedDigits: true
        )
        footnote.alignment = .right

        return makeCard(
            palette: palette,
            parts: CardParts(
                name: "DeepSeek",
                headline: headline,
                meta: subline("账户余额", symbol: "wallet.bifold", palette: palette),
                trailing: nil,
                footnote: footnote,
                errors: provider.error.map { [$0] } ?? [],
                fraction: nil
            )
        )
    }

    // MARK: - MiniMax

    private func miniMaxCard(_ state: PopoverSnapshot) -> NSView {
        let provider = state.minimax
        let palette = Theme.miniMax

        guard let weekly = provider.value else {
            return statusCard(
                name: "MiniMax",
                palette: palette,
                isLoading: provider.isLoading,
                error: provider.error
            )
        }

        return makeCard(
            palette: palette,
            parts: CardParts(
                name: "MiniMax",
                headline: weeklyHeadline(weekly, palette: palette),
                meta: resetDateLabel(weekly.resetAt, palette: palette),
                trailing: nil,
                footnote: nil,
                errors: provider.error.map { [$0] } ?? [],
                fraction: meterFraction(weekly)
            )
        )
    }

    // MARK: - Sub2API

    private func sub2APICard(_ state: PopoverSnapshot) -> NSView {
        let provider = state.sub2api
        let reset = state.resetCredits
        let palette = Theme.sub2API

        let countText = reset.info?.availableCount.map(String.init) ?? "—"
        let resetTitle = reset.isLoading ? "查询中…" : "查询重置卡 · \(countText)"
        let resetEnabled = state.hasSub2APIKey
            && !reset.isLoading
            && !provider.isLoading
        let resetButton = ChipButton.text(
            resetTitle,
            symbol: "creditcard",
            tooltip: resetButtonTooltip(state),
            enabled: resetEnabled,
            target: self,
            action: #selector(resetCreditsPressed)
        )
        resetButton.tint = palette.accentText

        if let weekly = provider.value?.weekly {
            var errors: [String] = []
            if let error = provider.error { errors.append(error) }
            return makeCard(
                palette: palette,
                parts: CardParts(
                    name: "Sub2API",
                    headline: weeklyHeadline(weekly, palette: palette),
                    meta: resetDateLabel(weekly.resetAt, palette: palette),
                    trailing: resetButton,
                    footnote: nil,
                    errors: errors,
                    fraction: meterFraction(weekly)
                )
            )
        }

        return statusCard(
            name: "Sub2API",
            palette: palette,
            isLoading: provider.isLoading,
            error: provider.error,
            extraRows: [UI.hstack([UI.spacer(), resetButton], spacing: 0)]
        )
    }

    private func resetButtonTooltip(_ state: PopoverSnapshot) -> String {
        var parts = ["只读查询重置卡，不会消耗卡片"]
        if let info = state.resetCredits.info {
            if let count = info.availableCount {
                parts.append("当前 \(count) 张可用")
            }
            if let expiry = info.earliestExpiry, (info.availableCount ?? 0) > 0 {
                parts.append("最早到期 \(Format.resetDate(expiry))")
            }
        }
        if let error = state.resetCredits.error {
            parts.append("上次查询失败：\(error)")
        }
        return parts.joined(separator: "；")
    }

    // MARK: - Card composition

    private struct CardParts {
        let name: String
        /// Primary value with its unit caption.
        let headline: NSView
        /// Footnote with a leading icon: reset time or balance label.
        let meta: NSView
        /// Right-hand control, when the card has one.
        let trailing: NSView?
        /// Right-hand secondary value, when the card has one.
        let footnote: NSView?
        let errors: [String]
        let fraction: CGFloat?
    }

    private func makeCard(palette: Theme.Palette, parts: CardParts) -> NSView {
        var rows: [NSView] = [
            UI.hstack(
                [providerName(parts.name), UI.spacer(), parts.headline],
                spacing: 6
            )
        ]
        var second: [NSView] = [parts.meta, UI.spacer()]
        if let right = parts.trailing ?? parts.footnote { second.append(right) }
        rows.append(UI.hstack(second, spacing: 6))

        for error in parts.errors {
            rows.append(UI.errorLabel(error))
        }

        let content = UI.vstack(rows, spacing: 3)
        var insets = Theme.tileInsets
        if parts.fraction != nil {
            insets.bottom += Theme.meterHeight
        }
        // The logo is one block and all the text is another: centre them on the
        // same horizontal line, whatever rows the text block happens to have.
        let body = UI.hstack(
            [
                LogoTileView(palette: palette, accessibilityLabel: "\(parts.name) 标识"),
                content,
            ],
            spacing: 9,
            alignment: .centerY
        )
        return CardView(
            palette: palette,
            fraction: parts.fraction,
            insets: insets,
            content: body
        )
    }

    private func weeklyHeadline(_ weekly: WeeklyQuota, palette: Theme.Palette) -> NSView {
        let percent = UI.valueLabel(Format.percent(weekly.remainingPercent))
        // A low quota turns the number, its caption and the meter to the warning colour.
        let low = weekly.remainingPercent <= Theme.lowQuotaThreshold
        if low { percent.textColor = Theme.warning }
        let caption = UI.label(
            "周剩余",
            size: 8.5,
            weight: .semibold,
            color: low ? Theme.warning : palette.accentText
        )
        caption.setContentCompressionResistancePriority(.required, for: .horizontal)
        return UI.hstack([percent, caption], spacing: 3, alignment: .lastBaseline)
    }

    private func meterFraction(_ weekly: WeeklyQuota) -> CGFloat {
        CGFloat(min(100, max(0, weekly.remainingPercent)) / 100)
    }

    private func resetDateLabel(_ resetAt: Date?, palette: Theme.Palette) -> NSView {
        let text = resetAt.map { "\(Format.resetDate($0)) 重置" } ?? "重置时间未知"
        let label = UI.label(
            text,
            size: 9.5,
            color: resetAt == nil ? .tertiaryLabelColor : .secondaryLabelColor
        )
        label.toolTip = resetAt == nil
            ? nil
            : "重置时间按本机时区显示"
        return UI.hstack(
            [UI.symbol("clock", color: palette.accentText), label],
            spacing: 4
        )
    }

    private func providerName(_ name: String) -> NSTextField {
        let label = UI.label(name, size: 12.5, weight: .semibold)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func subline(_ text: String, symbol: String, palette: Theme.Palette) -> NSView {
        UI.hstack(
            [UI.symbol(symbol, color: palette.accentText), UI.label(text, size: 9.5, color: .secondaryLabelColor)],
            spacing: 4
        )
    }

    private func loadingLabel() -> NSTextField {
        UI.label("查询中…", size: 9.5, color: .secondaryLabelColor)
    }

    private func statusCard(
        name: String,
        palette: Theme.Palette,
        isLoading: Bool,
        error: String?,
        extraRows: [NSView] = []
    ) -> NSView {
        var rows: [NSView] = [providerName(name)]
        if isLoading {
            rows.append(loadingLabel())
        } else if let error {
            rows.append(UI.errorLabel(error))
        }
        rows += extraRows

        let body = UI.hstack(
            [
                LogoTileView(palette: palette, accessibilityLabel: "\(name) 标识"),
                UI.vstack(rows, spacing: 3),
            ],
            spacing: 9,
            alignment: .centerY
        )

        return CardView(
            palette: palette,
            fraction: nil,
            insets: Theme.tileInsets,
            content: body
        )
    }
}
