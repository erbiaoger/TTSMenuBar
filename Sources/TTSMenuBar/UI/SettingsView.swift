import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    let providers: [TTSProvider]
    let credentialStore: TTSCredentialStore
    let selectionService: TextSelectionService
    let onShortcutChanged: () -> Void

    @State private var credentialValues: [String: String] = [:]
    @State private var statusMessage = ""
    @State private var isValidating = false

    private var profile: TTSProfile {
        settings.selectedProfile
    }

    private var provider: TTSProvider {
        providers.first { $0.id == profile.providerID } ?? providers[0]
    }

    private var models: [TTSModel] {
        provider.listModels()
    }

    private var voices: [TTSVoice] {
        provider.listVoices(model: profile.model)
    }

    var body: some View {
        Form {
            Section("配置") {
                Picker("当前编辑", selection: selectedProfileBinding()) {
                    ForEach(TTSProfile.ID.allCases) { profileID in
                        Text(profileID.displayName).tag(profileID.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("服务商") {
                Picker("当前服务商", selection: profileStringBinding(\.providerID)) {
                    ForEach(providers, id: \.id) { provider in
                        Text(provider.displayName).tag(provider.id)
                    }
                }
                .onChange(of: profile.providerID) { _ in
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
                Picker("模型", selection: profileStringBinding(\.model)) {
                    ForEach(models) { model in
                        Text("\(model.name) (\(model.transport.rawValue))").tag(model.id)
                    }
                }
                .onChange(of: profile.model) { _ in
                    ensureValidVoice()
                }

                Picker("音色", selection: profileStringBinding(\.voice)) {
                    ForEach(voices) { voice in
                        Text("\(voice.name) - \(voice.language)").tag(voice.id)
                    }
                }

                HStack {
                    Text("速度")
                    Slider(value: profileDoubleBinding(\.speed), in: 0.5...3.0, step: 0.05)
                    Text(profile.speed, format: .number.precision(.fractionLength(2)))
                        .frame(width: 48, alignment: .trailing)
                }

                Picker("输出格式", selection: profileStringBinding(\.outputFormat)) {
                    Text("PCM").tag("pcm")
                    Text("WAV").tag("wav")
                }

                TextField("风格指令", text: profileStringBinding(\.styleInstruction), axis: .vertical)
                    .lineLimit(2...4)
            }

            Section("高级设置") {
                Stepper("音量：\(profile.volume)", value: profileIntBinding(\.volume), in: 0...100)
                HStack {
                    Text("音高")
                    Slider(value: profileDoubleBinding(\.pitch), in: 0.5...2.0, step: 0.05)
                    Text(profile.pitch, format: .number.precision(.fractionLength(2)))
                        .frame(width: 48, alignment: .trailing)
                }
            }

            Section("快捷键") {
                ForEach(TTSProfile.ID.allCases) { profileID in
                    HStack {
                        Text(profileID.displayName)
                        Spacer()
                        Text(profileID.shortcutDescription)
                            .foregroundStyle(.secondary)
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

                Text("选中文本会发送给当前配置使用的云端服务商进行 AI 语音合成。API Key 按服务商共享并保存在 macOS Keychain。")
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

    private func selectedProfileBinding() -> Binding<String> {
        Binding(
            get: { settings.selectedProfileID },
            set: { newValue in
                if let profileID = TTSProfile.ID(rawValue: newValue) {
                    settings.selectProfile(profileID)
                    ensureValidModel()
                    ensureValidVoice()
                    loadCredentials()
                }
            }
        )
    }

    private func profileStringBinding(_ keyPath: WritableKeyPath<TTSProfile, String>) -> Binding<String> {
        Binding(
            get: { profile[keyPath: keyPath] },
            set: { newValue in
                settings.updateSelectedProfile { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    private func profileDoubleBinding(_ keyPath: WritableKeyPath<TTSProfile, Double>) -> Binding<Double> {
        Binding(
            get: { profile[keyPath: keyPath] },
            set: { newValue in
                settings.updateSelectedProfile { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    private func profileIntBinding(_ keyPath: WritableKeyPath<TTSProfile, Int>) -> Binding<Int> {
        Binding(
            get: { profile[keyPath: keyPath] },
            set: { newValue in
                settings.updateSelectedProfile { $0[keyPath: keyPath] = newValue }
            }
        )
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
        if !models.contains(where: { $0.id == profile.model }) {
            settings.updateSelectedProfile { $0.model = provider.defaultModel }
        }
    }

    private func ensureValidVoice() {
        if !voices.contains(where: { $0.id == profile.voice }), let first = voices.first {
            settings.updateSelectedProfile { $0.voice = first.id }
        }
    }
}
