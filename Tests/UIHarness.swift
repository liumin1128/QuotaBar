import AppKit
import Darwin
import Foundation

@main
struct UIHarness {
    @MainActor
    static func main() async {
        _ = NSApplication.shared
        let output = outputDirectory()
        do {
            try FileManager.default.createDirectory(
                at: output,
                withIntermediateDirectories: true
            )
            try await runLiveChecks(output: output)
            try await runEmptyStateCheck(output: output)
            print("UI snapshots: \(output.path)")
        } catch {
            fputs("UI harness failed: \(error)\n", stderr)
            exit(1)
        }
        exit(0)
    }

    @MainActor
    private static func runLiveChecks(output: URL) async throws {
        let store = QuotaStore()
        var settingsClicks = 0
        let popover = PopoverViewController(
            store: store,
            onOpenSettings: { settingsClicks += 1 }
        )
        _ = popover.view
        store.onChange = { popover.reloadFromStore() }
        popover.reloadFromStore()

        store.refreshAll()
        await waitUntil(timeout: 75) { !store.anyLoading }
        popover.reloadFromStore()
        _ = popover.view

        print("Live values:")
        print("  DeepSeek: \(describe(store.deepseek))")
        print("  MiniMax:  \(describe(store.minimax))")
        print("  Sub2API:  \(describe(store.sub2api))")
        print("  Reset cards: \(store.resetCredits.info?.availableCount.map(String.init) ?? "unknown")")
        fitForMeasurement(popover)
        print("  Popover size: \(Int(popover.preferredSize.width))x\(Int(popover.preferredSize.height))")
        printLayoutIssues(in: popover.view, label: "live popover")

        try renderSurface(
            popover.view,
            contentSize: popover.preferredSize,
            appearance: .aqua,
            to: output.appendingPathComponent("popover-light.png")
        )
        try renderSurface(
            popover.view,
            contentSize: popover.preferredSize,
            appearance: .darkAqua,
            to: output.appendingPathComponent("popover-dark.png")
        )

        guard let resetButton = button(in: popover.view, accessibilityLabel: "查询重置卡") else {
            throw HarnessError("查询重置卡 button not found")
        }
        resetButton.performClick(nil)
        print("Reset-card button clicked: loading=\(store.resetCredits.isLoading)")
        await waitUntil(timeout: 75) { !store.resetCredits.isLoading && !store.sub2api.isLoading }
        popover.reloadFromStore()
        fitForMeasurement(popover)
        print("  Reset after button: \(store.resetCredits.info?.availableCount.map(String.init) ?? "unknown"), error=\(store.resetCredits.error ?? "none")")
        print("  Popover size after reset: \(Int(popover.preferredSize.width))x\(Int(popover.preferredSize.height))")
        printLayoutIssues(in: popover.view, label: "popover after reset")

        guard let refreshButton = button(in: popover.view, accessibilityLabel: "刷新全部") else {
            throw HarnessError("刷新全部 button not found")
        }
        refreshButton.performClick(nil)
        print("Refresh-all button clicked: loading=\(store.anyLoading)")
        await waitUntil(timeout: 75) { !store.anyLoading }
        popover.reloadFromStore()
        print("  Refresh-all settled: loading=\(store.anyLoading)")

        guard let settingsButton = button(in: popover.view, accessibilityLabel: "设置") else {
            throw HarnessError("设置 button not found")
        }
        settingsButton.performClick(nil)
        print("Closure wiring: settings=\(settingsClicks)")
        guard settingsClicks == 1 else {
            throw HarnessError("settings closure not wired")
        }

        let settings = SettingsWindowController(store: store)
        guard let settingsView = settings.window?.contentView else {
            throw HarnessError("settings content view missing")
        }
        guard let settingsSize = settings.window?.contentLayoutRect.size else {
            throw HarnessError("settings size missing")
        }
        print("  Settings content size: \(Int(settingsSize.width))x\(Int(settingsSize.height))")
        printLayoutIssues(in: settingsView, label: "settings")
        try renderSurface(
            settingsView,
            contentSize: settingsSize,
            appearance: .aqua,
            to: output.appendingPathComponent("settings-light.png")
        )
        try renderSurface(
            settingsView,
            contentSize: settingsSize,
            appearance: .darkAqua,
            to: output.appendingPathComponent("settings-dark.png")
        )
        if ProcessInfo.processInfo.environment["QUOTABAR_DEBUG_LAYOUT"] == "1" {
            dumpViewTree(settingsView)
        }
    }

