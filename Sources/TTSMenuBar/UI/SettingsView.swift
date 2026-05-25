import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let provider: TTSProvider
    let keychain: KeychainStore
    let selectionService: TextSelectionService
    let onShortcutChanged: () -> Void

    @StateObject private var shortcutRecorder = ShortcutRecorder()
    @State private var apiKey = ""
    @State private var statusMessage = ""
    @State private var isValidating = false

    private var models: [TTSModel] {
        provider.listModels()
    }

    private var voices: [TTSVoice] {
        provider.listVoices(model: settings.model)
    }

    var body: some View {
        Form {
            Section("服务商") {
                HStack {
                    Text("当前服务商")
                    Spacer()
                    Text(provider.displayName)
                        .foregroundStyle(.secondary)
                }

                SecureField("DashScope API Key", text: $apiKey)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("保存 API Key") {
                        saveAPIKey()
                    }
                    Button("清除") {
                        clearAPIKey()
                    }
                    Button(isValidating ? "验证中..." : "验证") {
                        validateAPIKey()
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

            Section("阿里百炼高级设置") {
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
            apiKey = (try? keychain.read(account: "DASHSCOPE_API_KEY")) ?? ""
            ensureValidVoice()
        }
    }

    private func saveAPIKey() {
        do {
            try keychain.write(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), account: "DASHSCOPE_API_KEY")
            statusMessage = "API Key 已保存到 Keychain。"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func clearAPIKey() {
        do {
            try keychain.delete(account: "DASHSCOPE_API_KEY")
            apiKey = ""
            statusMessage = "API Key 已清除。"
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func validateAPIKey() {
        isValidating = true
        statusMessage = ""
        Task {
            do {
                try await provider.validateCredential(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
                await MainActor.run {
                    isValidating = false
                    statusMessage = "API Key 格式已提交验证；若服务端拒绝，合成时会返回具体错误。"
                }
            } catch {
                await MainActor.run {
                    isValidating = false
                    statusMessage = error.localizedDescription
                }
            }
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
