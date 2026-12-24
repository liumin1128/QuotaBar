import AppKit

enum Theme {
    static let width: CGFloat = 300
    static let outerPadding: CGFloat = 8
    static let tileRadius: CGFloat = 12
    static let tileInsets = NSEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)

    static let deepSeek = adaptive(
        light: NSColor(srgbRed: 0.23, green: 0.35, blue: 0.86, alpha: 1),
        dark: NSColor(srgbRed: 0.48, green: 0.59, blue: 1.00, alpha: 1)
    )
    static let miniMax = adaptive(
        light: NSColor(srgbRed: 0.77, green: 0.24, blue: 0.08, alpha: 1),
        dark: NSColor(srgbRed: 1.00, green: 0.47, blue: 0.31, alpha: 1)
    )
    static let sub2API = adaptive(
        light: NSColor(srgbRed: 0.40, green: 0.25, blue: 0.82, alpha: 1),
        dark: NSColor(srgbRed: 0.66, green: 0.55, blue: 0.98, alpha: 1)
    )
    static let warning = adaptive(
        light: NSColor(srgbRed: 0.66, green: 0.28, blue: 0.02, alpha: 1),
        dark: .systemOrange
    )

    private static func adaptive(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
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

    static func balanceWithCode(_ balance: DeepSeekBalance) -> String {
        "\(balance.currency) \(balanceAmount(balance.total, currency: balance.currency))"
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

    static func errorLabel(_ text: String, size: CGFloat = 9.2) -> NSTextField {
        label(text, size: size, color: Theme.warning, wraps: true)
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

/// A native NSGlassEffectView wrapping one borderless control.
final class GlassButton: NSGlassEffectView {
    let button: NSButton

    private init(button: NSButton, size: NSSize, showsSpinner: Bool) {
        self.button = button
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        style = .regular
        cornerRadius = size.height / 2
        if #available(macOS 27.0, *) {
            effectIsInteractive = true
        }

        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        contentView = container

        button.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(button)
        NSLayoutConstraint.activate([
            button.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            button.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            button.topAnchor.constraint(equalTo: container.topAnchor),
            button.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            widthAnchor.constraint(equalToConstant: size.width),
            heightAnchor.constraint(equalToConstant: size.height),
        ])

        if showsSpinner {
            let spinner = NSProgressIndicator()
            spinner.translatesAutoresizingMaskIntoConstraints = false
            spinner.style = .spinning
            spinner.controlSize = .small
            spinner.isIndeterminate = true
            spinner.isDisplayedWhenStopped = false
            container.addSubview(spinner)
            NSLayoutConstraint.activate([
                spinner.centerXAnchor.constraint(equalTo: container.centerXAnchor),
                spinner.centerYAnchor.constraint(equalTo: container.centerYAnchor),
                spinner.widthAnchor.constraint(equalToConstant: 12),
                spinner.heightAnchor.constraint(equalToConstant: 12),
            ])
            spinner.startAnimation(nil)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func icon(
        symbol: String,
        tooltip: String,
        accessibilityLabel: String? = nil,
        loading: Bool = false,
        target: AnyObject,
        action: Selector
    ) -> GlassButton {
        let image = (NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip) ?? NSImage())
            .withSymbolConfiguration(
                NSImage.SymbolConfiguration(pointSize: 11.5, weight: .medium)
            ) ?? NSImage()
        let button = NSButton(image: image, target: target, action: action)
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.contentTintColor = .labelColor
        button.toolTip = tooltip
        button.setAccessibilityLabel(accessibilityLabel ?? tooltip)
        button.isEnabled = !loading
        button.isHidden = loading
        return GlassButton(
            button: button,
            size: NSSize(width: 24, height: 22),
            showsSpinner: loading
        )
    }

    static func text(
        _ title: String,
        tooltip: String,
        enabled: Bool,
        target: AnyObject,
        action: Selector
    ) -> GlassButton {
        let font = NSFont.systemFont(ofSize: 9.2, weight: .medium)
        let attributed = NSAttributedString(
            string: title,
            attributes: [
                .font: font,
                .foregroundColor: NSColor.labelColor,
            ]
        )
        let button = NSButton(title: title, target: target, action: action)
        button.isBordered = false
        button.alignment = .center
        button.attributedTitle = attributed
        button.isEnabled = enabled
        button.alphaValue = enabled ? 1 : 0.55
        button.toolTip = tooltip
        button.setAccessibilityLabel(title)
        button.setAccessibilityHelp(tooltip)
        let width = max(48, ceil(attributed.size().width) + 14)
        return GlassButton(
            button: button,
            size: NSSize(width: width, height: 18),
            showsSpinner: false
        )
    }
}
