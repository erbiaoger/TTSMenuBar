import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let providers: [TTSProvider]
    let credentialStore: TTSCredentialStore
    let selectionService: TextSelectionService
    let onShortcutChanged: () -> Void

    @StateObject private var shortcutRecorder = ShortcutRecorder()
    @State private var credentialValues: [String: String] = [:]
    @State private var statusMessage = ""
    @State private var isValidating = false

    private var provider: TTSProvider {
        providers.first { $0.id == settings.providerID } ?? providers[0]
    }

    private var models: [TTSModel] {
        provider.listModels()
    }

    private var voices: [TTSVoice] {
        provider.listVoices(model: settings.model)
    }

    var body: some View {
        Form {
            Section("服务商") {
                Picker("当前服务商", selection: $settings.providerID) {
                    ForEach(providers, id: \.id) { provider in
                        Text(provider.displayName).tag(provider.id)
                    }
                }
                .onChange(of: settings.providerID) { _ in
                    ensureValidModel()
                    ensureValidVoice()
                    loadCredentials()
                }

                ForEach(provider.credentialFields) { field in
                    if field.isSecret {
                        SecureField(field.placeholder, text: credentialBinding(for: field.id))
                            .textFieldStyle(.roundedBorder)
                    } else {
                        TextField(field.placeholder, text: credentialBinding(for: field.id))
                            .textFieldStyle(.roundedBorder)
                    }
                }

                HStack {
                    Button("保存凭据") {
                        saveCredentials()
                    }
                    Button("清除") {
                        clearCredentials()
                    }
                    Button(isValidating ? "验证中..." : "验证") {
                        validateCredentials()
                    }
                    .disabled(isValidating)
                }
            }

            Section("语音") {
                Picker("模型", selection: $settings.model) {
                    ForEach(models) { model in
                        Text("\(model.name) (\(model.transport.rawValue))").tag(model.id)
                    }
                }
                .onChange(of: settings.model) { _ in
                    ensureValidVoice()
                }

                Picker("音色", selection: $settings.voice) {
                    ForEach(voices) { voice in
                        Text("\(voice.name) - \(voice.language)").tag(voice.id)
                    }
                }

                HStack {
                    Text("速度")
                    Slider(value: $settings.speed, in: 0.5...3.0, step: 0.05)
                    Text(settings.speed, format: .number.precision(.fractionLength(2)))
                        .frame(width: 48, alignment: .trailing)
                }

                Picker("输出格式", selection: $settings.outputFormat) {
                    Text("PCM").tag("pcm")
                    Text("WAV").tag("wav")
                }

                TextField("风格指令", text: $settings.styleInstruction, axis: .vertical)
                    .lineLimit(2...4)
            }

            Section("高级设置") {
                Stepper("音量：\(settings.volume)", value: $settings.volume, in: 0...100)
                HStack {
                    Text("音高")
                    Slider(value: $settings.pitch, in: 0.5...2.0, step: 0.05)
                    Text(settings.pitch, format: .number.precision(.fractionLength(2)))
                        .frame(width: 48, alignment: .trailing)
                }
            }

            Section("快捷键") {
                HStack {
                    Text(settings.shortcutDescription)
                    Spacer()
                    Button(shortcutRecorder.isRecording ? "按下新快捷键..." : "录制快捷键") {
                        shortcutRecorder.start(settings: settings) {
                            onShortcutChanged()
                        }
                    }
                }
            }

            Section("权限与隐私") {
                HStack {
                    Text("辅助功能权限")
                    Spacer()
                    Text(selectionService.isAccessibilityTrusted() ? "已授权" : "未授权")
                        .foregroundStyle(selectionService.isAccessibilityTrusted() ? .green : .orange)
                }

                Button("打开辅助功能授权提示") {
                    selectionService.promptForAccessibilityPermission()
                }

                Text("选中文本会发送给当前云端服务商进行 AI 语音合成。API Key 保存在 macOS Keychain。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if !statusMessage.isEmpty {
                Section("状态") {
                    Text(statusMessage)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(20)
        .frame(width: 560)
        .onAppear {
            ensureValidModel()
            ensureValidVoice()
            loadCredentials()
        }
    }

    private func credentialBinding(for fieldID: String) -> Binding<String> {
        Binding(
            get: { credentialValues[fieldID] ?? "" },
            set: { credentialValues[fieldID] = $0 }
        )
    }

    private func loadCredentials() {
        do {
            credentialValues = try credentialStore.read(provider: provider).values
            statusMessage = ""
        } catch {
            credentialValues = [:]
            statusMessage = error.localizedDescription
        }
    }

    private func saveCredentials() {
        do {
            let values = provider.credentialFields.reduce(into: [String: String]()) { result, field in
                result[field.id] = credentialValues[field.id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            try credentialStore.write(TTSCredentials(values: values), provider: provider)
            statusMessage = "\(provider.displayName) 凭据已保存到 Keychain。"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func clearCredentials() {
        do {
            try credentialStore.delete(provider: provider)
            credentialValues = [:]
            statusMessage = "\(provider.displayName) 凭据已清除。"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func validateCredentials() {
        isValidating = true
        statusMessage = ""
        Task {
            do {
                let values = await MainActor.run { credentialValues }
                try await provider.validateCredential(TTSCredentials(values: values))
                await MainActor.run {
                    isValidating = false
                    statusMessage = "\(provider.displayName) 凭据格式已验证；若服务端拒绝，合成时会返回具体错误。"
                }
            } catch {
                await MainActor.run {
                    isValidating = false
                    statusMessage = error.localizedDescription
                }
            }
        }
    }

    private func ensureValidModel() {
        if !models.contains(where: { $0.id == settings.model }) {
            settings.model = provider.defaultModel
        }
    }

    private func ensureValidVoice() {
        if !voices.contains(where: { $0.id == settings.voice }), let first = voices.first {
            settings.voice = first.id
        }
    }
}

final class ShortcutRecorder: ObservableObject {
    @Published var isRecording = false
    private var monitor: Any?

    func start(settings: AppSettings, onComplete: @escaping () -> Void) {
        stop()
        isRecording = true

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak settings] event in
            guard let self, let settings else { return event }
            let modifiers = HotKeyDescriptor.carbonModifiers(from: event)
            guard modifiers != 0 else { return nil }

            settings.keyCode = UInt32(event.keyCode)
            settings.modifiers = modifiers
            self.stop()
            onComplete()
            return nil
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
    }
}
