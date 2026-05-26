import Foundation

final class DashScopeTTSProvider: TTSProvider {
    let id = "dashscope"
    let displayName = "阿里云百炼 / DashScope"
    let defaultModel = "qwen3-tts-instruct-flash-realtime"
    let credentialFields = [
        TTSCredentialField(id: "apiKey", name: "DashScope API Key", placeholder: "sk-...", isSecret: true)
    ]
    let pcmSampleRate = 24_000.0
    let maximumProviderSpeed = 2.0

    private let realtimeHost = "wss://dashscope.aliyuncs.com/api-ws/v1/realtime"
    private let cosyVoiceHTTPURL = URL(string: "https://dashscope.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer")!
    private enum RealtimeMessageStatus {
        case keepReceiving
        case finished
    }

    func synthesizeStream(_ request: TTSRequest, credentials: TTSCredentials) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let apiKey = try credentials.requiredValue(for: "apiKey", named: "DashScope API Key")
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
                notes: "HTTP 流式语音合成，中文音色和高级控制优先。"
            ),
            TTSModel(
                id: "cosyvoice-v3-plus",
                name: "CosyVoice V3 Plus",
                transport: .http,
                supportsInstruction: true,
                notes: "HTTP 流式语音合成，质量优先。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        if model == "cosyvoice-v3-plus" {
            return [
                TTSVoice(id: "longanyang", name: "龙安洋", language: "中文/英文"),
                TTSVoice(id: "longanhuan", name: "龙安欢", language: "中文/英文")
            ]
        }

        if model == "cosyvoice-v3-flash" {
            return [
                TTSVoice(id: "longanyang", name: "龙安洋", language: "中文/英文"),
                TTSVoice(id: "longanhuan", name: "龙安欢", language: "中文/英文"),
                TTSVoice(id: "longhuhu_v3", name: "龙呼呼", language: "中文/英文"),
                TTSVoice(id: "longxiaochun_v3", name: "龙小淳", language: "中文/英文"),
                TTSVoice(id: "longxiaoxia_v3", name: "龙小夏", language: "中文/英文"),
                TTSVoice(id: "longshuo_v3", name: "龙硕", language: "中文/英文"),
                TTSVoice(id: "longshu_v3", name: "龙书", language: "中文/英文"),
                TTSVoice(id: "loongbella_v3", name: "Bella 3.0", language: "中文/英文")
            ]
        }

        return [
            TTSVoice(id: "Cherry", name: "Cherry", language: "中文/英文"),
            TTSVoice(id: "Chelsie", name: "Chelsie", language: "中文/英文"),
            TTSVoice(id: "Serena", name: "Serena", language: "中文/英文"),
            TTSVoice(id: "Ethan", name: "Ethan", language: "中文/英文")
        ]
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "DashScope API Key")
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
        if request.model.hasPrefix("cosyvoice-") {
            try await runCosyVoiceHTTPSynthesis(request: request, apiKey: apiKey, continuation: continuation)
            return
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
                let status = try handle(message: message, continuation: continuation)
                if status == .finished {
                    webSocket.cancel(with: .normalClosure, reason: nil)
                    return
                }
            }
        } catch is CancellationError {
            webSocket.cancel(with: .goingAway, reason: nil)
            throw CancellationError()
        } catch {
            webSocket.cancel(with: .normalClosure, reason: nil)
            throw mapWebSocketError(error)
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

    private func runCosyVoiceHTTPSynthesis(
        request: TTSRequest,
        apiKey: String,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        var urlRequest = URLRequest(url: cosyVoiceHTTPURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("enable", forHTTPHeaderField: "X-DashScope-SSE")
        urlRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")
        urlRequest.httpBody = try cosyVoiceRequestBody(for: request)

        let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw TTSProviderError.serverError("DashScope HTTP 请求失败：\(httpResponse.statusCode)。")
        }

        for try await line in bytes.lines {
            try Task.checkCancellation()
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("data:") {
                let value = String(trimmed.dropFirst("data:".count)).trimmingCharacters(in: .whitespaces)
                try handleCosyVoiceSSEData(value, continuation: continuation)
            }
        }

        continuation.finish()
    }

    private func cosyVoiceRequestBody(for request: TTSRequest) throws -> Data {
        var parameters: [String: Any] = [
            "voice": request.voice,
            "format": "pcm",
            "sample_rate": 24_000,
            "rate": min(max(request.speed, 0.5), 2.0),
            "volume": min(max(request.volume, 0), 100),
            "pitch": min(max(request.pitch, 0.5), 2.0)
        ]

        if !request.styleInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parameters["instruction"] = request.styleInstruction
        }

        let payload: [String: Any] = [
            "model": request.model,
            "input": [
                "text": request.text
            ],
            "parameters": parameters
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func handleCosyVoiceSSEData(
        _ text: String,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) throws {
        guard !text.isEmpty, text != "[DONE]" else { return }
        guard let data = text.data(using: .utf8),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        if let code = json["code"] as? String {
            let message = json["message"] as? String ?? "CosyVoice HTTP 合成失败。"
            throw TTSProviderError.serverError("\(code): \(message)")
        }

        if let audioBase64 = cosyVoiceAudioBase64(from: json),
           let audio = Data(base64Encoded: audioBase64, options: .ignoreUnknownCharacters),
           !audio.isEmpty {
            continuation.yield(audio)
        }
    }

    private func cosyVoiceAudioBase64(from json: [String: Any]) -> String? {
        if let output = json["output"] as? [String: Any],
           let audio = output["audio"] as? [String: Any],
           let data = audio["data"] as? String {
            return data
        }
        if let audio = json["audio"] as? [String: Any],
           let data = audio["data"] as? String {
            return data
        }
        return nil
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

    private func handle(
        message: URLSessionWebSocketTask.Message,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) throws -> RealtimeMessageStatus {
        let data: Data
        switch message {
        case .data(let payload):
            data = payload
        case .string(let text):
            data = Data(text.utf8)
        @unknown default:
            return .keepReceiving
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            return .keepReceiving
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
            return .finished
        case "error":
            let message = ((json["error"] as? [String: Any])?["message"] as? String)
                ?? (json["message"] as? String)
                ?? "DashScope 返回错误。"
            throw TTSProviderError.serverError(message)
        default:
            break
        }

        return .keepReceiving
    }

    private func mapWebSocketError(_ error: Error) -> Error {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            switch nsError.code {
            case Int(ENOTCONN), Int(ECONNRESET), Int(EPIPE):
                return TTSProviderError.webSocketClosed
            default:
                break
            }
        }
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorNetworkConnectionLost {
            return TTSProviderError.webSocketClosed
        }
        return error
    }
}
