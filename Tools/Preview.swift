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
            print("Previews: \(output.path)")
        } catch {
            fputs("preview failed: \(error)\n", stderr)
            exit(1)
        }
        exit(0)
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
            anyLoading: false,
            latestSuccess: now,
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
            anyLoading: false,
            latestSuccess: nil,
            hasSub2APIKey: false
        )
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
