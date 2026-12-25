import AppKit
import Foundation

private var failures = 0
private var checks = 0

private func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    checks += 1
    if !condition() {
        failures += 1
        print("FAIL \(file):\(line): \(message)")
    }
}

private func expectEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: StaticString = #filePath,
    line: UInt = #line
) {
    checks += 1
    if actual != expected {
        failures += 1
        print("FAIL \(file):\(line): \(message) — got \(actual), expected \(expected)")
    }
}

/// Answers the three provider requests with the smallest valid payloads, so
/// visibility and settings behavior can be exercised without a network.
private enum MockAPI {
    static var hosts: [String] = []

    static func makeAPI() -> QuotaAPI {
        hosts = []
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        return QuotaAPI(session: URLSession(configuration: configuration))
    }

    static func payload(for url: URL) -> (Int, Data) {
        switch url.host {
        case "api.deepseek.com":
            return (200, Data(#"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"17.95"},{"currency":"USD","total_balance":"0.00"}]}"#.utf8))
        case "api.minimax.cn":
            return (200, Data(#"{"model_remains":[{"model_name":"general","current_weekly_remaining_percent":"92%","weekly_end_time":1798678842192}]}"#.utf8))
        case "sub2api.darkred.vip":
            return (200, Data(#"{"code":0,"data":{"rate_limit":{"primary_window":{"used_percent":73}},"rate_limit_reset_credits":{"available_count":1}}}"#.utf8))
        default:
            return (500, Data())
        }
    }
}

private final class MockURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        MockAPI.hosts.append(url.host ?? "")
        let (status, data) = MockAPI.payload(for: url)
        let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
private func waitUntilIdle(_ store: QuotaStore, timeout: TimeInterval = 5) async {
    let deadline = Date().addingTimeInterval(timeout)
    while store.anyLoading && Date() < deadline {
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    expect(!store.anyLoading, "provider requests should settle before the timeout")
}

@MainActor
private func makeStore(
    _ config: AppConfig,
    directory: URL
) throws -> (QuotaStore, ConfigFileStore) {
    let configStore = ConfigFileStore(url: directory.appendingPathComponent("config.json"))
    try configStore.save(config)
    let store = QuotaStore(
        configStore: configStore,
        environment: [:],
        api: MockAPI.makeAPI()
    )
    return (store, configStore)
}

@MainActor
private func testProviderGating() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("quotabar-display-gating-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }

    let config = AppConfig(
        deepseekAPIKey: "ds-test",
        minimaxAPIKey: "mm-test",
        sub2apiAdminKey: "s2-test",
        didPrompt: true,
        showDeepSeek: true,
        showMiniMax: false,
        showSub2API: false
    )
    let (store, _) = try makeStore(config, directory: directory)

    store.refreshAll()
    await waitUntilIdle(store)
    expectEqual(MockAPI.hosts, ["api.deepseek.com"], "only the enabled provider is queried")
    expectEqual(store.statusBarTitle(), "¥17.95", "status bar shows only the enabled provider")
    expect(store.minimax.value == nil && store.minimax.error == nil, "hidden MiniMax has no state")
    expect(store.sub2api.value == nil && store.sub2api.error == nil, "hidden Sub2API has no state")

    let initial = PopoverSnapshot(store: store)
    expect(initial.showDeepSeek && !initial.showMiniMax && !initial.showSub2API, "snapshot keeps visibility flags")
    expect(!initial.anyLoading, "hidden providers never contribute loading state")

    var next = store.config
    next.showDeepSeek = false
    next.showMiniMax = true
    next.showSub2API = true
    next.sub2apiCodexStyle = true
    next.statusBarMode = .iconOnly
    MockAPI.hosts.removeAll()
    try store.applySettings(next)
    await waitUntilIdle(store)
    expectEqual(
        Set(MockAPI.hosts),
        Set(["api.minimax.cn", "sub2api.darkred.vip"]),
        "enabling providers queries exactly those providers"
    )
    expectEqual(store.statusBarTitle(), "", "icon-only mode hides the numeric title")
    let styled = PopoverSnapshot(store: store)
    expect(styled.sub2apiCodexStyle, "Codex style reaches the popover snapshot")
    expect(styled.showMiniMax && styled.showSub2API && !styled.showDeepSeek, "snapshot follows saved visibility")
    expect(styled.deepseek.value == nil, "disabling a provider clears its previous value")

    let requestsBeforeHidingAll = MockAPI.hosts.count
    var none = store.config
    none.showDeepSeek = false
    none.showMiniMax = false
    none.showSub2API = false
    try store.applySettings(none)
    await waitUntilIdle(store)
    expectEqual(MockAPI.hosts.count, requestsBeforeHidingAll, "all-hidden config makes no requests")
    expectEqual(store.statusBarTitle(), "", "all-hidden config leaves the status item title empty")

    let controller = PopoverViewController(store: store, onOpenSettings: {})
    _ = controller.view
    expect(containsText(controller.view, "没有显示的供应商"), "all-hidden popover shows its empty state")
}

@MainActor
private func testSettingsSwitches() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("quotabar-display-settings-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }

    let initial = AppConfig(
        deepseekAPIKey: "ds-test",
        minimaxAPIKey: "mm-test",
        sub2apiAdminKey: "s2-test",
        didPrompt: true
    )
    let (store, configStore) = try makeStore(initial, directory: directory)
    let controller = SettingsWindowController(store: store)
    guard let root = controller.window?.contentView else {
        expect(false, "settings window has a content view")
        return
    }

    let labels = ["显示 DeepSeek", "显示 MiniMax", "显示 Sub2API", "使用 Codex 样式"]
    let switches = labels.map { switchNamed($0, in: root) }
    expect(switches.allSatisfy { $0 != nil }, "settings exposes every new switch")
    guard let miniMaxSwitch = switches[1],
          let codexSwitch = switches[3],
          let statusBarMode = segmentedControlNamed("状态栏显示模式", in: root),
          let totalQuotaField = textFieldNamed("DeepSeek 总额度", in: root) else { return }
    expectEqual(switches[0]?.state, .on, "DeepSeek starts visible")
    expectEqual(switches[1]?.state, .on, "MiniMax starts visible")
    expectEqual(switches[2]?.state, .on, "Sub2API starts visible")
    expectEqual(switches[3]?.state, .off, "Codex style starts off")
    expectEqual(statusBarMode.selectedSegment, 0, "status bar starts in number mode")
    expectEqual(statusBarMode.segmentCount, 4, "status bar exposes four appearance options")
    expectEqual(
        statusBarMode.label(forSegment: 2),
        "纯白圆环",
        "the pure-white ring style is an explicit option"
    )
    expectEqual(totalQuotaField.stringValue, "100", "DeepSeek total quota starts at 100")

    miniMaxSwitch.state = .off
    codexSwitch.state = .on
    statusBarMode.selectedSegment = 3
    totalQuotaField.stringValue = "250"
    guard let save = buttonTitled("保存并刷新", in: root) else {
        expect(false, "save button is reachable")
        return
    }
    save.performClick(nil)
    await waitUntilIdle(store)

    expect(!store.config.showMiniMax, "MiniMax visibility is saved")
    expect(store.config.sub2apiCodexStyle, "Codex style is saved")
    expectEqual(store.config.statusBarMode, .iconOnly, "icon-only mode is saved")
    expectEqual(store.config.deepseekTotalQuota, 250, "DeepSeek total quota is saved")
    expect(store.config.showDeepSeek && store.config.showSub2API, "other visibility switches stay on")
    expectEqual(configStore.load(), store.config, "display flags round-trip through config.json")
    expectEqual(
        Set(MockAPI.hosts),
        Set(["api.deepseek.com", "sub2api.darkred.vip"]),
        "hidden MiniMax is not requested after saving"
    )
    expectEqual(store.statusBarTitle(), "", "saved icon-only mode clears the title")
    expectEqual(
        PopoverSnapshot(store: store).deepseekTotalQuota,
        250,
        "the popover snapshot receives the configured total quota"
    )

    let rings = StatusBarRings.currentRings(for: store)
    expectEqual(rings.count, 3, "the ring mode has three concentric slots")
    expect(rings[0] != nil && rings[1] == nil && rings[2] != nil, "only visible providers get rings")
    expect(rings[1] == nil, "hidden MiniMax has no ring")
    if let fraction = rings[0]?.fraction {
        expect(abs(fraction - 17.95 / 250) < 0.0001, "DeepSeek ring uses balance / total quota")
    } else {
        expect(false, "DeepSeek ring has a fraction")
    }
    if let fraction = rings[2]?.fraction {
        expect(abs(fraction - 0.27) < 0.0001, "Sub2API ring uses remaining percentage")
    } else {
        expect(false, "Sub2API ring has a fraction")
    }
    expectEqual(rings.map { $0.map { _ in 1 } ?? 0 }, [1, 0, 1], "ring slots stay tied to providers")
    let ringImage = StatusBarRings.image(rings: rings)
    expect(
        ringImage.size.width == 22 && ringImage.size.height == 22,
        "ring image uses the 22pt status-bar canvas"
    )
    let whiteRingImage = StatusBarRings.image(rings: rings, white: true)
    expect(!whiteRingImage.isTemplate, "pure-white ring style keeps explicit white pixels")
    if let coloredStats = rasterStats(StatusBarRings.image(rings: rings, size: 22)),
       let whiteStats = rasterStats(whiteRingImage) {
        expect(coloredStats.opaque > 30, "provider-colored rings render visible pixels")
        expect(coloredStats.maxSaturation > 0.1, "default ring style keeps provider colors")
        expect(whiteStats.opaque > 30, "pure-white rings render visible pixels")
        expect(whiteStats.maxSaturation < 0.02, "pure-white rings contain no provider color")
        expect(whiteStats.minBrightness > 0.8, "pure-white ring pixels are white")
    } else {
        expect(false, "ring images can be rasterized for a pixel check")
    }

    let popover = PopoverViewController(store: store, onOpenSettings: {})
    _ = popover.view
    expect(!containsText(popover.view, "MiniMax"), "hidden MiniMax has no card")
    expect(containsText(popover.view, "OpenAI"), "Codex style renames the card title to OpenAI")
    expect(!containsText(popover.view, "Sub2API"), "the old Sub2API title is hidden in Codex style")
    expect(containsImageLabel("Codex 标识", in: popover.view), "Codex style replaces the Sub2API logo")
    expect(
        !containsImageLabel("Sub2API 标识", in: popover.view),
        "the original Sub2API logo is not drawn in Codex style"
    )

    // Opening the window again reloads every switch from the saved config.
    let reopened = SettingsWindowController(store: store)
    guard let reopenedRoot = reopened.window?.contentView else {
        expect(false, "reopened settings window has a content view")
        return
    }
    expectEqual(switchNamed("显示 DeepSeek", in: reopenedRoot)?.state, .on, "DeepSeek reloads on")
    expectEqual(switchNamed("显示 MiniMax", in: reopenedRoot)?.state, .off, "MiniMax reloads off")
    expectEqual(switchNamed("使用 Codex 样式", in: reopenedRoot)?.state, .on, "Codex style reloads on")
    expectEqual(
        segmentedControlNamed("状态栏显示模式", in: reopenedRoot)?.selectedSegment,
        3,
        "icon-only mode reloads"
    )
    expectEqual(
        textFieldNamed("DeepSeek 总额度", in: reopenedRoot)?.stringValue,
        "250",
        "DeepSeek total quota reloads"
    )

    guard let statusBarAgain = segmentedControlNamed("状态栏显示模式", in: reopenedRoot),
          let totalQuotaAgain = textFieldNamed("DeepSeek 总额度", in: reopenedRoot),
          let saveAgain = buttonTitled("保存并刷新", in: reopenedRoot) else { return }
    totalQuotaAgain.stringValue = "0"
    saveAgain.performClick(nil)
    expectEqual(store.config.deepseekTotalQuota, 250, "zero total quota is rejected")
    expect(
        containsText(reopenedRoot, "DeepSeek 总额度必须是大于 0 的数字"),
        "invalid DeepSeek total quota shows an inline error"
    )

    totalQuotaAgain.stringValue = "250"
    statusBarAgain.selectedSegment = 0
    saveAgain.performClick(nil)
    await waitUntilIdle(store)
    expectEqual(store.config.statusBarMode, .numbers, "number mode is saved")
    expectEqual(
        store.statusBarTitle(),
        "¥17.95  ·  27%",
        "status-bar quota shows deepseek and sub2api values only"
    )

    statusBarAgain.selectedSegment = 1
    saveAgain.performClick(nil)
    await waitUntilIdle(store)
    expectEqual(store.config.statusBarMode, .rings, "ring mode is saved")
    expectEqual(store.statusBarTitle(), "", "ring mode does not show a numeric title")
    expect(StatusBarRings.currentRings(for: store)[1] == nil, "hidden MiniMax stays out of ring mode")

    statusBarAgain.selectedSegment = 2
    saveAgain.performClick(nil)
    await waitUntilIdle(store)
    expectEqual(store.config.statusBarMode, .whiteRings, "white ring mode is saved")
    expectEqual(store.statusBarTitle(), "", "white ring mode keeps the numeric title hidden")
    expectEqual(
        segmentedControlNamed("状态栏显示模式", in: reopenedRoot)?.selectedSegment,
        2,
        "white ring mode reloads"
    )

    guard let deepSeekSwitch = switchNamed("显示 DeepSeek", in: reopenedRoot),
          let sub2APISwitch = switchNamed("显示 Sub2API", in: reopenedRoot) else { return }
    deepSeekSwitch.state = .off
    sub2APISwitch.state = .off
    let requestsBeforeHidingAll = MockAPI.hosts.count
    saveAgain.performClick(nil)
    await waitUntilIdle(store)
    expectEqual(MockAPI.hosts.count, requestsBeforeHidingAll, "hiding every provider stops requests")
    expectEqual(store.statusBarTitle(), "", "hiding every provider clears the menu-bar title")
    expect(
        StatusBarRings.currentRings(for: store).allSatisfy { $0 == nil },
        "hiding every provider leaves no rings"
    )
    popover.reloadFromStore()
    expect(containsText(popover.view, "没有显示的供应商"), "popover shows the empty display state")
}

@MainActor
private func testCardValueLayout() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("quotabar-display-layout-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: directory) }

    let config = AppConfig(
        deepseekAPIKey: "ds-test",
        minimaxAPIKey: "mm-test",
        sub2apiAdminKey: "s2-test",
        didPrompt: true,
        sub2apiCodexStyle: true
    )
    let (store, _) = try makeStore(config, directory: directory)
    store.refreshAll()
    await waitUntilIdle(store)
    expectEqual(store.deepseek.value?.balances.count, 2, "DeepSeek receives a secondary USD balance")
    expectEqual(store.config.deepseekTotalQuota, 100, "DeepSeek total quota defaults to 100")
    expectEqual(
        PopoverSnapshot(store: store).deepseekTotalQuota,
        100,
        "the default total quota reaches the popover snapshot"
    )
    if let fraction = store.deepseek.value?.progressFraction(totalQuota: 100) {
        expect(abs(fraction - 0.1795) < 0.0001, "DeepSeek balance yields its progress fraction")
    } else {
        expect(false, "DeepSeek progress fraction exists with the default total")
    }
    if let usage = store.deepseek.value?.usageFraction(totalQuota: 100) {
        expect(abs(usage - 0.8205) < 0.0001, "DeepSeek usage is the complement of its balance fraction")
    } else {
        expect(false, "DeepSeek usage fraction exists with the default total")
    }

    let popover = PopoverViewController(store: store, onOpenSettings: {})
    _ = popover.view
    let size = popover.preferredSize
    popover.view.frame = NSRect(origin: .zero, size: size)
    popover.view.layoutSubtreeIfNeeded()

    let cards = allViews(CardView.self, in: popover.view)
    expectEqual(cards.count, 3, "every provider card draws a meter")
    if let card = cards.first(where: { containsText($0, "DeepSeek") }),
       let fraction = card.usageFraction {
        expect(abs(fraction - 0.8205) < 0.0001, "DeepSeek meter fills its used share")
        expect(card.toolTip?.contains("已使用") == true, "the meter tooltip explains usage")
    } else {
        expect(false, "DeepSeek card exposes its usage fraction")
    }
    if let card = cards.first(where: { containsText($0, "MiniMax") }),
       let fraction = card.usageFraction {
        expect(abs(fraction - 0.08) < 0.0001, "MiniMax meter fills used (100 - 92) percent")
    } else {
        expect(false, "MiniMax card exposes its usage fraction")
    }
    if let card = cards.first(where: { containsText($0, "OpenAI") }),
       let fraction = card.usageFraction {
        expect(abs(fraction - 0.73) < 0.0001, "Sub2API meter fills used (100 - 27) percent")
    } else {
        expect(false, "Sub2API card exposes its usage fraction")
    }
    expect(CardView.warns(for: 0.80), "eighty percent usage turns the meter to warning color")
    expect(!CardView.warns(for: 0.79), "usage below eighty percent keeps the brand color")
    expect(!CardView.warns(for: nil), "missing usage data does not enable warning color")

    let fields = allTextFields(in: popover.view)
    let values = fields.filter {
        ["¥17.95", "CNY", "92%", "27%", "周剩余"].contains($0.stringValue)
    }
    expectEqual(values.count, 6, "every value and unit label is present")
    let rightEdges = values.map {
        $0.convert($0.bounds, to: popover.view).maxX
    }
    expect(
        rightEdges.allSatisfy { abs($0 - rightEdges[0]) < 0.6 },
        "balances, remaining quotas and units all share the far-right edge"
    )

    func rect(_ text: String) -> NSRect? {
        guard let field = fields.first(where: { $0.stringValue == text }) else { return nil }
        return field.convert(field.bounds, to: popover.view)
    }
    guard let amount = rect("¥17.95"), let amountUnit = rect("CNY"),
          let maxPercent = rect("92%"), let sub2apiPercent = rect("27%") else {
        expect(false, "value labels can be measured")
        return
    }
    expect(amountUnit.midY < amount.midY, "the CNY unit sits below the balance")
    let captions = fields.filter { $0.stringValue == "周剩余" }
        .map { $0.convert($0.bounds, to: popover.view).midY }
        .sorted(by: >)
    expect(captions.count == 2, "both weekly cards have a unit below the percentage")
    if captions.count == 2 {
        expect(captions[0] < maxPercent.midY, "MiniMax unit sits below its percentage")
        expect(captions[1] < sub2apiPercent.midY, "Sub2API unit sits below its percentage")
    }
    expect(
        !fields.contains { $0.stringValue.contains("USD") || $0.stringValue.contains("$0.00") },
        "the secondary DeepSeek USD balance is not shown"
    )

    guard let title = fields.first(where: { $0.stringValue == "OpenAI" }),
          let resetButton = findView(in: popover.view, where: {
              (button: NSButton) in button.accessibilityLabel() == "查询重置卡"
          }) else {
        expect(false, "OpenAI title and reset-card button are measurable")
        return
    }
    expectEqual(resetButton.attributedTitle.string, "1 张重置卡", "reset-card count uses the new wording")
    let titleRect = title.convert(title.bounds, to: popover.view)
    let buttonRect = resetButton.convert(resetButton.bounds, to: popover.view)
    expect(buttonRect.midY < titleRect.midY - 3, "reset-card count is back on the meta line, not beside the title")
    expect(
        fields.contains { $0.stringValue.hasSuffix("后重置") },
        "reset time uses a relative countdown"
    )

    var plainSnapshot = PopoverSnapshot(store: store)
    plainSnapshot.sub2apiCodexStyle = false
    let plainPopover = PopoverViewController(
        snapshot: plainSnapshot,
        actions: PopoverActions(refresh: {}, openSettings: {}, queryResetCredits: {})
    )
    _ = plainPopover.view
    expect(containsText(plainPopover.view, "Sub2API"), "non-Codex style keeps the Sub2API title")
    expect(!containsText(plainPopover.view, "OpenAI"), "non-Codex style does not show OpenAI")

    let requestsBeforeResetQuery = MockAPI.hosts.count
    resetButton.performClick(nil)
    await waitUntilIdle(store)
    expectEqual(
        MockAPI.hosts.count,
        requestsBeforeResetQuery + 1,
        "the inline reset-card count still triggers a read-only query"
    )
}

private func testRelativeResetFormatting() {
    let reference = Date(timeIntervalSince1970: 1_800_000_000)
    expectEqual(
        Format.relativeReset(
            reference.addingTimeInterval(6 * 86_400 + 14 * 3_600 + 59 * 60),
            reference: reference
        ),
        "6 天 14 小时后重置",
        "days and hours are spelled out"
    )
    expectEqual(
        Format.relativeReset(reference.addingTimeInterval(6 * 86_400), reference: reference),
        "6 天后重置",
        "a whole-day countdown omits zero hours"
    )
    expectEqual(
        Format.relativeReset(reference.addingTimeInterval(2 * 3_600 + 15 * 60), reference: reference),
        "2 小时后重置",
        "an hour-scale countdown is rounded down to hours"
    )
    expectEqual(
        Format.relativeReset(reference.addingTimeInterval(45 * 60), reference: reference),
        "45 分钟后重置",
        "a minute-scale countdown uses minutes"
    )
    expectEqual(
        Format.relativeReset(reference.addingTimeInterval(30), reference: reference),
        "即将重置",
        "less than a minute is imminent"
    )
    expectEqual(
        Format.relativeReset(reference.addingTimeInterval(-1), reference: reference),
        "已重置",
        "a past reset time is shown as reset"
    )
    expectEqual(
        Format.relativeReset(nil, reference: reference),
        "重置时间未知",
        "a missing reset time keeps a fallback"
    )
}

private struct RasterStats {
    let opaque: Int
    let maxSaturation: CGFloat
    let minBrightness: CGFloat
}

@MainActor
private func rasterStats(_ image: NSImage, pixels: Int = 88) -> RasterStats? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

    let rect = NSRect(x: 0, y: 0, width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSColor.clear.setFill()
    NSBezierPath(rect: rect).fill()
    image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()

    var opaque = 0
    var maxSaturation: CGFloat = 0
    var minBrightness: CGFloat = 1
    for y in 0..<bitmap.pixelsHigh {
        for x in 0..<bitmap.pixelsWide {
            guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                  color.alphaComponent > 0.5 else { continue }
            let high = max(color.redComponent, color.greenComponent, color.blueComponent)
            let low = min(color.redComponent, color.greenComponent, color.blueComponent)
            opaque += 1
            maxSaturation = max(maxSaturation, high - low)
            minBrightness = min(minBrightness, high)
        }
    }
    return RasterStats(opaque: opaque, maxSaturation: maxSaturation, minBrightness: minBrightness)
}

@MainActor
private func findView<T: NSView>(in root: NSView, where predicate: (T) -> Bool) -> T? {
    if let match = root as? T, predicate(match) { return match }
    for child in root.subviews {
        if let match = findView(in: child, where: predicate) { return match }
    }
    return nil
}

@MainActor
private func allViews<T: NSView>(_ type: T.Type, in root: NSView) -> [T] {
    var matches: [T] = []
    func visit(_ view: NSView) {
        if let match = view as? T { matches.append(match) }
        for child in view.subviews { visit(child) }
    }
    visit(root)
    return matches
}

@MainActor
private func switchNamed(_ label: String, in root: NSView) -> NSSwitch? {
    findView(in: root) { (toggle: NSSwitch) in toggle.accessibilityLabel() == label }
}

@MainActor
private func segmentedControlNamed(_ label: String, in root: NSView) -> NSSegmentedControl? {
    findView(in: root) { (control: NSSegmentedControl) in
        control.accessibilityLabel() == label
    }
}

@MainActor
private func textFieldNamed(_ label: String, in root: NSView) -> NSTextField? {
    findView(in: root) { (field: NSTextField) in field.accessibilityLabel() == label }
}

@MainActor
private func buttonTitled(_ title: String, in root: NSView) -> NSButton? {
    findView(in: root) { (button: NSButton) in button.title == title }
}

@MainActor
private func containsText(_ root: NSView, _ text: String) -> Bool {
    findView(in: root) { (label: NSTextField) in label.stringValue == text } != nil
}

@MainActor
private func containsImageLabel(_ label: String, in root: NSView) -> Bool {
    findView(in: root) { (image: NSImageView) in image.accessibilityLabel() == label } != nil
}

@MainActor
private func allTextFields(in root: NSView) -> [NSTextField] {
    var fields: [NSTextField] = []
    func visit(_ view: NSView) {
        if let field = view as? NSTextField, !field.stringValue.isEmpty {
            fields.append(field)
        }
        for child in view.subviews { visit(child) }
    }
    visit(root)
    return fields
}

@main
struct DisplayTests {
    @MainActor
    static func main() async {
        _ = NSApplication.shared
        do {
            testRelativeResetFormatting()
            try await testProviderGating()
            try await testSettingsSwitches()
            try await testCardValueLayout()
        } catch {
            failures += 1
            print("FAIL uncaught error: \(error)")
        }
        print("\(checks - failures)/\(checks) display checks passed")
        exit(failures == 0 ? 0 : 1)
    }
}
