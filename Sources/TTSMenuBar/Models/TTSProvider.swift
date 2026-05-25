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

protocol TTSProvider {
    var displayName: String { get }

    func synthesizeStream(_ request: TTSRequest, apiKey: String) -> AsyncThrowingStream<Data, Error>
    func listModels() -> [TTSModel]
    func listVoices(model: String) -> [TTSVoice]
    func validateCredential(_ apiKey: String) async throws
}

enum TTSProviderError: LocalizedError {
    case emptyAPIKey
    case unsupportedModel(String)
    case invalidServerURL
    case invalidHTTPResponse
    case webSocketClosed
    case serverError(String)
    case invalidAudioPayload

    var errorDescription: String? {
        switch self {
        case .emptyAPIKey:
            return "请先在设置中填写 DashScope API Key。"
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
        }
    }
}
