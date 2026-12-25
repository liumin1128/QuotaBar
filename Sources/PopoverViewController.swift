import AppKit

/// Everything the panel draws, captured from the store at render time.
/// Rendering from a snapshot keeps the view testable without live network data.
struct PopoverSnapshot {
    var deepseek: ProviderState<DeepSeekSnapshot>
    var minimax: ProviderState<WeeklyQuota>
    var sub2api: ProviderState<Sub2APIQuota>
    var resetCredits: ResetCreditsState
    var hasSub2APIKey: Bool
    var showDeepSeek: Bool
    var showMiniMax: Bool
    var showSub2API: Bool
    var sub2apiCodexStyle: Bool
    var deepseekTotalQuota: Double

    init(
        deepseek: ProviderState<DeepSeekSnapshot>,
        minimax: ProviderState<WeeklyQuota>,
        sub2api: ProviderState<Sub2APIQuota>,
        resetCredits: ResetCreditsState,
        hasSub2APIKey: Bool,
        showDeepSeek: Bool = true,
        showMiniMax: Bool = true,
        showSub2API: Bool = true,
        sub2apiCodexStyle: Bool = false,
        deepseekTotalQuota: Double = AppConfig.defaultDeepSeekTotalQuota
    ) {
        self.deepseek = deepseek
        self.minimax = minimax
        self.sub2api = sub2api
        self.resetCredits = resetCredits
        self.hasSub2APIKey = hasSub2APIKey
        self.showDeepSeek = showDeepSeek
        self.showMiniMax = showMiniMax
        self.showSub2API = showSub2API
        self.sub2apiCodexStyle = sub2apiCodexStyle
        self.deepseekTotalQuota = deepseekTotalQuota
    }

    @MainActor
    init(store: QuotaStore) {
        deepseek = store.deepseek
        minimax = store.minimax
        sub2api = store.sub2api
        resetCredits = store.resetCredits
        hasSub2APIKey = store.sub2APIKey != nil
        showDeepSeek = store.config.showDeepSeek
        showMiniMax = store.config.showMiniMax
        showSub2API = store.config.showSub2API
        sub2apiCodexStyle = store.config.sub2apiCodexStyle
        deepseekTotalQuota = store.config.deepseekTotalQuota
    }

    var anyLoading: Bool {
        (showDeepSeek && deepseek.isLoading)
            || (showMiniMax && minimax.isLoading)
            || (showSub2API && (sub2api.isLoading || resetCredits.isLoading))
    }

    var latestSuccess: Date? {
        var dates: [Date] = []
        if showDeepSeek, let date = deepseek.lastSuccess { dates.append(date) }
        if showMiniMax, let date = minimax.lastSuccess { dates.append(date) }
        if showSub2API {
            if let date = sub2api.lastSuccess { dates.append(date) }
            if let date = resetCredits.lastSuccess { dates.append(date) }
        }
        return dates.max()
    }
}

