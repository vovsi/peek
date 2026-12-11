import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let gesture = GestureController()
    private var trustTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateIcon()

        TouchMonitor.shared.onFrame = { [weak self] frame in self?.gesture.handle(frame) }
        TouchMonitor.shared.startMonitoring()

        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            TouchMonitor.shared.restart()
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { _ in
            TouchMonitor.shared.restart()
        }

        if !WindowMover.isTrusted {
            WindowMover.requestTrust()
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard WindowMover.isTrusted else { return }
                timer.invalidate()
                self?.updateIcon()
            }
        }

        let updater = Updater.shared
        updater.onChange = { [weak self] in self?.updateIcon() }
        updater.onNewUpdate = { [weak self] commit in self?.promptUpdate(commit: commit) }
        updater.startPeriodicChecks()
    }

    func applicationWillTerminate(_ notification: Notification) {
        TouchMonitor.shared.stopMonitoring()
    }

    // MARK: - Status icon

    private func updateIcon() {
        let symbol: String
        if !WindowMover.isTrusted {
            symbol = "exclamationmark.triangle"
        } else if case .available = Updater.shared.state {
            symbol = "arrow.down.circle"
        } else {
            symbol = Settings.shared.isEnabled ? "macwindow.on.rectangle" : "macwindow"
        }
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Peek")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.appearsDisabled = !Settings.shared.isEnabled
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let settings = Settings.shared

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let commit = Updater.shared.localCommit.prefix(7)
        let header = NSMenuItem(title: "Peek \(version)" + (commit.isEmpty ? "" : " (\(commit))"),
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !WindowMover.isTrusted {
            menu.addItem(item(L10n.t("menu.grantAccess"), #selector(grantAccess)))
        }
        if !TouchMonitor.shared.isAvailable {
            let warn = NSMenuItem(title: L10n.t("menu.noTrackpadSupport"), action: nil, keyEquivalent: "")
            warn.isEnabled = false
            menu.addItem(warn)
        }
        menu.addItem(.separator())

        let enabled = item(L10n.t("menu.enabled"), #selector(toggleEnabled))
        enabled.state = settings.isEnabled ? .on : .off
        menu.addItem(enabled)

        let fingers = NSMenu()
        for count in Settings.fingerOptions {
            let entry = item(L10n.t("menu.fingers.count", count), #selector(selectFingers(_:)))
            entry.tag = count
            entry.state = settings.fingerCount == count ? .on : .off
            fingers.addItem(entry)
        }
        menu.addItem(submenu(L10n.t("menu.fingers"), fingers))

        let speed = NSMenu()
        for (index, option) in Settings.sensitivityOptions.enumerated() {
            let entry = item(L10n.t(option.key), #selector(selectSpeed(_:)))
            entry.tag = index
            entry.state = abs(settings.sensitivity - option.value) < 0.01 ? .on : .off
            speed.addItem(entry)
        }
        menu.addItem(submenu(L10n.t("menu.speed"), speed))

        let language = NSMenu()
        for lang in Language.allCases {
            let entry = item(lang.nativeName, #selector(selectLanguage(_:)))
            entry.representedObject = lang.rawValue
            entry.state = settings.language == lang ? .on : .off
            language.addItem(entry)
        }
        menu.addItem(submenu(L10n.t("menu.language"), language))

        let login = item(L10n.t("menu.launchAtLogin"), #selector(toggleLaunchAtLogin))
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        addUpdateItems(to: menu)
        menu.addItem(item(L10n.t("menu.trackpadSettings"), #selector(openTrackpadSettings)))

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L10n.t("menu.quit"), action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
    }

    private func addUpdateItems(to menu: NSMenu) {
        let updater = Updater.shared
        switch updater.state {
        case .available(let commit):
            menu.addItem(item(L10n.t("menu.update.install", String(commit.prefix(7))), #selector(installUpdate)))
        case .updating:
            menu.addItem(disabled(L10n.t("menu.update.updating")))
        case .checking:
            menu.addItem(disabled(L10n.t("menu.update.checking")))
        case .notConfigured:
            menu.addItem(disabled(L10n.t("menu.update.notConfigured")))
        case .upToDate:
            menu.addItem(disabled(L10n.t("menu.update.upToDate")))
            menu.addItem(item(L10n.t("menu.update.check"), #selector(checkForUpdates)))
        case .failed(let message):
            menu.addItem(disabled(message))
            menu.addItem(item(L10n.t("menu.update.check"), #selector(checkForUpdates)))
        case .idle:
            menu.addItem(item(L10n.t("menu.update.check"), #selector(checkForUpdates)))
        }
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    // MARK: - Actions

    @objc private func grantAccess() {
        WindowMover.requestTrust()
        NSWorkspace.shared.open(URL(string:
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    @objc private func toggleEnabled() {
        Settings.shared.isEnabled.toggle()
        updateIcon()
    }

    @objc private func selectFingers(_ sender: NSMenuItem) {
        Settings.shared.fingerCount = sender.tag
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        Settings.shared.sensitivity = Settings.sensitivityOptions[sender.tag].value
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let lang = Language(rawValue: raw) else { return }
        Settings.shared.language = lang
    }

    @objc private func toggleLaunchAtLogin() {
        LoginItem.setEnabled(!LoginItem.isEnabled)
    }

    @objc private func checkForUpdates() {
        Updater.shared.check(userInitiated: true)
    }

    @objc private func installUpdate() {
        Updater.shared.installUpdate()
    }

    @objc private func openTrackpadSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Trackpad-Settings.extension")!)
    }

    private func promptUpdate(commit: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L10n.t("alert.update.title")
        alert.informativeText = L10n.t("alert.update.text", String(commit.prefix(7)))
        alert.addButton(withTitle: L10n.t("alert.update.install"))
        alert.addButton(withTitle: L10n.t("alert.update.later"))
        if alert.runModal() == .alertFirstButtonReturn {
            Updater.shared.installUpdate()
        }
    }
}