    @MainActor
    private static func runEmptyStateCheck(output: URL) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("quotabar-ui-empty-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = QuotaStore(
            configStore: ConfigFileStore(url: directory.appendingPathComponent("config.json")),
            environment: [:]
        )
        let popover = PopoverViewController(
            store: store,
            onOpenSettings: {}
        )
        _ = popover.view
        store.onChange = { popover.reloadFromStore() }
        store.refreshAll()
        await waitUntil(timeout: 10) { !store.anyLoading }
        popover.reloadFromStore()
        _ = popover.view
        fitForMeasurement(popover)
        print("Empty state:")
        print("  size: \(Int(popover.preferredSize.width))x\(Int(popover.preferredSize.height))")
        print("  errors: \(store.deepseek.error ?? "nil") | \(store.minimax.error ?? "nil") | \(store.sub2api.error ?? "nil")")
        printLayoutIssues(in: popover.view, label: "empty popover")
        try renderSurface(
            popover.view,
            contentSize: popover.preferredSize,
            appearance: .aqua,
            to: output.appendingPathComponent("popover-empty-light.png")
        )
    }

    @MainActor
    private static func waitUntil(
        timeout: TimeInterval,
        _ condition: () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            try? await Task.sleep(nanoseconds: 80_000_000)
        }
    }

    @MainActor
    private static func fitForMeasurement(_ popover: PopoverViewController) {
        _ = popover.view
        popover.view.setFrameSize(popover.preferredSize)
        popover.view.layoutSubtreeIfNeeded()
    }

    @MainActor
    private static func renderSurface(
        _ content: NSView,
        contentSize: NSSize,
        appearance: NSAppearance.Name,
        to url: URL
    ) throws {
        let padding: CGFloat = 12
        let background = SnapshotBackdropView(
            frame: NSRect(
                x: 0,
                y: 0,
                width: contentSize.width + padding * 2,
                height: contentSize.height + padding * 2
            ),
            dark: appearance == .darkAqua
        )
        background.appearance = NSAppearance(named: appearance)
        content.removeFromSuperview()
        content.appearance = background.appearance
        content.translatesAutoresizingMaskIntoConstraints = true
        content.frame = NSRect(
            x: padding,
            y: padding,
            width: contentSize.width,
            height: contentSize.height
        )
        background.addSubview(content)
        markTreeForDisplay(background)
        background.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2
        let width = Int(ceil(background.bounds.width * scale))
        let height = Int(ceil(background.bounds.height * scale))
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw HarnessError("could not create bitmap")
        }
        bitmap.size = background.bounds.size
        background.cacheDisplay(in: background.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw HarnessError("could not encode PNG")
        }
        try png.write(to: url)
    }

    @MainActor
    private static func markTreeForDisplay(_ view: NSView) {
        view.needsDisplay = true
        view.needsLayout = true
        for subview in view.subviews {
            markTreeForDisplay(subview)
        }
    }

    @MainActor
    private static func button(in view: NSView, titledPrefix prefix: String) -> NSButton? {
        if let button = view as? NSButton, button.title.hasPrefix(prefix) {
            return button
        }
        for subview in view.subviews {
            if let match = button(in: subview, titledPrefix: prefix) { return match }
        }
        return nil
    }

    @MainActor
    private static func button(
        in view: NSView,
        accessibilityLabel: String
    ) -> NSButton? {
        if let button = view as? NSButton, button.accessibilityLabel() == accessibilityLabel {
            return button
        }
        for subview in view.subviews {
            if let match = button(in: subview, accessibilityLabel: accessibilityLabel) {
                return match
            }
        }
        return nil
    }

    @MainActor
    private static func printLayoutIssues(in root: NSView, label: String) {
        root.layoutSubtreeIfNeeded()
        var ambiguous: [String] = []
        var clipped: [String] = []
        var labels = 0
        var buttons = 0

        func visit(_ view: NSView) {
            if view.isHidden { return }
            if view.hasAmbiguousLayout {
                ambiguous.append(String(describing: type(of: view)))
            }
            if let label = view as? NSTextField, !label.stringValue.isEmpty {
                labels += 1
                let rect = label.convert(label.bounds, to: root)
                if rect.minX < -0.5 || rect.maxX > root.bounds.maxX + 0.5
                    || rect.minY < -0.5 || rect.maxY > root.bounds.maxY + 0.5
                    || rect.width < 1 || rect.height < 1 {
                    clipped.append("label '\(label.stringValue.prefix(24))' \(rect)")
                }
            }
            if let button = view as? NSButton {
                buttons += 1
                let rect = button.convert(button.bounds, to: root)
                if rect.minX < -0.5 || rect.maxX > root.bounds.maxX + 0.5
                    || rect.minY < -0.5 || rect.maxY > root.bounds.maxY + 0.5
                    || rect.width < 1 || rect.height < 1 {
                    clipped.append("button '\(button.title)' \(rect)")
                }
            }
            for subview in view.subviews { visit(subview) }
        }
        visit(root)
        print("  Layout \(label): \(labels) labels, \(buttons) buttons, ambiguous=\(ambiguous.count), outside=\(clipped.count)")
        for item in ambiguous.prefix(12) { print("    ambiguous: \(item)") }
        for item in clipped.prefix(12) { print("    outside: \(item)") }
    }

    private static func outputDirectory() -> URL {
        if let index = CommandLine.arguments.firstIndex(of: "--out"),
           CommandLine.arguments.indices.contains(index + 1) {
            return URL(
                fileURLWithPath: CommandLine.arguments[index + 1],
                isDirectory: true
            )
        }
        return URL(fileURLWithPath: "docs/previews", isDirectory: true)
    }

    @MainActor
    private static func dumpViewTree(_ view: NSView, depth: Int = 0) {
        guard depth < 5 else { return }
        let indent = String(repeating: "  ", count: depth)
        let text: String
        if view is NSSecureTextField {
            text = " [secure field]"
        } else if let field = view as? NSTextField {
            text = " '\(field.stringValue.prefix(34))' alignment=\(field.alignment.rawValue) hugging=\(field.contentHuggingPriority(for: .horizontal).rawValue)"
        } else if let button = view as? NSButton {
            text = " '\(button.title)'"
        } else if let stack = view as? NSStackView {
            text = " alignment=\(stack.alignment.rawValue) orientation=\(stack.orientation.rawValue) hugging=\(stack.contentHuggingPriority(for: .horizontal).rawValue)"
        } else {
            text = ""
        }
        print("\(indent)\(type(of: view)) frame=\(view.frame) hidden=\(view.isHidden)\(text)")
        if let stack = view as? NSStackView {
            for child in stack.arrangedSubviews {
                dumpViewTree(child, depth: depth + 1)
            }
        } else {
            for child in view.subviews {
                dumpViewTree(child, depth: depth + 1)
            }
        }
    }

    private static func describe(_ state: ProviderState<WeeklyQuota>) -> String {
        if let value = state.value {
            let reset = value.resetAt.map { ISO8601DateFormatter().string(from: $0) } ?? "nil"
            return String(format: "%.1f%% remaining, reset=%@, error=%@", value.remainingPercent, reset, state.error ?? "none")
        }
        return state.error ?? (state.isLoading ? "loading" : "no value")
    }

    private static func describe(_ state: ProviderState<DeepSeekSnapshot>) -> String {
        if let value = state.value {
            let balances = value.balances.map { "\($0.currency) \($0.total)" }.joined(separator: ", ")
            return "available=\(value.isAvailable), \(balances), error=\(state.error ?? "none")"
        }
        return state.error ?? (state.isLoading ? "loading" : "no value")
    }

    private static func describe(_ state: ProviderState<Sub2APIQuota>) -> String {
        if let value = state.value {
            let reset = value.weekly.resetAt.map { ISO8601DateFormatter().string(from: $0) } ?? "nil"
            return String(
                format: "%.1f%% remaining, reset=%@, resetCards=%@, error=%@",
                value.weekly.remainingPercent,
                reset,
                value.resetCredits.availableCount.map(String.init) ?? "unknown",
                state.error ?? "none"
            )
        }
        return state.error ?? (state.isLoading ? "loading" : "no value")
    }
}

private struct HarnessError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
    var localizedDescription: String { description }
}

private final class SnapshotBackdropView: NSView {
    private let dark: Bool

    init(frame: NSRect, dark: Bool) {
        self.dark = dark
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.cornerRadius = 16
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        let color = dark
            ? NSColor(srgbRed: 0.168, green: 0.172, blue: 0.184, alpha: 1)
            : NSColor(srgbRed: 0.949, green: 0.950, blue: 0.957, alpha: 1)
        layer?.backgroundColor = color.cgColor
    }
}
