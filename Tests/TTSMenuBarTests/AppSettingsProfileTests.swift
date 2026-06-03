import Carbon
import Foundation
import Testing
@testable import TTSMenuBar

@Test func migratesLegacySettingsIntoTwoIndependentProfiles() {
    let suiteName = "TTSMenuBarTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    defaults.set("voxcpm", forKey: "providerID")
    defaults.set("voxcpm2-sync-wav", forKey: "model")
    defaults.set("claude", forKey: "voice")
    defaults.set(1.25, forKey: "speed")
    defaults.set("wav", forKey: "outputFormat")
    defaults.set("calm", forKey: "styleInstruction")
    defaults.set(90, forKey: "volume")
    defaults.set(1.5, forKey: "pitch")

    let settings = AppSettings(defaults: defaults)

    #expect(settings.selectedProfileID == TTSProfile.ID.current.rawValue)
    #expect(settings.currentProfile.providerID == "voxcpm")
    #expect(settings.currentProfile.model == "voxcpm2-sync-wav")
    #expect(settings.currentProfile.voice == "claude")
    #expect(settings.currentProfile.speed == 1.25)
    #expect(settings.currentProfile.outputFormat == "wav")
    #expect(settings.currentProfile.styleInstruction == "calm")
    #expect(settings.currentProfile.volume == 90)
    #expect(settings.currentProfile.pitch == 1.5)

    #expect(settings.chineseProfile == settings.currentProfile.with(id: .chinese, name: "中文配置"))

    settings.updateProfile(.chinese) { profile in
        profile.providerID = "dashscope"
        profile.voice = "Cherry"
        profile.styleInstruction = "中文自然朗读"
    }

    #expect(settings.currentProfile.providerID == "voxcpm")
    #expect(settings.currentProfile.voice == "claude")
    #expect(settings.currentProfile.styleInstruction == "calm")
    #expect(settings.chineseProfile.providerID == "dashscope")
    #expect(settings.chineseProfile.voice == "Cherry")
    #expect(settings.chineseProfile.styleInstruction == "中文自然朗读")
}

@Test func exposesFixedControlShortcutsForProfiles() {
    #expect(TTSProfile.ID.current.keyCode == UInt32(kVK_ANSI_A))
    #expect(TTSProfile.ID.current.modifiers == UInt32(controlKey))
    #expect(TTSProfile.ID.current.shortcutDescription == "Control + A")
    #expect(TTSProfile.ID.chinese.keyCode == UInt32(kVK_ANSI_Q))
    #expect(TTSProfile.ID.chinese.modifiers == UInt32(controlKey))
    #expect(TTSProfile.ID.chinese.shortcutDescription == "Control + Q")
}
