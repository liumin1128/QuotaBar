import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let popover = NSPopover()
    private let contextMenu = NSMenu(title: "额度条")
    private var refreshMenuItem: NSMenuItem?
    private var store: QuotaStore!
    private var statusItem: NSStatusItem!
    private var statusBarIcon: NSImage?
    private var popoverController: PopoverViewController!
    private var settingsController: SettingsWindowController?
    private var refreshTimer: Timer?
    private var forcedAppearance: NSAppearance?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if CommandLine.arguments.contains("--light") {
            forcedAppearance = NSAppearance(named: .aqua)
        } else if CommandLine.arguments.contains("--dark") {
            forcedAppearance = NSAppearance(named: .darkAqua)
        }
        NSApp.appearance = forcedAppearance
        store = QuotaStore()

        setupContextMenu()
        setupStatusItem()
        setupPopover()

        store.onChange = { [weak self] in
            self?.storeDidChange()
        }

        let shouldOnboard = store.needsOnboarding
        store.refreshAll()
        storeDidChange()
        startTimer()

        if shouldOnboard {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.store.markOnboardingShown()
                self.openSettings()
            }
        }

        if CommandLine.arguments.contains("--show-popover") {
            // Give the status item one run-loop turn to enter the menu bar.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.showPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        refreshTimer?.invalidate()
        store?.cancelAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let baseImage = NSImage(
            systemSymbolName: "chart.bar.fill",
            accessibilityDescription: "额度条"
        ) ?? NSImage(
            systemSymbolName: "chart.bar",
            accessibilityDescription: "额度条"
        ) ?? NSImage()
        let image = baseImage.withSymbolConfiguration(
            NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        ) ?? baseImage
        image.isTemplate = true
        statusBarIcon = image
        button.image = image
        button.imagePosition = .imageLeading
        button.imageHugsTitle = true
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.title = ""
        button.setAccessibilityLabel("额度条")
        button.setAccessibilityHelp("点击查看各平台额度；右键打开菜单")
    }

    private func setupContextMenu() {
        let refresh = NSMenuItem(
            title: "立即刷新",
            action: #selector(refreshAllAction),
            keyEquivalent: ""
        )
        refresh.target = self
        contextMenu.addItem(refresh)
        refreshMenuItem = refresh

        let open = NSMenuItem(
            title: "打开额度条",
            action: #selector(openPopoverAction),
            keyEquivalent: ""
        )
        open.target = self
        contextMenu.addItem(open)
        contextMenu.addItem(.separator())

        let settings = NSMenuItem(
            title: "设置…",
            action: #selector(openSettingsAction),
            keyEquivalent: ","
        )
        settings.target = self
        contextMenu.addItem(settings)
        contextMenu.addItem(.separator())

        let quit = NSMenuItem(
            title: "退出额度条",
            action: #selector(quitAction),
            keyEquivalent: "q"
        )
        quit.target = self
        contextMenu.addItem(quit)
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
        popover.appearance = forcedAppearance

        let controller = PopoverViewController(
            store: store,
            onOpenSettings: { [weak self] in self?.openSettings() }
        )
        controller.onPreferredSizeChange = { [weak self] size in
            self?.popover.contentSize = size
        }
        popoverController = controller
        popover.contentViewController = controller
        _ = controller.view
        controller.reloadFromStore()
        popover.contentSize = controller.preferredSize
    }

    private func startTimer() {
        let timer = Timer(
            timeInterval: 300,
            target: self,
            selector: #selector(timerFired),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    @objc private func timerFired() {
        store.refreshAll()
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let secondary = event?.type == .rightMouseUp
            || (event?.type == .leftMouseUp && event?.modifierFlags.contains(.control) == true)
        if secondary {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard !popover.isShown, let button = statusItem.button else { return }
        popoverController.reloadFromStore()
        popover.contentSize = popoverController.preferredSize
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showContextMenu() {
        if popover.isShown {
            popover.performClose(nil)
        }
        guard let button = statusItem.button else { return }
        refreshMenuItem?.isEnabled = !store.anyLoading
        statusItem.menu = contextMenu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func refreshAllAction() {
        store.refreshAll()
    }

    @objc private func openPopoverAction() {
        DispatchQueue.main.async { [weak self] in
            self?.showPopover()
        }
    }

    @objc private func openSettingsAction() {
        openSettings()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    private func openSettings() {
        if popover.isShown {
            popover.performClose(nil)
        }
        if settingsController == nil {
            settingsController = SettingsWindowController(store: store)
        }
        settingsController?.showAndActivate()
    }

    func popoverWillShow(_ notification: Notification) {
        store.refreshIfStale()
    }

    func popoverDidShow(_ notification: Notification) {
        popover.contentSize = popoverController.preferredSize
    }

    private func storeDidChange() {
        updateStatusItem()
        popoverController.reloadFromStore()
        refreshMenuItem?.isEnabled = !store.anyLoading
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        switch store.config.statusBarMode {
        case .numbers:
            button.image = statusBarIcon
            button.imagePosition = .imageLeading
            button.title = store.statusBarTitle()
            button.setAccessibilityHelp("点击查看各平台额度；右键打开菜单")
        case .rings, .whiteRings:
            let rings = StatusBarRings.currentRings(for: store)
            if rings.contains(where: { $0 != nil }) {
                let white = store.config.statusBarMode == .whiteRings
                button.image = StatusBarRings.image(rings: rings, white: white)
                button.imagePosition = .imageOnly
                button.title = ""
                button.setAccessibilityHelp(
                    "\(white ? "纯白" : "")同心圆环显示各供应商额度：由内到外依次为 DeepSeek、MiniMax、Sub2API；点击打开面板，右键打开菜单"
                )
            } else {
                button.image = statusBarIcon
                button.imagePosition = .imageLeading
                button.title = ""
                button.setAccessibilityHelp("点击打开面板；右键打开菜单")
            }
        case .iconOnly:
            button.image = statusBarIcon
            button.imagePosition = .imageLeading
            button.title = ""
            button.setAccessibilityHelp("点击打开面板；右键打开菜单")
        }
    }

}
