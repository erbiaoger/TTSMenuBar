import Foundation

final class VoxCPMTTSProvider: TTSProvider {
    let id = "voxcpm"
    let displayName = "VoxCPM"
    let defaultModel = "voxcpm2-sync-wav"
    let credentialFields = [
        TTSCredentialField(id: "baseURL", name: "Base URL", placeholder: "http://zhang:8000", isSecret: false),
        TTSCredentialField(id: "apiKey", name: "API Key", placeholder: "sk-voxcpm-local", isSecret: true)
    ]
    let pcmSampleRate = 48_000.0
    let maximumProviderSpeed = 1.0

    private let defaultBaseURL = "http://zhang:8000"
    private let fallbackVoices = [
        TTSVoice(id: "claude", name: "Claude", language: "中文/英文")
    ]
    private let voicesCacheKey = "TTSMenuBar.VoxCPM.voices"
    private let userDefaults: UserDefaults
    private let session: URLSession

    init(userDefaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.userDefaults = userDefaults
        self.session = session
    }

    func synthesizeStream(_ request: TTSRequest, credentials: TTSCredentials) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let pcm = try await synthesizePCM(request: request, credentials: credentials)
                    continuation.yield(pcm)
                    continuation.finish()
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
                id: "voxcpm2-sync-wav",
                name: "VoxCPM2 Sync WAV",
                transport: .http,
                supportsInstruction: true,
                notes: "调用 VoxCPM FastAPI REST 服务，返回 WAV 后在本地解码为 PCM 进行播放。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        cachedVoices()
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        let baseURL = try resolvedBaseURL(credentials)
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "API Key")

        var readyRequest = URLRequest(url: baseURL.appendingPathComponent("readyz"))
        readyRequest.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        readyRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        readyRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")

        let (_, readyResponse) = try await session.data(for: readyRequest)
        guard let readyHTTP = readyResponse as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(readyHTTP.statusCode) else {
            throw TTSProviderError.serverError("VoxCPM 服务未就绪：HTTP \(readyHTTP.statusCode)。")
        }

        var voicesRequest = URLRequest(url: baseURL.appendingPathComponent("v1/voices"))
        voicesRequest.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        voicesRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        voicesRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")

        let (voicesData, voicesResponse) = try await session.data(for: voicesRequest)
        guard let voicesHTTP = voicesResponse as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(voicesHTTP.statusCode) else {
            throw TTSProviderError.serverError(errorMessage(from: voicesData, statusCode: voicesHTTP.statusCode))
        }

        let voices = try parseVoices(from: voicesData)
        saveCachedVoices(voices)
    }

    private func synthesizePCM(request: TTSRequest, credentials: TTSCredentials) async throws -> Data {
        let baseURL = try resolvedBaseURL(credentials)
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "API Key")
        let voiceID = request.voice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "claude" : request.voice

        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("v1/text-to-speech/\(voiceID)"),
            resolvingAgainstBaseURL: false
        ) else {
            throw TTSProviderError.invalidServerURL
        }
        components.queryItems = [
            URLQueryItem(name: "output_format", value: "wav")
        ]
        guard let url = components.url else {
            throw TTSProviderError.invalidServerURL
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("audio/wav, application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue("TTSMenuBar/0.1", forHTTPHeaderField: "user-agent")
        urlRequest.httpBody = try requestBody(for: request)

        let (wavData, response) = try await session.data(for: urlRequest)
        guard let http = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TTSProviderError.serverError(errorMessage(from: wavData, statusCode: http.statusCode))
        }

        let decoded = try WAVPCMDecoder.decode(wavData)
        guard abs(decoded.sampleRate - pcmSampleRate) < 0.001 else {
            throw TTSProviderError.serverError("VoxCPM 返回了 \(Int(decoded.sampleRate)) Hz 音频，当前预期为 48000 Hz。")
        }
        return decoded.pcm
    }

    func requestBody(for request: TTSRequest) throws -> Data {
        var payload: [String: Any] = ["text": request.text]
        let styleInstruction = request.styleInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !styleInstruction.isEmpty {
            payload["control_instruction"] = styleInstruction
        }

        var voiceSettings: [String: Any] = [:]
        if abs(request.speed - 1.0) > 0.001 {
            let timesteps = max(1, min(100, Int(round(10.0 / request.speed))))
            voiceSettings["inference_timesteps"] = timesteps
        }
        if request.volume != 50 {
            voiceSettings["normalize"] = request.volume >= 50
        }
        if request.pitch != 1.0 {
            voiceSettings["cfg_value"] = max(1.0, min(3.0, request.pitch * 2.0))
        }
        if !voiceSettings.isEmpty {
            payload["voice_settings"] = voiceSettings
        }

        return try JSONSerialization.data(withJSONObject: payload)
    }

    private func parseVoices(from data: Data) throws -> [TTSVoice] {
        let json = try JSONSerialization.jsonObject(with: data)

        if let voices = json as? [[String: Any]] {
            let parsed = voices.compactMap(makeVoice(from:))
            return parsed.isEmpty ? fallbackVoices : parsed
        }

        if let object = json as? [String: Any] {
            if let voices = object["voices"] as? [[String: Any]] {
                let parsed = voices.compactMap(makeVoice(from:))
                return parsed.isEmpty ? fallbackVoices : parsed
            }
            if let items = object["data"] as? [[String: Any]] {
                let parsed = items.compactMap(makeVoice(from:))
                return parsed.isEmpty ? fallbackVoices : parsed
            }
        }

        return fallbackVoices
    }

    private func makeVoice(from object: [String: Any]) -> TTSVoice? {
        guard let id = (object["id"] as? String) ?? (object["voice_id"] as? String) else {
            return nil
        }
        let trimmedID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty else { return nil }

        let name = ((object["name"] as? String) ?? (object["display_name"] as? String) ?? trimmedID)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let language = ((object["language"] as? String) ?? (object["locale"] as? String) ?? "未知")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return TTSVoice(id: trimmedID, name: name.isEmpty ? trimmedID : name, language: language.isEmpty ? "未知" : language)
    }

    private func resolvedBaseURL(_ credentials: TTSCredentials) throws -> URL {
        let rawValue = credentials.value(for: "baseURL").isEmpty ? defaultBaseURL : credentials.value(for: "baseURL")
        guard let url = URL(string: rawValue.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme,
              !scheme.isEmpty else {
            throw TTSProviderError.invalidServerURL
        }
        return url.standardizedBaseURL
    }

    private func cachedVoices() -> [TTSVoice] {
        guard let data = userDefaults.data(forKey: voicesCacheKey),
              let voices = try? JSONDecoder().decode([CachedVoice].self, from: data) else {
            return fallbackVoices
        }
        let mapped = voices.map { TTSVoice(id: $0.id, name: $0.name, language: $0.language) }
        return mapped.isEmpty ? fallbackVoices : mapped
    }

    private func saveCachedVoices(_ voices: [TTSVoice]) {
        let cached = voices.map { CachedVoice(id: $0.id, name: $0.name, language: $0.language) }
        if let data = try? JSONEncoder().encode(cached) {
            userDefaults.set(data, forKey: voicesCacheKey)
        }
    }

    private func errorMessage(from data: Data, statusCode: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let detail = json["detail"] as? String {
                return "VoxCPM 请求失败：HTTP \(statusCode): \(detail)"
            }
            if let error = json["error"] as? String {
                return "VoxCPM 请求失败：HTTP \(statusCode): \(error)"
            }
            if let message = json["message"] as? String {
                return "VoxCPM 请求失败：HTTP \(statusCode): \(message)"
            }
        }

        let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if body.isEmpty {
            return "VoxCPM 请求失败：HTTP \(statusCode)。"
        }
        return "VoxCPM 请求失败：HTTP \(statusCode): \(body)"
    }
}

private extension VoxCPMTTSProvider {
    struct CachedVoice: Codable {
        let id: String
        let name: String
        let language: String
    }
}

private extension URL {
    var standardizedBaseURL: URL {
        if absoluteString.hasSuffix("/") {
            return self
        }
        return appendingPathComponent("")
    }
}
