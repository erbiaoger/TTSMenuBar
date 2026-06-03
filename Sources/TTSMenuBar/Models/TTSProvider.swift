import Foundation

struct TTSModel: Identifiable, Hashable {
    enum Transport: String, CaseIterable {
        case webSocket = "WebSocket"
        case http = "HTTP"
    }

    let id: String
    let name: String
    let transport: Transport
    let supportsInstruction: Bool
    let notes: String
}

struct TTSVoice: Identifiable, Hashable {
    let id: String
    let name: String
    let language: String
}

struct TTSRequest: Hashable {
    let text: String
    let model: String
    let voice: String
    let speed: Double
    let format: String
    let styleInstruction: String
    let volume: Int
    let pitch: Double
}

struct TTSCredentialField: Identifiable, Hashable {
    let id: String
    let name: String
    let placeholder: String
    let isSecret: Bool
}

struct TTSCredentials: Codable, Hashable {
    var values: [String: String]

    func value(for fieldID: String) -> String {
        values[fieldID]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    func requiredValue(for fieldID: String, named name: String) throws -> String {
        let value = value(for: fieldID)
        guard !value.isEmpty else {
            throw TTSProviderError.missingCredential(name)
        }
        return value
    }
}

protocol TTSProvider {
    var id: String { get }
    var displayName: String { get }
    var defaultModel: String { get }
    var credentialFields: [TTSCredentialField] { get }
    var pcmSampleRate: Double { get }
    var maximumProviderSpeed: Double { get }

    func synthesizeStream(_ request: TTSRequest, credentials: TTSCredentials) -> AsyncThrowingStream<Data, Error>
    func listModels() -> [TTSModel]
    func listVoices(model: String) -> [TTSVoice]
    func validateCredential(_ credentials: TTSCredentials) async throws
}

enum TTSProviderRegistry {
    static let all: [TTSProvider] = [
        DashScopeTTSProvider(),
        TencentCloudTTSProvider(),
        XunfeiTTSProvider(),
        ElevenLabsTTSProvider(),
        VoxCPMTTSProvider()
    ]

    static func provider(id: String) -> TTSProvider {
        all.first { $0.id == id } ?? all[0]
    }
}

enum TTSProviderError: LocalizedError {
    case emptyAPIKey
    case missingCredential(String)
    case invalidCredentialStore
    case unsupportedModel(String)
    case invalidServerURL
    case invalidHTTPResponse
    case webSocketClosed
    case serverError(String)
    case invalidAudioPayload
    case invalidWAVPayload
    case unsupportedWAVFormat
    case missingWAVDataChunk

    var errorDescription: String? {
        switch self {
        case .emptyAPIKey:
            return "请先在设置中填写 DashScope API Key。"
        case .missingCredential(let name):
            return "请先在设置中填写 \(name)。"
        case .invalidCredentialStore:
            return "服务商凭据保存格式无效，请清除后重新填写。"
        case .unsupportedModel(let model):
            return "当前第一版尚未实现模型 \(model) 的合成路径。请先使用 Qwen3 realtime 模型。"
        case .invalidServerURL:
            return "DashScope WebSocket 地址无效。"
        case .invalidHTTPResponse:
            return "DashScope HTTP 响应无效。"
        case .webSocketClosed:
            return "DashScope WebSocket 连接已关闭。"
        case .serverError(let message):
            return message
        case .invalidAudioPayload:
            return "服务端返回了无法解析的音频分片。"
        case .invalidWAVPayload:
            return "服务端返回的 WAV 音频格式无效。"
        case .unsupportedWAVFormat:
            return "仅支持单声道 PCM16 WAV 音频。"
        case .missingWAVDataChunk:
            return "服务端返回的 WAV 音频缺少 data 分片。"
        }
    }
}
