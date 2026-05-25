import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings.shared
    private let keychain = KeychainStore.shared
    private let selectionService = TextSelectionService()
    private let provider = DashScopeTTSProvider()
    private let speedOptions: [Double] = [0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0]

    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var settingsWindow: NSWindow?
    private var speechCoordinator: SpeechCoordinator?
    private var hotKey: GlobalHotKey?
    private var cancellables = Set<AnyCancellable>()

    private lazy var speakMenuItem = NSMenuItem(
        title: "朗读选中文本",
        action: #selector(toggleSpeech),
        keyEquivalent: ""
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        sanitizeCurrentSettings()
        speechCoordinator = SpeechCoordinator(provider: provider, settings: settings)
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
            hotKey = GlobalHotKey { [weak self] in
                DispatchQueue.main.async {
                    self?.toggleSpeech()
                }
            }
        }

        do {
            try hotKey?.register(keyCode: settings.keyCode, modifiers: settings.modifiers)
            refreshMenuTitle()
        } catch {
            showError(error)
        }
    }

    private func observeShortcutChanges() {
        settings.$keyCode
            .dropFirst()
            .sink { [weak self] _ in self?.setupHotKey() }
            .store(in: &cancellables)

        settings.$modifiers
            .dropFirst()
            .sink { [weak self] _ in self?.setupHotKey() }
            .store(in: &cancellables)

        settings.$model
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildMenu() }
            .store(in: &cancellables)

        settings.$speed
            .dropFirst()
            .sink { [weak self] _ in self?.rebuildMenu() }
            .store(in: &cancellables)
    }

    private func sanitizeCurrentSettings() {
        let modelIDs = provider.listModels().map(\.id)
        if !modelIDs.contains(settings.model) {
            settings.model = "qwen3-tts-instruct-flash-realtime"
        }

        let voices = provider.listVoices(model: settings.model)
        if !voices.contains(where: { $0.id == settings.voice }), let firstVoice = voices.first {
            settings.voice = firstVoice.id
        }
    }

    private func refreshMenuTitle() {
        let suffix = settings.shortcutDescription
        let isSpeaking = speechCoordinator?.isSpeaking ?? false
        speakMenuItem.title = isSpeaking ? "停止朗读 (\(suffix))" : "朗读选中文本 (\(suffix))"
    }

    private func rebuildMenu() {
        refreshMenuTitle()
        guard let menu = statusMenu else { return }
        menu.removeAllItems()

        speakMenuItem.target = self
        menu.addItem(speakMenuItem)
        menu.addItem(NSMenuItem.separator())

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

    private func makeModelMenuItem() -> NSMenuItem {
        let currentModel = provider.listModels().first(where: { $0.id == settings.model })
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
            modelItem.state = model.id == settings.model ? .on : .off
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
            title: "速度: \(settings.speed.formatted(.number.precision(.fractionLength(2))))x",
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
            speedItem.state = abs(speed - settings.speed) < 0.001 ? .on : .off
            submenu.addItem(speedItem)
        }

        item.submenu = submenu
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuildMenu()
    }

    @objc private func toggleSpeech() {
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
                await MainActor.run {
                    speechCoordinator.speak(text, onError: { [weak self] error in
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
            provider: provider,
            keychain: keychain,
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

    @objc private func requestAccessibilityPermission() {
        selectionService.promptForAccessibilityPermission()
    }

    @objc private func selectModel(_ sender: NSMenuItem) {
        guard let modelID = sender.representedObject as? String else { return }
        settings.model = modelID

        let voices = provider.listVoices(model: modelID)
        if !voices.contains(where: { $0.id == settings.voice }), let firstVoice = voices.first {
            settings.voice = firstVoice.id
        }
        rebuildMenu()
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        guard let speed = sender.representedObject as? Double else { return }
        settings.speed = speed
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
