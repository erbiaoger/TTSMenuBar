import Foundation
import Testing
@testable import TTSMenuBar

@Test func voxcpmRequestBodyMatchesFastAPISchema() throws {
    let provider = VoxCPMTTSProvider()
    let body = try provider.requestBody(for: TTSRequest(
        text: "你好",
        model: "voxcpm2-sync-wav",
        voice: "claude",
        speed: 1.25,
        format: "wav",
        styleInstruction: "自然一点",
        volume: 90,
        pitch: 1.2
    ))

    let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])

    #expect(json["text"] as? String == "你好")
    #expect(json["control_instruction"] as? String == "自然一点")
    #expect(json["model"] == nil)
    #expect(json["response_format"] == nil)
    #expect(json["sample_rate"] == nil)
    #expect(json["stream"] == nil)
    #expect(json["instruction"] == nil)

    let voiceSettings = try #require(json["voice_settings"] as? [String: Any])
    #expect(voiceSettings["inference_timesteps"] as? Int == 8)
    #expect(voiceSettings["normalize"] as? Bool == true)
    #expect(voiceSettings["cfg_value"] as? Double == 2.4)
}
