import AppKit
import Foundation

/// Offline design preview: renders the popover from fixed snapshots, no network,
/// no credentials. Card surfaces are plain layers, so the PNGs match the app.
///
///   ./preview.sh [output-dir]
@main
struct Preview {
    @MainActor
    static func main() {
        _ = NSApplication.shared
        let output = outputDirectory()
        do {
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            let cases: [(String, PopoverSnapshot, NSAppearance.Name)] = [
                ("popover-light", .sample, .aqua),
                ("popover-dark", .sample, .darkAqua),
                ("popover-low-light", .lowQuota, .aqua),
                ("popover-low-dark", .lowQuota, .darkAqua),
                ("popover-empty-light", .empty, .aqua),
                ("popover-empty-dark", .empty, .darkAqua),
                ("popover-codex-light", .codexStyle, .aqua),
                ("popover-codex-dark", .codexStyle, .darkAqua),
                ("popover-filtered-light", .filtered, .aqua),
                ("popover-filtered-dark", .filtered, .darkAqua),
            ]
            for (name, snapshot, appearance) in cases {
                let controller = PopoverViewController(snapshot: snapshot, actions: noopActions)
                _ = controller.view
                let size = controller.preferredSize
                try render(
                    controller.view,
                    contentSize: size,
                    appearance: appearance,
                    to: output.appendingPathComponent("\(name).png")
                )
                print("\(name): \(Int(size.width))x\(Int(size.height))")
            }
            try renderSettings(to: output)
            try renderStatusRings(to: output)
            try renderWhiteStatusRings(to: output)
            print("Previews: \(output.path)")
        } catch {
            fputs("preview failed: \(error)\n", stderr)
            exit(1)
        }
        exit(0)
    }

    @MainActor
    private static func renderSettings(to output: URL) throws {
        let directory = URL(fileURLWithPath: "/tmp", isDirectory: true)
            .appendingPathComponent(
                "quotabar-preview-\(UUID().uuidString.prefix(8))",
                isDirectory: true
            )
        defer { try? FileManager.default.removeItem(at: directory) }

        let config = AppConfig(
            deepseekAPIKey: "sk-preview-deepseek-key",
            minimaxAPIKey: "sk-preview-minimax-key",
            sub2apiAdminKey: "sk-preview-sub2api-key",
            didPrompt: true
        )
        let configStore = ConfigFileStore(
            url: directory.appendingPathComponent("config.json")
        )
        try configStore.save(config)
        let store = QuotaStore(configStore: configStore, environment: [:])
        let controller = SettingsWindowController(
            store: store,
            configFileDisplayPath: "~/.config/quotabar/config.json"
        )
        guard let settingsView = controller.window?.contentView else {
            throw PreviewError("settings window has no content view")
        }
        let size = controller.window?.contentLayoutRect.size
            ?? settingsView.bounds.size
        if let scroll = settingsView as? NSScrollView,
           let document = scroll.documentView {
            print("settings document: \(Int(document.frame.width))x\(Int(document.frame.height))")
        }
        for (name, appearance) in [
            ("settings-light", NSAppearance.Name.aqua),
            ("settings-dark", .darkAqua),
        ] {
            try render(
                settingsView,
                contentSize: size,
                appearance: appearance,
                to: output.appendingPathComponent("\(name).png")
            )
        }
        print("settings: \(Int(size.width))x\(Int(size.height))")
    }

