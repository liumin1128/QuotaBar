import AppKit

enum Theme {
    static let width: CGFloat = 352
    static let outerPadding: CGFloat = 14
    static let tileSpacing: CGFloat = 10
    static let tileRadius: CGFloat = 16
    static let tileInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
    static let meterHeight: CGFloat = 3
    static let logoSide: CGFloat = 32
    static let lowQuotaThreshold: Double = 20
    static let highUsageThreshold: Double = 100 - lowQuotaThreshold

    /// One provider's card identity: its logo plus the brand colours the card
    /// wash, glow, meter and captions are built from.
    struct Palette {
        let logo: String
        let fillTop: NSColor
        let fillBottom: NSColor
        /// Saturated brand colour for the meter and the glow.
        let accent: NSColor
        /// Brand colour darkened enough to stay legible as small text on the card.
        let accentText: NSColor
    }

    static let deepSeek = Palette(
        logo: "deepseek",
        fillTop: adaptive(light: rgb(0xE4, 0xE9, 0xFF), dark: rgb(0x27, 0x2D, 0x54)),
        fillBottom: adaptive(light: rgb(0xCE, 0xD7, 0xFC), dark: rgb(0x1E, 0x23, 0x43)),
        accent: adaptive(light: rgb(0x4D, 0x6B, 0xFE), dark: rgb(0x7C, 0x93, 0xFF)),
        accentText: adaptive(light: rgb(0x34, 0x51, 0xE0), dark: rgb(0xA9, 0xB8, 0xFF))
    )
    static let miniMax = Palette(
        logo: "minimax",
        fillTop: adaptive(light: rgb(0xFD, 0xE7, 0xEC), dark: rgb(0x41, 0x22, 0x2C)),
        fillBottom: adaptive(light: rgb(0xF8, 0xD5, 0xDD), dark: rgb(0x33, 0x1A, 0x23)),
        accent: adaptive(light: rgb(0xE7, 0x35, 0x62), dark: rgb(0xFF, 0x6B, 0x8A)),
        accentText: adaptive(light: rgb(0xC2, 0x1F, 0x4E), dark: rgb(0xFF, 0x9D, 0xB1))
    )
    static let sub2API = Palette(
        logo: "sub2api",
        fillTop: adaptive(light: rgb(0xE1, 0xF7, 0xFA), dark: rgb(0x17, 0x33, 0x3E)),
        fillBottom: adaptive(light: rgb(0xC9, 0xEE, 0xF5), dark: rgb(0x11, 0x28, 0x31)),
        accent: adaptive(light: rgb(0x14, 0xB4, 0xD6), dark: rgb(0x39, 0xD9, 0xE7)),
        accentText: adaptive(light: rgb(0x0A, 0x84, 0xA3), dark: rgb(0x7B, 0xE8, 0xF3))
    )
    /// Optional identity for a Sub2API account that forwards Codex quota.
    /// The wash follows the lavender-to-blue Codex mark rather than Sub2API's cyan.
    static let codex = Palette(
        logo: "codex",
        fillTop: adaptive(light: rgb(0xEA, 0xE8, 0xFF), dark: rgb(0x2B, 0x28, 0x52)),
        fillBottom: adaptive(light: rgb(0xD5, 0xD9, 0xFF), dark: rgb(0x1D, 0x1C, 0x3D)),
        accent: adaptive(light: rgb(0x50, 0x61, 0xF7), dark: rgb(0x93, 0x9F, 0xFF)),
        accentText: adaptive(light: rgb(0x3A, 0x45, 0xD6), dark: rgb(0xBB, 0xC4, 0xFF))
    )

