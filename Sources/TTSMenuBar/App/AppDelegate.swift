import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings.shared
    private let credentialStore = TTSCredentialStore()
    private let selectionService = TextSelectionService()
    private let speedOptions: [Double] = [0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0]

    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var settingsWindow: NSWindow?
    private var speechCoordinator: SpeechCoordinator?
    private var hotKey: GlobalHotKey?
    private var cancellables = Set<AnyCancellable>()
    private var currentProvider: TTSProvider {
        TTSProviderRegistry.provider(id: selectedProfile.providerID)
    }
    private var selectedProfile: TTSProfile {
        settings.selectedProfile
    }

    private var speakMenuItems: [TTSProfile.ID: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        sanitizeCurrentSettings()
        speechCoordinator = SpeechCoordinator(settings: settings, credentialStore: credentialStore)
        setupMenu()
        setupHotKey()
        observeShortcutChanges()
    }

    func applicationWillTerminate(_ notification: Notification) {
        speechCoordinator?.stop()
        hotKey?.unregister()
    }

    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        configureStatusButton(item.button)

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
        statusMenu = menu
        rebuildMenu()
        refreshMenuTitle()
    }

    private func configureStatusButton(_ button: NSStatusBarButton?) {
        guard let button else { return }
        if let image = NSImage(systemSymbolName: "speaker.wave.2.fill", accessibilityDescription: "TTSMenuBar") {
            image.isTemplate = true
            button.image = image
            button.title = ""
        } else {
            button.image = nil
            button.title = "TTS"
        }
        button.toolTip = "TTSMenuBar"
    }

    private func setupHotKey() {
        if hotKey == nil {
            hotKey = GlobalHotKey { [weak self] hotKeyID in
                DispatchQueue.main.async {
                    self?.handleHotKey(id: hotKeyID)
                }
            }
        }

        do {
            try hotKey?.register(TTSProfile.ID.allCases.map {
                HotKeyRegistration(id: hotKeyRegistrationID(for: $0), keyCode: $0.keyCode, modifiers: $0.modifiers)
            })
            refreshMenuTitle()
        } catch {
            showError(error)
        }
    }

    private func observeShortcutChanges() {
        settings.$profiles
            .dropFirst()
            .sink { [weak self] _ in
                self?.sanitizeCurrentSettings()
                self?.rebuildMenu()
            }
            .store(in: &cancellables)

        settings.$selectedProfileID
            .dropFirst()
            .sink { [weak self] _ in
                self?.sanitizeCurrentSettings()
                self?.rebuildMenu()
            }
            .store(in: &cancellables)
    }

    private func sanitizeCurrentSettings() {
        for profileID in TTSProfile.ID.allCases {
            let profile = settings.profile(profileID)
            let provider = TTSProviderRegistry.provider(id: profile.providerID)
            var sanitized = profile

            let modelIDs = provider.listModels().map(\.id)
            if !modelIDs.contains(sanitized.model) {
                sanitized.model = provider.defaultModel
            }

            let voices = provider.listVoices(model: sanitized.model)
            if !voices.contains(where: { $0.id == sanitized.voice }), let firstVoice = voices.first {
                sanitized.voice = firstVoice.id
            }

            if sanitized != profile {
                settings.updateProfile(profileID) { $0 = sanitized }
            }
        }
    }

    private func refreshMenuTitle() {
        let isSpeaking = speechCoordinator?.isSpeaking ?? false
        for profileID in TTSProfile.ID.allCases {
            let title = isSpeaking ? "停止朗读" : "朗读选中文本 - \(profileID.displayName)"
            speakMenuItems[profileID]?.title = "\(title) (\(profileID.shortcutDescription))"
        }
    }

    private func rebuildMenu() {
        refreshMenuTitle()
        guard let menu = statusMenu else { return }
        menu.removeAllItems()

        for profileID in TTSProfile.ID.allCases {
            let speakItem = speakMenuItems[profileID] ?? NSMenuItem()
            speakItem.target = self
            speakItem.action = #selector(toggleSpeechFromMenu(_:))
            speakItem.representedObject = profileID.rawValue
            speakMenuItems[profileID] = speakItem
            menu.addItem(speakItem)
        }
        menu.addItem(NSMenuItem.separator())

        menu.addItem(makeProfileMenuItem())
        menu.addItem(makeProviderMenuItem())
        menu.addItem(makeModelMenuItem())
        menu.addItem(makeSpeedMenuItem())

        let settingsItem = NSMenuItem(title: "设置...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let permissionItem = NSMenuItem(title: "请求辅助功能权限", action: #selector(requestAccessibilityPermission), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)

        menu.addItem(NSMenuItem.separator())
        let quitItem = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func makeProfileMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "编辑配置: \(selectedProfile.name)", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "编辑配置")

        for profileID in TTSProfile.ID.allCases {
            let profileItem = NSMenuItem(
                title: "\(profileID.displayName) (\(profileID.shortcutDescription))",
                action: #selector(selectProfile(_:)),
                keyEquivalent: ""
            )
            profileItem.target = self
            profileItem.representedObject = profileID.rawValue
            profileItem.state = profileID == settings.selectedProfileIdentifier ? .on : .off
            submenu.addItem(profileItem)
        }

        item.submenu = submenu
        return item
    }

    private func makeProviderMenuItem() -> NSMenuItem {
        let item = NSMenuItem(title: "服务商: \(currentProvider.displayName)", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "服务商")

        for provider in TTSProviderRegistry.all {
            let providerItem = NSMenuItem(
                title: provider.displayName,
                action: #selector(selectProvider(_:)),
                keyEquivalent: ""
            )
            providerItem.target = self
            providerItem.representedObject = provider.id
            providerItem.state = provider.id == selectedProfile.providerID ? .on : .off
            submenu.addItem(providerItem)
        }

        item.submenu = submenu
        return item
    }

    private func makeModelMenuItem() -> NSMenuItem {
        let provider = currentProvider
        let currentModel = provider.listModels().first(where: { $0.id == selectedProfile.model })
        let item = NSMenuItem(title: "模型", action: nil, keyEquivalent: "")
        let submenu = NSMenu(title: "模型")

        for model in provider.listModels() {
            let modelItem = NSMenuItem(
                title: model.name,
                action: #selector(selectModel(_:)),
                keyEquivalent: ""
            )
            modelItem.target = self
            modelItem.representedObject = model.id
            modelItem.state = model.id == selectedProfile.model ? .on : .off
            submenu.addItem(modelItem)
        }

        item.submenu = submenu
        if let currentModel {
            item.title = "模型: \(currentModel.name)"
        }
        return item
    }

    private func makeSpeedMenuItem() -> NSMenuItem {
        let item = NSMenuItem(
            title: "速度: \(selectedProfile.speed.formatted(.number.precision(.fractionLength(2))))x",
            action: nil,
            keyEquivalent: ""
        )
        let submenu = NSMenu(title: "速度")

        for speed in speedOptions {
            let speedItem = NSMenuItem(
                title: "\(speed.formatted(.number.precision(.fractionLength(2))))x",
                action: #selector(selectSpeed(_:)),
                keyEquivalent: ""
            )
            speedItem.target = self
            speedItem.representedObject = speed
            speedItem.state = abs(speed - selectedProfile.speed) < 0.001 ? .on : .off
            submenu.addItem(speedItem)
        }

        item.submenu = submenu
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    @objc private func toggleSpeechFromMenu(_ sender: NSMenuItem) {
        guard let rawProfileID = sender.representedObject as? String,
              let profileID = TTSProfile.ID(rawValue: rawProfileID) else {
            return
        }
        toggleSpeech(profileID: profileID)
    }

    private func handleHotKey(id: UInt32) {
        guard let profileID = TTSProfile.ID.allCases.first(where: { hotKeyRegistrationID(for: $0) == id }) else {
            return
        }
        toggleSpeech(profileID: profileID)
    }

    private func toggleSpeech(profileID: TTSProfile.ID) {
        guard let speechCoordinator else { return }

        if speechCoordinator.isSpeaking {
            speechCoordinator.stop()
            refreshMenuTitle()
            return
        }

        refreshMenuTitle()
        Task {
            do {
                let text = try await selectionService.selectedText()
                let profile = settings.profile(profileID)
                await MainActor.run {
                    speechCoordinator.speak(text, profile: profile, onError: { [weak self] error in
                        self?.refreshMenuTitle()
                        self?.showError(error)
                    }, onFinished: { [weak self] in
                        self?.refreshMenuTitle()
                    })
                    refreshMenuTitle()
                }
            } catch {
                await MainActor.run {
                    refreshMenuTitle()
                    showError(error)
                }
            }
        }
    }

    @objc private func openSettings() {
        if let settingsWindow {
            settingsWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = SettingsView(
            settings: settings,
            providers: TTSProviderRegistry.all,
            credentialStore: credentialStore,
            selectionService: selectionService,
            onShortcutChanged: { [weak self] in
                self?.setupHotKey()
            }
        )

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 680),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "TTSMenuBar 设置"
        window.contentView = NSHostingView(rootView: view)
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    @objc private func selectProvider(_ sender: NSMenuItem) {
        guard let providerID = sender.representedObject as? String else { return }
        settings.updateSelectedProfile { $0.providerID = providerID }
        sanitizeCurrentSettings()
        rebuildMenu()
    }

    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard let rawProfileID = sender.representedObject as? String,
              let profileID = TTSProfile.ID(rawValue: rawProfileID) else {
            return
        }
        settings.selectProfile(profileID)
        sanitizeCurrentSettings()
        rebuildMenu()
    }

    @objc private func requestAccessibilityPermission() {
        selectionService.promptForAccessibilityPermission()
    }

    @objc private func selectModel(_ sender: NSMenuItem) {
        guard let modelID = sender.representedObject as? String else { return }
        settings.updateSelectedProfile { $0.model = modelID }

        let voices = currentProvider.listVoices(model: modelID)
        if !voices.contains(where: { $0.id == selectedProfile.voice }), let firstVoice = voices.first {
            settings.updateSelectedProfile { $0.voice = firstVoice.id }
        }
        rebuildMenu()
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        guard let speed = sender.representedObject as? Double else { return }
        settings.updateSelectedProfile { $0.speed = speed }
        rebuildMenu()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "TTSMenuBar"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }
}

private func hotKeyRegistrationID(for profileID: TTSProfile.ID) -> UInt32 {
    switch profileID {
    case .current:
        return 1
    case .chinese:
        return 2
    }
}
