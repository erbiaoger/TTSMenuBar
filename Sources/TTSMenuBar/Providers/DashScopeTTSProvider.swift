import Foundation

final class DashScopeTTSProvider: TTSProvider {
    let displayName = "阿里云百炼 / DashScope"

    private let realtimeHost = "wss://dashscope.aliyuncs.com/api-ws/v1/realtime"

    func synthesizeStream(_ request: TTSRequest, apiKey: String) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await runRealtimeSynthesis(request: request, apiKey: apiKey, continuation: continuation)
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    func listModels() -> [TTSModel] {
        [
            TTSModel(
                id: "qwen3-tts-instruct-flash-realtime",
                name: "Qwen3-TTS Instruct Flash Realtime",
                transport: .webSocket,
                supportsInstruction: true,
                notes: "默认低延迟实时模型，支持中文/英文风格指令。"
            ),
            TTSModel(
                id: "qwen3-tts-flash-realtime",
                name: "Qwen3-TTS Flash Realtime",
                transport: .webSocket,
                supportsInstruction: false,
                notes: "低延迟实时模型，不使用指令控制。"
            ),
            TTSModel(
                id: "cosyvoice-v3-flash",
                name: "CosyVoice V3 Flash",
                transport: .http,
                supportsInstruction: true,
                notes: "HTTP/部分 WebSocket 场景，中文音色和高级控制优先。第一版仅列出元数据。"
            ),
            TTSModel(
                id: "cosyvoice-v3-plus",
                name: "CosyVoice V3 Plus",
                transport: .http,
                supportsInstruction: true,
                notes: "质量优先。第一版仅列出元数据。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        if model.hasPrefix("cosyvoice") {
            return [
                TTSVoice(id: "longxiaochun", name: "龙小淳", language: "中文"),
                TTSVoice(id: "longxiaoxia", name: "龙小夏", language: "中文"),
                TTSVoice(id: "longwan", name: "龙婉", language: "中文"),
                TTSVoice(id: "longcheng", name: "龙橙", language: "中文"),
                TTSVoice(id: "longanyang", name: "龙安扬", language: "中文")
            ]
        }

        return [
            TTSVoice(id: "Cherry", name: "Cherry", language: "中文/英文"),
            TTSVoice(id: "Chelsie", name: "Chelsie", language: "中文/英文"),
            TTSVoice(id: "Serena", name: "Serena", language: "中文/英文"),
            TTSVoice(id: "Ethan", name: "Ethan", language: "中文/英文")
        ]
    }

    func validateCredential(_ apiKey: String) async throws {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TTSProviderError.emptyAPIKey
        }

        guard var components = URLComponents(string: realtimeHost) else {
            throw TTSProviderError.invalidServerURL
        }
        components.queryItems = [URLQueryItem(name: "model", value: "qwen3-tts-flash-realtime")]
        guard let url = components.url else {
            throw TTSProviderError.invalidServerURL
        }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        let task = URLSession.shared.webSocketTask(with: request)
        task.resume()
        task.cancel(with: .goingAway, reason: nil)
    }

    private func runRealtimeSynthesis(
        request: TTSRequest,
        apiKey: String,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TTSProviderError.emptyAPIKey
        }
        guard request.model.contains("-realtime") else {
            throw TTSProviderError.unsupportedModel(request.model)
        }
        guard var components = URLComponents(string: realtimeHost) else {
            throw TTSProviderError.invalidServerURL
        }
        components.queryItems = [URLQueryItem(name: "model", value: request.model)]
        guard let url = components.url else {
            throw TTSProviderError.invalidServerURL
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")

        let webSocket = URLSession.shared.webSocketTask(with: urlRequest)
        webSocket.resume()

        try await sendSessionUpdate(request, webSocket: webSocket)
        try await sendText(request.text, webSocket: webSocket)

        do {
            while !Task.isCancelled {
                let message = try await webSocket.receive()
                try handle(message: message, continuation: continuation)
            }
        } catch {
            webSocket.cancel(with: .normalClosure, reason: nil)
            throw error
        }
    }

    private func sendSessionUpdate(_ request: TTSRequest, webSocket: URLSessionWebSocketTask) async throws {
        var session: [String: Any] = [
            "voice": request.voice,
            "mode": "commit",
            "language_type": "Auto",
            "response_format": "pcm",
            "sample_rate": 24_000,
            "speech_rate": request.speed
        ]
        if request.model.contains("instruct"), !request.styleInstruction.isEmpty {
            session["instructions"] = request.styleInstruction
            session["optimize_instructions"] = false
        }

        let payload: [String: Any] = [
            "event_id": "event_\(UUID().uuidString)",
            "type": "session.update",
            "session": session
        ]
        try await send(payload, webSocket: webSocket)
    }

    private func sendText(_ text: String, webSocket: URLSessionWebSocketTask) async throws {
        try await send([
            "event_id": "event_\(UUID().uuidString)",
            "type": "input_text_buffer.append",
            "text": text
        ], webSocket: webSocket)

        try await send([
            "event_id": "event_\(UUID().uuidString)",
            "type": "input_text_buffer.commit"
        ], webSocket: webSocket)

        try await send([
            "event_id": "event_\(UUID().uuidString)",
            "type": "session.finish"
        ], webSocket: webSocket)
    }

    private func send(_ payload: [String: Any], webSocket: URLSessionWebSocketTask) async throws {
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let text = String(data: data, encoding: .utf8) else {
            throw TTSProviderError.serverError("无法编码 DashScope 请求。")
        }
        try await webSocket.send(.string(text))
    }

    private func handle(message: URLSessionWebSocketTask.Message, continuation: AsyncThrowingStream<Data, Error>.Continuation) throws {
        let data: Data
        switch message {
        case .data(let payload):
            data = payload
        case .string(let text):
            data = Data(text.utf8)
        @unknown default:
            return
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            return
        }

        switch type {
        case "response.audio.delta":
            guard let base64 = json["delta"] as? String,
                  let audio = Data(base64Encoded: base64) else {
                throw TTSProviderError.invalidAudioPayload
            }
            continuation.yield(audio)
        case "response.done", "session.finished":
            continuation.finish()
        case "error":
            let message = ((json["error"] as? [String: Any])?["message"] as? String)
                ?? (json["message"] as? String)
                ?? "DashScope 返回错误。"
            throw TTSProviderError.serverError(message)
        default:
            break
        }
    }
}