    static let cardBorder = adaptive(
        light: NSColor.white.withAlphaComponent(0.78),
        dark: NSColor.white.withAlphaComponent(0.13)
    )
    static let glowStrength = adaptive(
        light: NSColor.white.withAlphaComponent(0.30),
        dark: NSColor.white.withAlphaComponent(0.24)
    )
    static let watermarkAlpha = adaptive(
        light: NSColor.white.withAlphaComponent(0.07),
        dark: NSColor.white.withAlphaComponent(0.14)
    )
    static let logoTileFill = adaptive(
        light: NSColor.white.withAlphaComponent(0.96),
        dark: NSColor.white.withAlphaComponent(0.97)
    )
    static let chipFill = adaptive(
        light: NSColor.white.withAlphaComponent(0.55),
        dark: NSColor.white.withAlphaComponent(0.10)
    )
    static let chipFillHover = adaptive(
        light: NSColor.white.withAlphaComponent(0.86),
        dark: NSColor.white.withAlphaComponent(0.20)
    )
    static let chipBorder = adaptive(
        light: NSColor.black.withAlphaComponent(0.10),
        dark: NSColor.white.withAlphaComponent(0.16)
    )
    static let warning = adaptive(
        light: rgb(0xB4, 0x47, 0x05),
        dark: .systemOrange
    )
    static let settingsCardFill = adaptive(
        light: NSColor.white.withAlphaComponent(0.66),
        dark: NSColor.white.withAlphaComponent(0.055)
    )
    static let settingsCardBorder = adaptive(
        light: NSColor.black.withAlphaComponent(0.07),
        dark: NSColor.white.withAlphaComponent(0.10)
    )

    private static func rgb(_ r: Int, _ g: Int, _ b: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: alpha
        )
    }

    private static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }
}

/// Provider logos shipped as SVG in Resources and drawn as vectors by AppKit.
enum Logo {
    static func image(_ name: String) -> NSImage? {
        for url in candidateURLs(name) {
            if let data = try? Data(contentsOf: url), let image = NSImage(data: data) {
                return image
            }
        }
        return nil
    }

    private static func candidateURLs(_ name: String) -> [URL] {
        var urls: [URL] = []
        if let bundled = Bundle.main.url(forResource: name, withExtension: "svg") {
            urls.append(bundled)
        }
        // Previews and harnesses run as plain binaries next to the repo.
        var directories: [URL] = []
        if let executable = Bundle.main.executableURL?.deletingLastPathComponent() {
            directories.append(executable)
            directories.append(executable.deletingLastPathComponent())
        }
        directories.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        for directory in directories {
            urls.append(
                directory
                    .appendingPathComponent("Resources")
                    .appendingPathComponent("\(name).svg")
            )
        }
        return urls
    }
}

enum Fonts {
    /// Rounded, monospaced-digit face for the headline numbers.
    static func number(_ size: CGFloat, weight: NSFont.Weight = .bold) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }
}

enum Format {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let chineseLocale = Locale(identifier: "zh_CN")

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = chineseLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter
    }()

    private static let longDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = chineseLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = chineseLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    static func resetDate(_ date: Date, reference: Date = Date()) -> String {
        let calendar = Calendar.current
        let sameYear = calendar.component(.year, from: date)
            == calendar.component(.year, from: reference)
        return (sameYear ? shortDateFormatter : longDateFormatter).string(from: date)
    }

    /// A short countdown for a quota reset, e.g. "6 天 14 小时后重置".
    static func relativeReset(_ date: Date?, reference: Date = Date()) -> String {
        guard let date else { return "重置时间未知" }
        let remaining = date.timeIntervalSince(reference)
        if remaining <= 0 { return "已重置" }
        if remaining < 60 { return "即将重置" }
        let totalMinutes = Int(remaining / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        if days > 0 {
            return hours > 0
                ? "\(days) 天 \(hours) 小时后重置"
                : "\(days) 天后重置"
        }
        if hours > 0 { return "\(hours) 小时后重置" }
        return "\(max(1, totalMinutes)) 分钟后重置"
    }

    static func updated(_ date: Date?) -> String {
        guard let date else { return "尚未更新" }
        if Calendar.current.isDateInToday(date) {
            return "更新于 \(timeFormatter.string(from: date))"
        }
        return "更新于 \(resetDate(date))"
    }

    static func balanceAmount(_ raw: String, currency: String) -> String {
        let normalized = raw.replacingOccurrences(of: ",", with: "")
        let valueText: String
        if let decimal = Decimal(string: normalized, locale: posixLocale) {
            let formatter = NumberFormatter()
            formatter.locale = posixLocale
            formatter.numberStyle = .decimal
            formatter.usesGroupingSeparator = true
            formatter.minimumFractionDigits = 2
            formatter.maximumFractionDigits = 4
            valueText = formatter.string(from: NSDecimalNumber(decimal: decimal)) ?? raw
        } else {
            valueText = raw
        }
        return currencySymbol(currency) + valueText
    }

    static func percent(_ value: Double) -> String {
        let clamped = min(100, max(0, value))
        let rounded = (clamped * 10).rounded() / 10
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = abs(rounded - rounded.rounded()) < 0.001 ? 0 : 1
        formatter.maximumFractionDigits = 1
        return (formatter.string(from: NSNumber(value: rounded)) ?? String(rounded)) + "%"
    }

    private static func currencySymbol(_ currency: String) -> String {
        switch currency.uppercased() {
        case "CNY", "JPY": return "¥"
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "HKD": return "HK$"
        case "KRW": return "₩"
        case "CAD", "AUD", "NZD", "SGD": return "$"
        default: return ""
        }
    }
}

