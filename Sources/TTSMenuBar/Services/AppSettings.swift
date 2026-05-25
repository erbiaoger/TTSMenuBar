import Carbon
import Foundation

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published var providerID: String {
        didSet { defaults.set(providerID, forKey: Keys.providerID) }
    }

    @Published var model: String {
        didSet { defaults.set(model, forKey: Keys.model) }
    }

    @Published var voice: String {
        didSet { defaults.set(voice, forKey: Keys.voice) }
    }

    @Published var speed: Double {
        didSet { defaults.set(speed, forKey: Keys.speed) }
    }

    @Published var outputFormat: String {
        didSet { defaults.set(outputFormat, forKey: Keys.outputFormat) }
    }

    @Published var styleInstruction: String {
        didSet { defaults.set(styleInstruction, forKey: Keys.styleInstruction) }
    }

    @Published var keyCode: UInt32 {
        didSet { defaults.set(Int(keyCode), forKey: Keys.keyCode) }
    }

    @Published var modifiers: UInt32 {
        didSet { defaults.set(Int(modifiers), forKey: Keys.modifiers) }
    }

    @Published var volume: Int {
        didSet { defaults.set(volume, forKey: Keys.volume) }
    }

    @Published var pitch: Double {
        didSet { defaults.set(pitch, forKey: Keys.pitch) }
    }

    private let defaults: UserDefaults

    private enum Keys {
        static let providerID = "providerID"
        static let model = "model"
        static let voice = "voice"
        static let speed = "speed"
        static let outputFormat = "outputFormat"
        static let styleInstruction = "styleInstruction"
        static let keyCode = "keyCode"
        static let modifiers = "modifiers"
        static let volume = "volume"
        static let pitch = "pitch"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        providerID = defaults.string(forKey: Keys.providerID) ?? "dashscope"
        model = defaults.string(forKey: Keys.model) ?? "qwen3-tts-instruct-flash-realtime"
        voice = defaults.string(forKey: Keys.voice) ?? "Cherry"
        speed = defaults.object(forKey: Keys.speed) as? Double ?? 1.0
        outputFormat = defaults.string(forKey: Keys.outputFormat) ?? "pcm"
        styleInstruction = defaults.string(forKey: Keys.styleInstruction) ?? ""
        keyCode = UInt32(defaults.object(forKey: Keys.keyCode) as? Int ?? kVK_ANSI_Q)
        modifiers = UInt32(defaults.object(forKey: Keys.modifiers) as? Int ?? optionKey)
        volume = defaults.object(forKey: Keys.volume) as? Int ?? 50
        pitch = defaults.object(forKey: Keys.pitch) as? Double ?? 1.0
    }

    var shortcutDescription: String {
        HotKeyDescriptor.describe(keyCode: keyCode, modifiers: modifiers)
    }
}