    @MainActor
    private static func renderStatusRings(to output: URL) throws {
        let rings: [StatusRing?] = [
            StatusRing(fraction: 17.95 / 100, color: Theme.deepSeek.accent),
            StatusRing(fraction: 0.92, color: Theme.miniMax.accent),
            StatusRing(fraction: 0.27, color: Theme.sub2API.accent),
        ]
        let size = NSSize(width: 380, height: 100)
        let root = NSView(frame: NSRect(origin: .zero, size: size))

        let ringView = NSImageView(image: StatusBarRings.image(rings: rings, size: 72))
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.imageScaling = .scaleProportionallyUpOrDown
        ringView.widthAnchor.constraint(equalToConstant: 72).isActive = true
        ringView.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let title = UI.label("状态栏 · 同心圆环（放大示意）", size: 13.5, weight: .semibold)
        let legend = UI.vstack(
            [
                title,
                legendRow(color: Theme.deepSeek.accent, label: "内圈 DeepSeek", value: "¥17.95 / 100"),
                legendRow(color: Theme.miniMax.accent, label: "中圈 MiniMax", value: "92% 剩余"),
                legendRow(color: Theme.sub2API.accent, label: "外圈 Sub2API", value: "27% 剩余"),
            ],
            spacing: 3,
            alignment: .leading
        )
        let body = UI.hstack([ringView, legend], spacing: 14, alignment: .centerY)
        root.addSubview(body)
        NSLayoutConstraint.activate([
            body.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            body.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -20),
            body.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        root.layoutSubtreeIfNeeded()

        for (name, appearance) in [
            ("status-rings-light", NSAppearance.Name.aqua),
            ("status-rings-dark", .darkAqua),
        ] {
            try render(
                root,
                contentSize: size,
                appearance: appearance,
                to: output.appendingPathComponent("\(name).png")
            )
        }
        print("status-rings: \(Int(size.width))x\(Int(size.height))")
    }

    @MainActor
    private static func renderWhiteStatusRings(to output: URL) throws {
        let rings: [StatusRing?] = [
            StatusRing(fraction: 17.95 / 100, color: Theme.deepSeek.accent),
            StatusRing(fraction: 0.92, color: Theme.miniMax.accent),
            StatusRing(fraction: 0.27, color: Theme.sub2API.accent),
        ]
        let size = NSSize(width: 380, height: 100)
        let root = NSView(frame: NSRect(origin: .zero, size: size))

        let ringView = NSImageView(
            image: StatusBarRings.image(rings: rings, size: 72, white: true)
        )
        ringView.translatesAutoresizingMaskIntoConstraints = false
        ringView.imageScaling = .scaleProportionallyUpOrDown
        ringView.widthAnchor.constraint(equalToConstant: 72).isActive = true
        ringView.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let legend = UI.vstack(
            [
                UI.label("状态栏 · 纯白同心圆环（放大示意）", size: 13.5, weight: .semibold),
                UI.label("内圈 DeepSeek · ¥17.95 / 100", size: 11, color: .secondaryLabelColor),
                UI.label("中圈 MiniMax · 92% 剩余", size: 11, color: .secondaryLabelColor),
                UI.label("外圈 Sub2API · 27% 剩余", size: 11, color: .secondaryLabelColor),
                UI.label("固定白色 · 适合深色菜单栏", size: 10, color: .tertiaryLabelColor),
            ],
            spacing: 3,
            alignment: .leading
        )
        let body = UI.hstack([ringView, legend], spacing: 14, alignment: .centerY)
        root.addSubview(body)
        NSLayoutConstraint.activate([
            body.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 22),
            body.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -20),
            body.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        root.layoutSubtreeIfNeeded()

        try render(
            root,
            contentSize: size,
            appearance: .darkAqua,
            to: output.appendingPathComponent("status-rings-white-dark.png")
        )
        print("status-rings-white-dark: \(Int(size.width))x\(Int(size.height))")
    }

    @MainActor
    private static func legendRow(
        color: NSColor,
        label: String,
        value: String
    ) -> NSView {
        UI.hstack(
            [
                DotView(color: color),
                UI.label(label, size: 11, weight: .medium),
                UI.label(value, size: 11, color: .secondaryLabelColor, monospacedDigits: true),
            ],
            spacing: 6
        )
    }

    private static let noopActions = PopoverActions(
        refresh: {},
        openSettings: {},
        queryResetCredits: {}
    )

    @MainActor
    private static func render(
        _ content: NSView,
        contentSize: NSSize,
        appearance: NSAppearance.Name,
        to url: URL
    ) throws {
        let padding: CGFloat = 14
        let backdrop = PopoverBackdropView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: contentSize.width + padding * 2,
                height: contentSize.height + padding * 2
            ),
            dark: appearance == .darkAqua
        )
        backdrop.appearance = NSAppearance(named: appearance)
        content.removeFromSuperview()
        content.appearance = backdrop.appearance
        content.translatesAutoresizingMaskIntoConstraints = true
        content.frame = NSRect(
            x: padding,
            y: padding,
            width: contentSize.width,
            height: contentSize.height
        )
        backdrop.addSubview(content)
        backdrop.layoutSubtreeIfNeeded()
        markTreeForDisplay(backdrop)