enum UI {
    static func label(
        _ text: String,
        size: CGFloat,
        weight: NSFont.Weight = .regular,
        color: NSColor = .labelColor,
        monospacedDigits: Bool = false,
        wraps: Bool = false
    ) -> NSTextField {
        let label = wraps
            ? NSTextField(wrappingLabelWithString: text)
            : NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = monospacedDigits
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.isSelectable = false
        label.isEditable = false
        label.isBordered = false
        label.drawsBackground = false
        label.maximumNumberOfLines = wraps ? 0 : 1
        label.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        return label
    }

    /// Headline value: rounded bold numerals that stay stable while refreshing.
    static func valueLabel(_ text: String, size: CGFloat = 22) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = Fonts.number(size)
        label.textColor = .labelColor
        label.isSelectable = false
        label.isEditable = false
        label.isBordered = false
        label.drawsBackground = false
        label.maximumNumberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    static func errorLabel(_ text: String, size: CGFloat = 11) -> NSTextField {
        label(text, size: size, color: Theme.warning, wraps: true)
    }

    /// Small SF Symbol used as a leading decoration, tinted by the caller.
    static func symbol(
        _ name: String,
        pointSize: CGFloat = 10.5,
        color: NSColor = .secondaryLabelColor
    ) -> NSImageView {
        let view = NSImageView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.image = (NSImage(systemSymbolName: name, accessibilityDescription: nil) ?? NSImage())
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            )
        view.contentTintColor = color
        view.imageScaling = .scaleProportionallyDown
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.setContentCompressionResistancePriority(.required, for: .horizontal)
        return view
    }

    static func hstack(
        _ views: [NSView],
        spacing: CGFloat = 6,
        alignment: NSLayoutConstraint.Attribute = .centerY
    ) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .horizontal
        stack.alignment = alignment
        stack.spacing = spacing
        stack.distribution = .fill
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }

    static func vstack(
        _ views: [NSView],
        spacing: CGFloat = 2,
        alignment: NSLayoutConstraint.Attribute = .width
    ) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        if alignment == .width {
            // NSStackView ignores the width alignment attribute for vertical
            // stacks. Pin every arranged view to the stack width instead.
            stack.alignment = .leading
        } else {
            stack.alignment = alignment
        }
        stack.spacing = spacing
        stack.distribution = .fill
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false
        if alignment == .width {
            for view in views {
                view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
        }
        return stack
    }

    static func spacer() -> NSView {
        let spacer = NSView()
        spacer.translatesAutoresizingMaskIntoConstraints = false
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        return spacer
    }

    static func hairline() -> HairlineView {
        HairlineView()
    }
}

final class HairlineView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        heightAnchor.constraint(equalToConstant: 1).isActive = true
        setContentHuggingPriority(.required, for: .vertical)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(0.45).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// A small coloured disc, used for the header status light.
final class DotView: NSView {
    private let color: NSColor

    init(color: NSColor, diameter: CGFloat = 8) {
        self.color = color
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        layer?.cornerRadius = diameter / 2
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: diameter),
            heightAnchor.constraint(equalToConstant: diameter),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = color.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
    }
}

/// The provider's logo on a white rounded tile, ringed with the brand colour.
final class LogoTileView: NSView {
    private let palette: Theme.Palette
    private let imageView = NSImageView()

