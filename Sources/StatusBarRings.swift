import AppKit

/// One concentric arc in the status-bar ring mode. A nil fraction keeps the
/// ring track visible while the provider is loading or has no data.
struct StatusRing {
    let fraction: Double?
    let color: NSColor
}

/// Draws three concentric quota rings. Slots are fixed (inner to outer:
/// DeepSeek, MiniMax, Sub2API); a nil slot is a hidden provider and is omitted.
/// `white` is the optional monochrome style: every stroke uses fixed white
/// instead of each provider's theme color.
enum StatusBarRings {
    static let defaultSize: CGFloat = 22

    @MainActor
    static func currentRings(for store: QuotaStore) -> [StatusRing?] {
        let config = store.config
        let deepSeek: StatusRing? = config.showDeepSeek
            ? StatusRing(
                fraction: store.deepseek.value?.progressFraction(
                    totalQuota: config.deepseekTotalQuota
                ),
                color: Theme.deepSeek.accent
            )
            : nil
        let miniMax: StatusRing? = config.showMiniMax
            ? StatusRing(
                fraction: store.minimax.value.map { $0.remainingPercent / 100 },
                color: Theme.miniMax.accent
            )
            : nil
        let sub2API: StatusRing? = config.showSub2API
            ? StatusRing(
                fraction: store.sub2api.value.map { $0.weekly.remainingPercent / 100 },
                color: (config.sub2apiCodexStyle ? Theme.codex : Theme.sub2API).accent
            )
            : nil
        return [deepSeek, miniMax, sub2API]
    }

    static func image(
        rings: [StatusRing?],
        size: CGFloat = defaultSize,
        white: Bool = false
    ) -> NSImage {
        let image = NSImage(
            size: NSSize(width: size, height: size),
            flipped: false
        ) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            context.setShouldAntialias(true)

            let scale = rect.width / defaultSize
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radii = [2.8, 5.7, 8.6].map { $0 * scale }
            let lineWidth = max(1.5, 2.2 * scale)
            context.setLineWidth(lineWidth)

            for (index, ring) in rings.prefix(radii.count).enumerated() {
                guard let ring else { continue }
                let radius = radii[index]
                let color = white ? NSColor.white : ring.color

                context.setLineCap(.butt)
                context.setStrokeColor(color.withAlphaComponent(0.24).cgColor)
                context.addArc(
                    center: center,
                    radius: radius,
                    startAngle: 0,
                    endAngle: 2 * .pi,
                    clockwise: false
                )
                context.strokePath()

                guard let fraction = ring.fraction else { continue }
                let clamped = max(0, min(1, fraction))
                guard clamped > 0 else { continue }
                context.setStrokeColor(color.cgColor)
                context.setLineCap(.round)
                if clamped >= 0.999 {
                    context.addArc(
                        center: center,
                        radius: radius,
                        startAngle: 0,
                        endAngle: 2 * .pi,
                        clockwise: false
                    )
                } else {
                    context.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .pi / 2,
                        endAngle: .pi / 2 - 2 * .pi * clamped,
                        clockwise: true
                    )
                }
                context.strokePath()
            }

            context.restoreGState()
            return true
        }
        image.isTemplate = false
        return image
    }
}
