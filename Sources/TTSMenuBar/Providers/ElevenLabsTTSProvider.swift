import Foundation

final class ElevenLabsTTSProvider: TTSProvider {
    let id = "elevenlabs"
    let displayName = "ElevenLabs"
    let defaultModel = "eleven_flash_v2_5"
    let credentialFields = [
        TTSCredentialField(id: "apiKey", name: "ElevenLabs API Key", placeholder: "sk_...", isSecret: true),
        TTSCredentialField(id: "customVoiceID", name: "自定义 Voice ID（可选）", placeholder: "例如 21m00Tcm4TlvDq8ikWAM", isSecret: false)
    ]
    let pcmSampleRate = 24_000.0
    let maximumProviderSpeed = 1.0

    private let baseURL = URL(string: "https://api.elevenlabs.io")!
    private let outputFormat = "pcm_24000"

    func synthesizeStream(_ request: TTSRequest, credentials: TTSCredentials) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await runSynthesis(request: request, credentials: credentials, continuation: continuation)
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func listModels() -> [TTSModel] {
        [
            TTSModel(
                id: "eleven_flash_v2_5",
                name: "Eleven Flash v2.5",
                transport: .http,
                supportsInstruction: false,
                notes: "ElevenLabs 低延迟 TTS 模型，适合实时朗读。"
            ),
            TTSModel(
                id: "eleven_turbo_v2_5",
                name: "Eleven Turbo v2.5",
                transport: .http,
                supportsInstruction: false,
                notes: "ElevenLabs 低延迟高质量模型。"
            ),
            TTSModel(
                id: "eleven_multilingual_v2",
                name: "Eleven Multilingual v2",
                transport: .http,
                supportsInstruction: false,
                notes: "ElevenLabs 稳定多语言高质量模型。"
            ),
            TTSModel(
                id: "eleven_v3",
                name: "Eleven v3",
                transport: .http,
                supportsInstruction: false,
                notes: "ElevenLabs 表现力优先模型。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        [
            TTSVoice(id: "JBFqnCBsd6RMkjVDRZzb", name: "George", language: "英文"),
            TTSVoice(id: "21m00Tcm4TlvDq8ikWAM", name: "Rachel", language: "英文"),
            TTSVoice(id: "EXAVITQu4vr4xnSDxMaL", name: "Bella", language: "英文"),
            TTSVoice(id: "pNInz6obpgDQGcFmaJgB", name: "Adam", language: "英文"),
            TTSVoice(id: "TxGEqnHWrfWFTfGW9XjX", name: "Josh", language: "英文"),
            TTSVoice(id: "__custom__", name: "自定义 Voice ID", language: "在凭据中填写")
        ]
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "ElevenLabs API Key")
        var request = URLRequest(url: baseURL.appendingPathComponent("/v1/user/subscription"))
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TTSProviderError.serverError(errorMessage(from: data, statusCode: http.statusCode))
        }
    }

    private func runSynthesis(
        request: TTSRequest,
        credentials: TTSCredentials,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "ElevenLabs API Key")
        let voiceID = try resolvedVoiceID(request.voice, credentials: credentials)
        let url = try synthesisURL(voiceID: voiceID)

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("audio/wav, audio/mpeg, audio/*, application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")
        urlRequest.httpBody = try requestBody(for: request)

        let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let data = try await collect(bytes, limit: 16_384)
            throw TTSProviderError.serverError(errorMessage(from: data, statusCode: http.statusCode))
        }

        var chunk = Data()
        chunk.reserveCapacity(4096)
        for try await byte in bytes {
            try Task.checkCancellation()
            chunk.append(byte)
            if chunk.count >= 4096 {
                continuation.yield(chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        if !chunk.isEmpty {
            continuation.yield(chunk)
        }
        continuation.finish()
    }

    private func synthesisURL(voiceID: String) throws -> URL {
        var components = URLComponents(url: baseURL.appendingPathComponent("/v1/text-to-speech/\(voiceID)/stream"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "output_format", value: outputFormat),
            URLQueryItem(name: "optimize_streaming_latency", value: "2")
        ]
        guard let url = components?.url else {
            throw TTSProviderError.invalidServerURL
        }
        return url
    }

    private func requestBody(for request: TTSRequest) throws -> Data {
        let payload: [String: Any] = [
            "text": request.text,
            "model_id": request.model,
            "apply_text_normalization": "auto"
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func resolvedVoiceID(_ selectedVoice: String, credentials: TTSCredentials) throws -> String {
        if selectedVoice == "__custom__" {
            return try credentials.requiredValue(for: "customVoiceID", named: "自定义 ElevenLabs Voice ID")
        }
        return selectedVoice
    }

    private func collect(_ bytes: URLSession.AsyncBytes, limit: Int) async throws -> Data {
        var data = Data()
        data.reserveCapacity(min(limit, 4096))
        for try await byte in bytes {
            if data.count >= limit { break }
            data.append(byte)
        }
        return data
    }

    private func errorMessage(from data: Data, statusCode: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let detail = json["detail"] {
            if let message = detail as? String {
                return "ElevenLabs 请求失败：HTTP \(statusCode): \(message)"
            }
            if let detailObject = detail as? [String: Any],
               let message = detailObject["message"] as? String {
                return "ElevenLabs 请求失败：HTTP \(statusCode): \(message)"
            }
        }

        let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if body.isEmpty {
            return "ElevenLabs 请求失败：HTTP \(statusCode)。"
        }
        return "ElevenLabs 请求失败：HTTP \(statusCode): \(body)"
    }
}