extension PopoverSnapshot {
    static let blank = PopoverSnapshot(
        deepseek: ProviderState<DeepSeekSnapshot>(),
        minimax: ProviderState<WeeklyQuota>(),
        sub2api: ProviderState<Sub2APIQuota>(),
        resetCredits: ResetCreditsState(),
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
        let cards: [NSView] = [
            state.showDeepSeek ? deepSeekCard(state) : nil,
            state.showMiniMax ? miniMaxCard(state) : nil,
            state.showSub2API ? sub2APICard(state) : nil,
        ].compactMap { $0 }
        let providers: NSView = cards.isEmpty
            ? emptyProvidersView()
            : UI.vstack(cards, spacing: Theme.tileSpacing)
        let stack = UI.vstack(
            [
                headerRow(state),
                providers,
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
        let title = UI.label("额度条", size: 13.5, weight: .semibold)
        let caption = UI.label(
            Format.updated(state.latestSuccess),
            size: 11,
            color: .secondaryLabelColor
        )
        let titleStack = UI.vstack([title, caption], spacing: 2, alignment: .leading)
        let identity = UI.hstack([dot, titleStack], spacing: 8, alignment: .centerY)

        return UI.hstack([identity, UI.spacer(), refresh, settings], spacing: 8)
    }

    private func statusColor(_ state: PopoverSnapshot) -> NSColor {
        if state.anyLoading { return .systemGray }
        guard visibleProviderCount(state) > 0 else { return .systemGray }
        if !displayedErrors(state).isEmpty || !allProvidersHaveValues(state) {
            return .systemOrange
        }
        return .systemGreen
    }

    private func statusTooltip(_ state: PopoverSnapshot) -> String {
        let count = visibleProviderCount(state)
        guard count > 0 else { return "未显示任何供应商" }
        if state.anyLoading { return "正在查询" }
        if let first = displayedErrors(state).first { return "有查询失败：\(first)" }
        return allProvidersHaveValues(state)
            ? "显示的 \(count) 个平台均查询成功"
            : "尚有平台未配置"
    }

    private func visibleProviderCount(_ state: PopoverSnapshot) -> Int {
        [state.showDeepSeek, state.showMiniMax, state.showSub2API].filter { $0 }.count
    }

    private func displayedErrors(_ state: PopoverSnapshot) -> [String] {
        var errors: [String] = []
        if state.showDeepSeek, let error = state.deepseek.error { errors.append(error) }
        if state.showMiniMax, let error = state.minimax.error { errors.append(error) }
        if state.showSub2API, let error = state.sub2api.error { errors.append(error) }
        return errors
    }

    private func allProvidersHaveValues(_ state: PopoverSnapshot) -> Bool {
        if state.showDeepSeek && state.deepseek.value == nil { return false }
        if state.showMiniMax && state.minimax.value == nil { return false }
        if state.showSub2API && state.sub2api.value == nil { return false }
        return true
    }

    private func emptyProvidersView() -> NSView {
        let title = UI.label("没有显示的供应商", size: 13.5, weight: .semibold)
        let hint = UI.label("在设置中打开开关即可显示", size: 11, color: .secondaryLabelColor)
        let text = UI.vstack([title, hint], spacing: 4, alignment: .centerX)
        let box = NSView()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(text)
        NSLayoutConstraint.activate([
            text.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            text.topAnchor.constraint(equalTo: box.topAnchor, constant: 16),
            text.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -16),
            text.leadingAnchor.constraint(greaterThanOrEqualTo: box.leadingAnchor, constant: 12),
            text.trailingAnchor.constraint(lessThanOrEqualTo: box.trailingAnchor, constant: -12),
        ])
        return box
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

        let primary = snapshot.primaryBalance ?? snapshot.balances[0]
        let amount = UI.valueLabel(
            Format.balanceAmount(primary.total, currency: primary.currency)
        )
        let currency = UI.label(
            primary.currency,
            size: 10,
            weight: .semibold,
            color: palette.accentText
        )
        let unavailable = snapshot.isAvailable ? nil : UI.label(
            "不可用",
            size: 10.5,
            weight: .semibold,
            color: Theme.warning
        )

        return makeCard(
            palette: palette,
            parts: CardParts(
                name: "DeepSeek",
                valueColumn: rightValueColumn(amount, unit: currency, note: unavailable),
                meta: subline("账户余额", symbol: "wallet.bifold", palette: palette),
                errors: provider.error.map { [$0] } ?? [],
                usageFraction: snapshot
                    .usageFraction(totalQuota: state.deepseekTotalQuota)
                    .map { CGFloat($0) }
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
                valueColumn: weeklyValueColumn(weekly, palette: palette),
                meta: resetDateLabel(weekly.resetAt, palette: palette),
                errors: provider.error.map { [$0] } ?? [],
                usageFraction: usageMeterFraction(weekly)
            )
        )
    }

    // MARK: - Sub2API

    private func sub2APICard(_ state: PopoverSnapshot) -> NSView {
        let provider = state.sub2api
        let palette = state.sub2apiCodexStyle ? Theme.codex : Theme.sub2API
        let providerTitle = state.sub2apiCodexStyle ? "OpenAI" : "Sub2API"

        if let weekly = provider.value?.weekly {
            var errors: [String] = []
            if let error = provider.error { errors.append(error) }
            return makeCard(
                palette: palette,
                parts: CardParts(
                    name: providerTitle,
                    valueColumn: weeklyValueColumn(weekly, palette: palette),
                    meta: sub2APIMeta(resetAt: weekly.resetAt, state: state, palette: palette),
                    errors: errors,
                    usageFraction: usageMeterFraction(weekly)
                )
            )
        }

        let showResetContext = state.hasSub2APIKey
            || state.resetCredits.info != nil
            || state.resetCredits.error != nil
            || state.resetCredits.isLoading
        return statusCard(
            name: providerTitle,
            palette: palette,
            isLoading: provider.isLoading,
            error: provider.error,
            meta: showResetContext
                ? sub2APIMeta(resetAt: nil, state: state, palette: palette)
                : nil
        )
    }

    private func sub2APIMeta(
        resetAt: Date?,
        state: PopoverSnapshot,
        palette: Theme.Palette
    ) -> NSView {
        let time = resetDateLabel(resetAt, palette: palette)
        let separator = UI.label("-", size: 11, color: .tertiaryLabelColor)
        let count = resetCreditsButton(state, palette: palette)
        return UI.hstack([time, separator, count], spacing: 5)
    }

    private func resetCreditsButton(
        _ state: PopoverSnapshot,
        palette: Theme.Palette
    ) -> NSButton {
        let reset = state.resetCredits
        let title: String
        if reset.isLoading {
            title = "查询中…"
        } else if let count = reset.info?.availableCount {
            title = "\(count) 张重置卡"
        } else {
            title = "— 张重置卡"
        }
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        let button = NSButton(title: title, target: self, action: #selector(resetCreditsPressed))
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = false
        button.alignment = .left
        button.font = font
        button.attributedTitle = NSAttributedString(
            string: title,
            attributes: [.font: font, .foregroundColor: palette.accentText]
        )
        let enabled = state.hasSub2APIKey && !reset.isLoading && !state.sub2api.isLoading
        button.isEnabled = enabled
        button.alphaValue = enabled ? 1 : 0.55
        button.toolTip = resetButtonTooltip(state)
        button.setAccessibilityLabel("查询重置卡")
        button.setAccessibilityHelp(resetButtonTooltip(state))
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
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
        /// Right-aligned value with its unit below.
        let valueColumn: NSView
        /// Footnote with a leading icon: reset time or balance label.
        let meta: NSView
        let errors: [String]
        let usageFraction: CGFloat?
    }

    private func makeCard(palette: Theme.Palette, parts: CardParts) -> NSView {
        let leftColumn = UI.vstack(
            [providerName(parts.name), parts.meta],
            spacing: 3,
            alignment: .leading
        )
        let mainRow = UI.hstack(
            [leftColumn, UI.spacer(), parts.valueColumn],
            spacing: 8,
            alignment: .top
        )
        var rows: [NSView] = [mainRow]
        for error in parts.errors {
            rows.append(UI.errorLabel(error))
        }

        let content = UI.vstack(rows, spacing: 4)
        var insets = Theme.tileInsets
        if parts.usageFraction != nil {
            insets.bottom += Theme.meterHeight
        }
        // The logo is one block and all the text is another: centre them on the
        // same horizontal line, whatever rows the text block happens to have.
        let body = UI.hstack(
            [
                LogoTileView(palette: palette, accessibilityLabel: logoLabel(palette, name: parts.name)),
                content,
            ],
            spacing: 12,
            alignment: .centerY
        )
        let card = CardView(
            palette: palette,
            usageFraction: parts.usageFraction,
            insets: insets,
            content: body
        )
        if let usage = parts.usageFraction {
            card.toolTip = "底部进度条表示已使用 \(Format.percent(Double(usage) * 100))"
        }
        return card
    }

    private func rightValueColumn(
        _ value: NSTextField,
        unit: NSTextField,
        note: NSTextField? = nil
    ) -> NSView {
        value.alignment = .right
        unit.alignment = .right
        var views: [NSView] = [value, unit]
        if let note {
            note.alignment = .right
            views.append(note)
        }
        return UI.vstack(views, spacing: 2, alignment: .trailing)
    }

    private func logoLabel(_ palette: Theme.Palette, name: String) -> String {
        palette.logo == Theme.codex.logo ? "Codex 标识" : "\(name) 标识"
    }

    private func weeklyValueColumn(_ weekly: WeeklyQuota, palette: Theme.Palette) -> NSView {
        let percent = UI.valueLabel(Format.percent(weekly.remainingPercent))
        // A low quota turns the number, its caption and the meter to the warning colour.
        let low = weekly.remainingPercent <= Theme.lowQuotaThreshold
        if low { percent.textColor = Theme.warning }
        let caption = UI.label(
            "周剩余",
            size: 10,
            weight: .semibold,
            color: low ? Theme.warning : palette.accentText
        )
        return rightValueColumn(percent, unit: caption)
    }

    /// Card meters show the used share while the number above shows remaining.
    private func usageMeterFraction(_ weekly: WeeklyQuota) -> CGFloat {
        CGFloat(min(100, max(0, 100 - weekly.remainingPercent)) / 100)
    }

    private func resetDateLabel(_ resetAt: Date?, palette: Theme.Palette) -> NSView {
        let text = Format.relativeReset(resetAt)
        let label = UI.label(
            text,
            size: 11,
            color: resetAt == nil ? .tertiaryLabelColor : .secondaryLabelColor
        )
        label.toolTip = resetAt == nil
            ? nil
            : "具体重置时间：\(Format.resetDate(resetAt!))（按本机时区）"
        return UI.hstack(
            [UI.symbol("clock", color: palette.accentText), label],
            spacing: 5
        )
    }

    private func providerName(_ name: String) -> NSTextField {
        let label = UI.label(name, size: 13.5, weight: .semibold)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    private func subline(_ text: String, symbol: String, palette: Theme.Palette) -> NSView {
        UI.hstack(
            [UI.symbol(symbol, color: palette.accentText), UI.label(text, size: 11, color: .secondaryLabelColor)],
            spacing: 5
        )
    }

    private func loadingLabel() -> NSTextField {
        UI.label("查询中…", size: 11, color: .secondaryLabelColor)
    }

    private func statusCard(
        name: String,
        palette: Theme.Palette,
        isLoading: Bool,
        error: String?,
        meta: NSView? = nil
    ) -> NSView {
        var rows: [NSView] = [UI.hstack([providerName(name), UI.spacer()], spacing: 8)]
        if let meta {
            rows.append(UI.hstack([meta, UI.spacer()], spacing: 0))
        }
        if isLoading {
            rows.append(loadingLabel())
        } else if let error {
            rows.append(UI.errorLabel(error))
        }

        let body = UI.hstack(
            [
                LogoTileView(palette: palette, accessibilityLabel: logoLabel(palette, name: name)),
                UI.vstack(rows, spacing: 4),
            ],
            spacing: 12,
            alignment: .centerY
        )

        return CardView(
            palette: palette,
            usageFraction: nil,
            insets: Theme.tileInsets,
            content: body
        )
    }
}
