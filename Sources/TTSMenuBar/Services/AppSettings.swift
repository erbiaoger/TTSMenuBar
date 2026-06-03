import Carbon
import Foundation

struct TTSProfile: Codable, Equatable, Hashable, Identifiable {
    enum ID: String, Codable, CaseIterable, Hashable, Identifiable {
        case current
        case chinese

        var id: String { rawValue }

        var displayName: String {
            switch self {
            case .current:
                return "当前配置"
            case .chinese:
                return "中文配置"
            }
        }

        var keyCode: UInt32 {
            switch self {
            case .current:
                return UInt32(kVK_ANSI_A)
            case .chinese:
                return UInt32(kVK_ANSI_Q)
            }
        }

        var modifiers: UInt32 {
            UInt32(controlKey)
        }

        var shortcutDescription: String {
            HotKeyDescriptor.describe(keyCode: keyCode, modifiers: modifiers)
        }
    }

    let id: ID
    var name: String
    var providerID: String
    var model: String
    var voice: String
    var speed: Double
    var outputFormat: String
    var styleInstruction: String
    var volume: Int
    var pitch: Double

    func with(id: ID, name: String) -> TTSProfile {
        TTSProfile(
            id: id,
            name: name,
            providerID: providerID,
            model: model,
            voice: voice,
            speed: speed,
            outputFormat: outputFormat,
            styleInstruction: styleInstruction,
            volume: volume,
            pitch: pitch
        )
    }

    static func defaultProfile(id: ID) -> TTSProfile {
        TTSProfile(
            id: id,
            name: id.displayName,
            providerID: "dashscope",
            model: "qwen3-tts-instruct-flash-realtime",
            voice: "Cherry",
            speed: 1.0,
            outputFormat: "pcm",
            styleInstruction: "",
            volume: 50,
            pitch: 1.0
        )
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    @Published private(set) var profiles: [TTSProfile.ID: TTSProfile] {
        didSet { saveProfiles() }
    }

    @Published var selectedProfileID: String {
        didSet { defaults.set(selectedProfileID, forKey: Keys.selectedProfileID) }
    }

    private let defaults: UserDefaults
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    private enum Keys {
        static let profiles = "ttsProfiles"
        static let selectedProfileID = "selectedProfileID"

        static let providerID = "providerID"
        static let model = "model"
        static let voice = "voice"
        static let speed = "speed"
        static let outputFormat = "outputFormat"
        static let styleInstruction = "styleInstruction"
        static let volume = "volume"
        static let pitch = "pitch"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        let loadedProfiles = Self.loadProfiles(defaults: defaults, decoder: decoder)
        profiles = loadedProfiles

        let savedSelectedProfileID = defaults.string(forKey: Keys.selectedProfileID)
        if let savedSelectedProfileID,
           TTSProfile.ID(rawValue: savedSelectedProfileID) != nil {
            selectedProfileID = savedSelectedProfileID
        } else {
            selectedProfileID = TTSProfile.ID.current.rawValue
        }

        if defaults.data(forKey: Keys.profiles) == nil {
            saveProfiles()
        }
    }

    var currentProfile: TTSProfile {
        profile(.current)
    }

    var chineseProfile: TTSProfile {
        profile(.chinese)
    }

    var selectedProfile: TTSProfile {
        profile(selectedProfileIdentifier)
    }

    var selectedProfileIdentifier: TTSProfile.ID {
        TTSProfile.ID(rawValue: selectedProfileID) ?? .current
    }

    func profile(_ id: TTSProfile.ID) -> TTSProfile {
        profiles[id] ?? TTSProfile.defaultProfile(id: id)
    }

    func selectProfile(_ id: TTSProfile.ID) {
        selectedProfileID = id.rawValue
    }

    func updateProfile(_ id: TTSProfile.ID, mutate: (inout TTSProfile) -> Void) {
        var profile = profile(id)
        mutate(&profile)
        var nextProfiles = profiles
        nextProfiles[id] = profile
        profiles = nextProfiles
    }

    func updateSelectedProfile(_ mutate: (inout TTSProfile) -> Void) {
        updateProfile(selectedProfileIdentifier, mutate: mutate)
    }

    private func saveProfiles() {
        let store = ProfileStore(
            current: profile(.current),
            chinese: profile(.chinese)
        )
        if let data = try? encoder.encode(store) {
            defaults.set(data, forKey: Keys.profiles)
        }
    }

    private static func loadProfiles(defaults: UserDefaults, decoder: JSONDecoder) -> [TTSProfile.ID: TTSProfile] {
        if let data = defaults.data(forKey: Keys.profiles),
           let store = try? decoder.decode(ProfileStore.self, from: data) {
            return [
                .current: store.current,
                .chinese: store.chinese
            ]
        }

        let current = TTSProfile(
            id: .current,
            name: TTSProfile.ID.current.displayName,
            providerID: defaults.string(forKey: Keys.providerID) ?? "dashscope",
            model: defaults.string(forKey: Keys.model) ?? "qwen3-tts-instruct-flash-realtime",
            voice: defaults.string(forKey: Keys.voice) ?? "Cherry",
            speed: defaults.object(forKey: Keys.speed) as? Double ?? 1.0,
            outputFormat: defaults.string(forKey: Keys.outputFormat) ?? "pcm",
            styleInstruction: defaults.string(forKey: Keys.styleInstruction) ?? "",
            volume: defaults.object(forKey: Keys.volume) as? Int ?? 50,
            pitch: defaults.object(forKey: Keys.pitch) as? Double ?? 1.0
        )
        return [
            .current: current,
            .chinese: current.with(id: .chinese, name: TTSProfile.ID.chinese.displayName)
        ]
    }
}

private struct ProfileStore: Codable {
    let current: TTSProfile
    let chinese: TTSProfile
}