    init(
        palette: Theme.Palette,
        accessibilityLabel: String,
        side: CGFloat = Theme.logoSide
    ) {
        self.palette = palette
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        layer?.cornerRadius = side * 0.29
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.shadowColor = NSColor.black.cgColor
        layer?.shadowOpacity = 0.14
        layer?.shadowRadius = 3
        layer?.shadowOffset = CGSize(width: 0, height: -1)

        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.image = Logo.image(palette.logo)
        imageView.imageScaling = .scaleProportionallyDown
        imageView.setAccessibilityLabel(accessibilityLabel)
        addSubview(imageView)

        let inset = side * 0.2
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: side),
            heightAnchor.constraint(equalToConstant: side),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
            imageView.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -inset),
        ])
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Theme.logoTileFill.cgColor
            layer?.borderColor = palette.accent.withAlphaComponent(0.28).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
    }
}

/// One provider card: a brand wash with a hairline edge, a glow behind the
/// logo, a faint logo watermark, and an optional full-bleed usage meter.
final class CardView: NSView {
    private let palette: Theme.Palette
    /// Filled share of the meter. For cards this is usage, not remaining.
    let usageFraction: CGFloat?
    private let washLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let trackLayer = CALayer()
    private let fillLayer = CAGradientLayer()
    private let watermark = NSImageView()

    init(
        palette: Theme.Palette,
        usageFraction: CGFloat? = nil,
        insets: NSEdgeInsets,
        content: NSView
    ) {
        self.palette = palette
        self.usageFraction = usageFraction
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        layer?.cornerRadius = Theme.tileRadius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.addSublayer(washLayer)
        layer?.addSublayer(glowLayer)
        glowLayer.type = .radial
        if usageFraction != nil {
            trackLayer.cornerRadius = Theme.meterHeight / 2
            fillLayer.cornerRadius = Theme.meterHeight / 2
            layer?.addSublayer(trackLayer)
            layer?.addSublayer(fillLayer)
        }

        watermark.translatesAutoresizingMaskIntoConstraints = false
        watermark.image = Logo.image(palette.logo)
        watermark.imageScaling = .scaleProportionallyDown
        addSubview(watermark)

        // Inset by constraint: NSStackView.edgeInsets loses to the row width
        // constraints that keep every row as wide as the stack.
        addSubview(content)
        let constraints: [NSLayoutConstraint] = [
            // The watermark bleeds off the bottom-left corner behind the logo
            // tile, so it reads as texture and never sits under the numbers.
            watermark.widthAnchor.constraint(equalToConstant: 100),
            watermark.heightAnchor.constraint(equalToConstant: 100),
            watermark.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -26),
            watermark.bottomAnchor.constraint(equalTo: bottomAnchor, constant: 26),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            content.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
        ]
        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        washLayer.frame = bounds
        glowLayer.frame = bounds
        if let usageFraction {
            let height = Theme.meterHeight
            trackLayer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: height)
            fillLayer.frame = CGRect(
                x: 0,
                y: 0,
                width: max(height, bounds.width * usageFraction),
                height: height
            )
        }
        CATransaction.commit()
        applyColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsLayout = true
        needsDisplay = true
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.borderColor = Theme.cardBorder.cgColor
            washLayer.colors = [palette.fillTop.cgColor, palette.fillBottom.cgColor]
            washLayer.startPoint = CGPoint(x: 0.5, y: 1)
            washLayer.endPoint = CGPoint(x: 0.5, y: 0)

            let glow = palette.accent.withAlphaComponent(Theme.glowStrength.alphaComponent)
            glowLayer.colors = [glow.cgColor, palette.accent.withAlphaComponent(0).cgColor]
            glowLayer.startPoint = CGPoint(x: 0.10, y: 0.92)
            glowLayer.endPoint = CGPoint(x: 0.62, y: 0.05)

            watermark.alphaValue = Theme.watermarkAlpha.alphaComponent

            let accent = isHighUsage ? Theme.warning : palette.accent
            trackLayer.backgroundColor = accent.withAlphaComponent(0.18).cgColor
            fillLayer.colors = [accent.cgColor, accent.blended(withFraction: 0.22, of: .white)!.cgColor]
            fillLayer.startPoint = CGPoint(x: 0, y: 0.5)
            fillLayer.endPoint = CGPoint(x: 1, y: 0.5)
        }
    }

    static func warns(for usageFraction: CGFloat?) -> Bool {
        guard let usageFraction else { return false }
        return Double(usageFraction) * 100 >= Theme.highUsageThreshold
    }

    private var isHighUsage: Bool {
        CardView.warns(for: usageFraction)
    }
}