        let scale: CGFloat = 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(ceil(backdrop.bounds.width * scale)),
            pixelsHigh: Int(ceil(backdrop.bounds.height * scale)),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw PreviewError("could not create bitmap")
        }
        bitmap.size = backdrop.bounds.size
        backdrop.cacheDisplay(in: backdrop.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw PreviewError("could not encode PNG")
        }
        try png.write(to: url)
    }

    /// Layer-backed views can keep contents drawn at an earlier, narrower frame.
    /// Ask the whole tree to redraw before the snapshot is taken.
    @MainActor
    private static func markTreeForDisplay(_ view: NSView) {
        view.needsDisplay = true
        view.needsLayout = true
        for subview in view.subviews {
            markTreeForDisplay(subview)
        }
    }

    private static func outputDirectory() -> URL {
        if let index = CommandLine.arguments.firstIndex(of: "--out"),
           CommandLine.arguments.indices.contains(index + 1) {
            return URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true)
        }
        return URL(fileURLWithPath: "build/preview", isDirectory: true)
    }
}

private struct PreviewError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// Stand-in for the system popover chrome: same neutral fill, rounded corners.
private final class PopoverBackdropView: NSView {
    private let dark: Bool

    init(frame: NSRect, dark: Bool) {
        self.dark = dark
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.backgroundColor = (dark
            ? NSColor(srgbRed: 0.165, green: 0.165, blue: 0.176, alpha: 1)
            : NSColor(srgbRed: 0.706, green: 0.706, blue: 0.714, alpha: 1)).cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private extension PopoverSnapshot {
    static var sample: PopoverSnapshot {
        PopoverSnapshot(
            deepseek: ProviderState(
                value: DeepSeekSnapshot(
                    isAvailable: true,
                    balances: [
                        DeepSeekBalance(currency: "CNY", total: "17.95"),
                        DeepSeekBalance(currency: "USD", total: "0.00"),
                    ]
                ),
                error: nil,
                isLoading: false,
                lastSuccess: now,
                lastAttempt: now
            ),
            minimax: ProviderState(
                value: WeeklyQuota(remainingPercent: 92, resetAt: date(month: 12, day: 31, hour: 9)),
                error: nil,
                isLoading: false,
                lastSuccess: now,
                lastAttempt: now
            ),
            sub2api: ProviderState(
                value: Sub2APIQuota(
                    weekly: WeeklyQuota(remainingPercent: 27, resetAt: date(month: 12, day: 27, hour: 12, minute: 1)),
                    resetCredits: ResetCreditsInfo(availableCount: 0, credits: [])
                ),
                error: nil,
                isLoading: false,
                lastSuccess: now,
                lastAttempt: now
            ),
            resetCredits: ResetCreditsState(
                info: ResetCreditsInfo(availableCount: 0, credits: []),
                error: nil,
                isLoading: false,
                checkedAt: now,
                lastSuccess: now
            ),
            hasSub2APIKey: true
        )
    }

    /// Low quotas plus one failed provider, to check the warning states.
    static var lowQuota: PopoverSnapshot {
        var snapshot = sample
        snapshot.minimax.value = WeeklyQuota(
            remainingPercent: 14,
            resetAt: date(month: 12, day: 31, hour: 9)
        )
        snapshot.sub2api.value = Sub2APIQuota(
            weekly: WeeklyQuota(remainingPercent: 8, resetAt: date(month: 12, day: 27, hour: 12, minute: 1)),
            resetCredits: ResetCreditsInfo(availableCount: 2, credits: [])
        )
        snapshot.resetCredits.info = ResetCreditsInfo(availableCount: 2, credits: [])
        snapshot.deepseek.error = "请求超时"
        return snapshot
    }

    static var empty: PopoverSnapshot {
        PopoverSnapshot(
            deepseek: ProviderState(error: "未配置 DeepSeek API Key"),
            minimax: ProviderState(error: "未配置 MiniMax API Key"),
            sub2api: ProviderState(error: "未配置 Sub2API API Key"),
            resetCredits: ResetCreditsState(),
            hasSub2APIKey: false
        )
    }

    static var codexStyle: PopoverSnapshot {
        var snapshot = sample
        snapshot.sub2apiCodexStyle = true
        return snapshot
    }

    /// A likely setup: hide the unused provider and show Sub2API as Codex.
    static var filtered: PopoverSnapshot {
        var snapshot = codexStyle
        snapshot.showMiniMax = false
        return snapshot
    }

    private static var now: Date { Date() }

    private static func date(month: Int, day: Int, hour: Int, minute: Int = 0) -> Date {
        var components = DateComponents()
        components.year = Calendar.current.component(.year, from: Date())
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        return Calendar.current.date(from: components) ?? Date()
    }
}