/// A quiet rounded surface for one group of settings. Unlike the popover's
/// brand-tinted CardView this stays neutral so form fields remain the focus.
final class SettingsCardView: NSView {
    init(
        content: NSView,
        insets: NSEdgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
    ) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        layer?.cornerRadius = 14
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1

        addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            content.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = Theme.settingsCardFill.cgColor
            layer?.borderColor = Theme.settingsCardBorder.cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// A pill-shaped control: circular for icons, padded for text. Hover lightens
/// the fill; the borderless NSButton inside keeps target/action wiring.
final class ChipButton: NSView {
    let button: NSButton

    /// Optional brand colour for the border and the leading symbol.
    var tint: NSColor? {
        didSet { applyColors() }
    }

    private var hovering = false
    private var tracking: NSTrackingArea?

    private init(button: NSButton, diameter: CGFloat?, height: CGFloat) {
        self.button = button
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true

        let resolvedHeight = diameter ?? height
        layer?.cornerRadius = resolvedHeight / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        layer?.masksToBounds = true

        addSubview(button)
        var constraints = [
            button.topAnchor.constraint(equalTo: topAnchor),
            button.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: resolvedHeight),
        ]
        if let diameter {
            constraints.append(widthAnchor.constraint(equalToConstant: diameter))
            constraints.append(button.leadingAnchor.constraint(equalTo: leadingAnchor))
            constraints.append(button.trailingAnchor.constraint(equalTo: trailingAnchor))
        } else {
            constraints.append(button.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10))
            constraints.append(button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10))
            setContentHuggingPriority(.required, for: .horizontal)
            setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        NSLayoutConstraint.activate(constraints)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking {
            removeTrackingArea(tracking)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        hovering = true
        applyColors()
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hovering = false
        applyColors()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyColors()
    }

    override func layout() {
        super.layout()
        applyColors()
    }

    private func applyColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = (hovering ? Theme.chipFillHover : Theme.chipFill).cgColor
            layer?.borderColor = (tint?.withAlphaComponent(0.38) ?? Theme.chipBorder).cgColor
            button.contentTintColor = tint ?? .labelColor
        }
    }

    static func icon(
        symbol: String,
        tooltip: String,
        accessibilityLabel: String? = nil,
        loading: Bool = false,
        target: AnyObject,
        action: Selector
    ) -> ChipButton {
        let image = (NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip) ?? NSImage())
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
            ) ?? NSImage()
        let button = NSButton(image: image, target: target, action: action)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = .labelColor
        button.toolTip = tooltip
        button.setAccessibilityLabel(accessibilityLabel ?? tooltip)
        button.isEnabled = !loading
        button.isHidden = loading

        let chip = ChipButton(button: button, diameter: 28, height: 28)
        if loading {
            let spinner = NSProgressIndicator()
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.isIndeterminate = true
            spinner.isDisplayedWhenStopped = false
            chip.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.centerXAnchor.constraint(equalTo: chip.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: chip.centerYAnchor),
                spinner.widthAnchor.constraint(equalToConstant: 12),
                spinner.heightAnchor.constraint(equalToConstant: 12),
            ])
            spinner.startAnimation(nil)
        }
        return chip
    }

    static func text(
        _ title: String,
        symbol: String? = nil,
        tooltip: String,
        enabled: Bool,
        target: AnyObject,
        action: Selector
    ) -> ChipButton {
        let font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        let button = NSButton(title: title, target: target, action: action)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isBordered = false
        button.alignment = .center
        button.attributedTitle = NSAttributedString(
            string: title,
            attributes: [.font: font, .foregroundColor: NSColor.labelColor]
        )
        if let symbol,
           let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
            ) {
            button.image = image
            button.imagePosition = .imageLeading
            button.imageHugsTitle = true
        }
        button.isEnabled = enabled
        button.toolTip = tooltip
        button.setAccessibilityLabel(title)
        button.setAccessibilityHelp(tooltip)

        let chip = ChipButton(button: button, diameter: nil, height: 24)
        chip.alphaValue = enabled ? 1 : 0.5
        return chip
    }
}
