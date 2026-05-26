import CryptoKit
import Foundation

final class TencentCloudTTSProvider: TTSProvider {
    let id = "tencent"
    let displayName = "腾讯云 TTS"
    let defaultModel = "tencent-realtime-16k"
    let credentialFields = [
        TTSCredentialField(id: "appID", name: "AppID", placeholder: "腾讯云应用 AppID（纯数字）", isSecret: false),
        TTSCredentialField(id: "secretID", name: "SecretID", placeholder: "AKID...", isSecret: false),
        TTSCredentialField(id: "secretKey", name: "SecretKey", placeholder: "腾讯云 SecretKey", isSecret: true)
    ]
    let pcmSampleRate = 16_000.0
    let maximumProviderSpeed = 2.0

    private let host = "tts.cloud.tencent.com"
    private let realtimePath = "/stream_ws"
    private let streamingTextPath = "/stream_wsv2"
    private let realtimeModelID = "tencent-realtime-16k"
    private let streamingTextModelID = "tencent-streaming-text-16k"
    private struct SignedHandshake {
        let url: URL
        let authorization: String
        let sessionID: String
    }

    func synthesizeStream(_ request: TTSRequest, credentials: TTSCredentials) -> AsyncThrowingStream<Data, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    if request.model == streamingTextModelID {
                        try await runStreamingTextSynthesis(request: request, credentials: credentials, continuation: continuation)
                    } else {
                        try await runRealtimeSynthesis(request: request, credentials: credentials, continuation: continuation)
                    }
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
                id: realtimeModelID,
                name: "腾讯云实时语音合成 16k",
                transport: .webSocket,
                supportsInstruction: false,
                notes: "WebSocket 流式 TTS，PCM 16k 输出。"
            ),
            TTSModel(
                id: streamingTextModelID,
                name: "腾讯云流式文本语音合成 16k",
                transport: .webSocket,
                supportsInstruction: false,
                notes: "适合 LLM 边生成边播报的流式文本接口，PCM 16k 输出。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        [
            TTSVoice(id: "502001", name: "智小柔", language: "中英文"),
            TTSVoice(id: "502003", name: "智小敏", language: "中英文"),
            TTSVoice(id: "502004", name: "智小满", language: "中英文"),
            TTSVoice(id: "502005", name: "智小解", language: "中英文"),
            TTSVoice(id: "502006", name: "智小悟", language: "中英文"),
            TTSVoice(id: "502007", name: "智小虎", language: "中英文"),
            TTSVoice(id: "602003", name: "爱小悠", language: "中英文"),
            TTSVoice(id: "602004", name: "暖心阿灿", language: "中英文"),
            TTSVoice(id: "602005", name: "专业梓欣", language: "中英文"),
            TTSVoice(id: "603000", name: "懂事少年", language: "中英文"),
            TTSVoice(id: "603001", name: "潇湘妹妹", language: "中英文"),
            TTSVoice(id: "603002", name: "软萌心心", language: "中英文"),
            TTSVoice(id: "603003", name: "随和老李", language: "中英文"),
            TTSVoice(id: "603004", name: "温柔小柠", language: "中英文"),
            TTSVoice(id: "603005", name: "知心大林", language: "中英文"),
            TTSVoice(id: "603006", name: "沉稳青叔", language: "中英文"),
            TTSVoice(id: "603007", name: "邻家女孩", language: "中英文"),
            TTSVoice(id: "501000", name: "智斌", language: "中文"),
            TTSVoice(id: "501001", name: "智兰", language: "中文"),
            TTSVoice(id: "501002", name: "智菊", language: "中文"),
            TTSVoice(id: "501003", name: "智宇", language: "中文"),
            TTSVoice(id: "501004", name: "月华", language: "中文"),
            TTSVoice(id: "501005", name: "飞镜", language: "中文"),
            TTSVoice(id: "501006", name: "千嶂", language: "中文"),
            TTSVoice(id: "501007", name: "浅草", language: "中文"),
            TTSVoice(id: "501008", name: "WeJames", language: "英文"),
            TTSVoice(id: "501009", name: "WeWinny", language: "英文"),
            TTSVoice(id: "601008", name: "爱小豪", language: "中文"),
            TTSVoice(id: "601009", name: "爱小芊", language: "中文"),
            TTSVoice(id: "601010", name: "爱小娇", language: "中文"),
            TTSVoice(id: "601011", name: "爱小川", language: "中文"),
            TTSVoice(id: "601012", name: "爱小璟", language: "中文"),
            TTSVoice(id: "601013", name: "爱小伊", language: "中文"),
            TTSVoice(id: "601014", name: "爱小简", language: "中文"),
            TTSVoice(id: "101004", name: "智云", language: "中文"),
            TTSVoice(id: "101013", name: "智辉", language: "中文"),
            TTSVoice(id: "101019", name: "智彤", language: "粤语"),
            TTSVoice(id: "101026", name: "智希", language: "中文"),
            TTSVoice(id: "101027", name: "智梅", language: "中文"),
            TTSVoice(id: "101030", name: "智柯", language: "中文"),
            TTSVoice(id: "101050", name: "WeJack", language: "英文"),
            TTSVoice(id: "101054", name: "智友", language: "中文"),
            TTSVoice(id: "101055", name: "智付", language: "中文")
        ]
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        let inputAppID = try credentials.requiredValue(for: "appID", named: "腾讯云 AppID")
        _ = try signedHandshake(
            action: "TextToStreamAudioWS",
            text: "验证",
            voice: "502001",
            speed: 1.0,
            volume: 50,
            path: realtimePath,
            extraParameters: ["ModelType": "1"],
            credentials: credentials
        )
        let actualAppID = try await fetchActualAppID(credentials: credentials)
        guard inputAppID == actualAppID else {
            throw TTSProviderError.serverError("当前填写的不是这组密钥对应的 AppID。此密钥对应的真实 AppID 是 \(actualAppID)，你现在填的是 \(inputAppID)。常见情况是把 UIN/账号 ID 误填到了 AppID。")
        }
    }

    private func runRealtimeSynthesis(
        request: TTSRequest,
        credentials: TTSCredentials,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        let handshake = try signedHandshake(
            action: "TextToStreamAudioWS",
            text: request.text,
            voice: request.voice,
            speed: request.speed,
            volume: request.volume,
            path: realtimePath,
            extraParameters: ["ModelType": "1"],
            credentials: credentials
        )

        var urlRequest = URLRequest(url: handshake.url)
        urlRequest.setValue(handshake.authorization, forHTTPHeaderField: "Authorization")
        let webSocket = URLSession.shared.webSocketTask(with: urlRequest)
        webSocket.resume()

        do {
            while !Task.isCancelled {
                let message = try await webSocket.receive()
                if try handle(message: message, continuation: continuation) {
                    webSocket.cancel(with: .normalClosure, reason: nil)
                    return
                }
            }
        } catch is CancellationError {
            webSocket.cancel(with: .goingAway, reason: nil)
            throw CancellationError()
        } catch {
            webSocket.cancel(with: .normalClosure, reason: nil)
            if let handshakeError = try await probeHandshakeFailureIfNeeded(error, handshake: handshake) {
                throw handshakeError
            }
            throw mapWebSocketError(error)
        }
    }

    private func runStreamingTextSynthesis(
        request: TTSRequest,
        credentials: TTSCredentials,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        let handshake = try signedHandshake(
            action: "TextToStreamAudioWSv2",
            text: nil,
            voice: request.voice,
            speed: request.speed,
            volume: request.volume,
            path: streamingTextPath,
            extraParameters: [
                "EnableSubtitle": "False"
            ],
            credentials: credentials
        )

        var urlRequest = URLRequest(url: handshake.url)
        urlRequest.setValue(handshake.authorization, forHTTPHeaderField: "Authorization")
        let webSocket = URLSession.shared.webSocketTask(with: urlRequest)
        webSocket.resume()

        var hasSentText = false

        do {
            while !Task.isCancelled {
                let message = try await webSocket.receive()
                switch message {
                case .data(let audio):
                    continuation.yield(audio)
                case .string(let text):
                    guard let data = text.data(using: .utf8),
                          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        continue
                    }

                    let code = (json["code"] as? Int) ?? (json["Code"] as? Int) ?? 0
                    if code != 0 {
                        let message = (json["message"] as? String)
                            ?? (json["Message"] as? String)
                            ?? "腾讯云流式文本语音合成失败。"
                        throw TTSProviderError.serverError(message)
                    }

                    if (json["ready"] as? Int) == 1, !hasSentText {
                        try await sendStreamingText(text: request.text, sessionID: handshake.sessionID, webSocket: webSocket)
                        hasSentText = true
                    }

                    if (json["final"] as? Int) == 1 || (json["Final"] as? Int) == 1 {
                        continuation.finish()
                        webSocket.cancel(with: .normalClosure, reason: nil)
                        return
                    }
                @unknown default:
                    continue
                }
            }
        } catch is CancellationError {
            webSocket.cancel(with: .goingAway, reason: nil)
            throw CancellationError()
        } catch {
            webSocket.cancel(with: .normalClosure, reason: nil)
            if let handshakeError = try await probeHandshakeFailureIfNeeded(error, handshake: handshake) {
                throw handshakeError
            }
            throw mapWebSocketError(error)
        }
    }

    private func signedHandshake(
        action: String,
        text: String?,
        voice: String,
        speed: Double,
        volume: Int,
        path: String,
        extraParameters: [String: String] = [:],
        credentials: TTSCredentials
    ) throws -> SignedHandshake {
        let appID = try credentials.requiredValue(for: "appID", named: "腾讯云 AppID")
        guard Int(appID) != nil else {
            throw TTSProviderError.serverError("腾讯云 AppID 必须是纯数字。")
        }
        let secretID = try credentials.requiredValue(for: "secretID", named: "腾讯云 SecretID")
        let secretKey = try credentials.requiredValue(for: "secretKey", named: "腾讯云 SecretKey")
        let now = Int(Date().timeIntervalSince1970)
        let sessionID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let providerSpeed = min(max(speedMappingValue(for: speed), -2.0), 6.0)
        let providerVolume = min(max((Double(volume) - 50.0) / 5.0, -10.0), 10.0)

        var parameters: [String: String] = [
            "Action": action,
            "AppId": appID,
            "Codec": "pcm",
            "Expired": "\(now + 3600)",
            "SampleRate": "16000",
            "SecretId": secretID,
            "SessionId": sessionID,
            "Speed": normalizedString(for: providerSpeed),
            "Timestamp": "\(now)",
            "VoiceType": voice,
            "Volume": normalizedString(for: providerVolume)
        ]
        if let text {
            parameters["Text"] = text
        }
        for (key, value) in extraParameters {
            parameters[key] = value
        }

        let canonicalQuery = parameters
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
        let signText = "GET\(host)\(path)?\(canonicalQuery)"
        let key = SymmetricKey(data: Data(secretKey.utf8))
        let signature = HMAC<Insecure.SHA1>.authenticationCode(for: Data(signText.utf8), using: key)
        let authorization = Data(signature).base64EncodedString()
        parameters["Signature"] = authorization

        let query = parameters
            .sorted { $0.key < $1.key }
            .map { "\(strictURLEncode($0.key))=\(strictURLEncode($0.value))" }
            .joined(separator: "&")

        guard let url = URL(string: "wss://\(host)\(path)?\(query)") else {
            throw TTSProviderError.invalidServerURL
        }
        return SignedHandshake(url: url, authorization: authorization, sessionID: sessionID)
    }

    private func handle(
        message: URLSessionWebSocketTask.Message,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) throws -> Bool {
        switch message {
        case .data(let audio):
            continuation.yield(audio)
            return false
        case .string(let text):
            guard let data = text.data(using: .utf8),
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return false
            }
            let code = (json["code"] as? Int) ?? (json["Code"] as? Int) ?? 0
            if code != 0 {
                let message = (json["message"] as? String)
                    ?? (json["Message"] as? String)
                    ?? "腾讯云语音合成失败。"
                throw TTSProviderError.serverError(message)
            }
            if (json["final"] as? Int) == 1 || (json["Final"] as? Int) == 1 {
                continuation.finish()
                return true
            }
            return false
        @unknown default:
            return false
        }
    }

    private func mapWebSocketError(_ error: Error) -> Error {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorUserAuthenticationRequired {
            return TTSProviderError.serverError("腾讯云鉴权失败。请确认 AppID、SecretID、SecretKey 来自同一腾讯云账号，并且已开通语音合成服务。")
        }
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

    private func speedMappingValue(for speed: Double) -> Double {
        switch speed {
        case ..<0.7:
            return -2.0
        case ..<0.9:
            return -1.0
        case ..<1.1:
            return 0.0
        case ..<1.35:
            return 1.0
        case ..<1.75:
            return 2.0
        default:
            return min((speed - 1.0) * 4.0, 6.0)
        }
    }

    private func normalizedString(for value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.2f", value)
    }

    private func strictURLEncode(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private func probeHandshakeFailureIfNeeded(
        _ error: Error,
        handshake: SignedHandshake
    ) async throws -> Error? {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain,
              nsError.code == NSURLErrorBadServerResponse || nsError.code == NSURLErrorUserAuthenticationRequired else {
            return nil
        }

        var components = URLComponents(url: handshake.url, resolvingAgainstBaseURL: false)
        components?.scheme = "https"
        guard let probeURL = components?.url else {
            return nil
        }

        var request = URLRequest(url: probeURL)
        request.setValue(handshake.authorization, forHTTPHeaderField: "Authorization")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let http = response as? HTTPURLResponse {
                let detail = body.isEmpty ? "HTTP \(http.statusCode)" : "HTTP \(http.statusCode): \(body)"
                return TTSProviderError.serverError("腾讯云握手失败。\(detail)")
            }
            if !body.isEmpty {
                return TTSProviderError.serverError("腾讯云握手失败。\(body)")
            }
        } catch {
            return mapWebSocketError(error)
        }
        return nil
    }

    private func fetchActualAppID(credentials: TTSCredentials) async throws -> String {
        let secretID = try credentials.requiredValue(for: "secretID", named: "腾讯云 SecretID")
        let secretKey = try credentials.requiredValue(for: "secretKey", named: "腾讯云 SecretKey")
        let service = "cam"
        let host = "cam.tencentcloudapi.com"
        let action = "GetUserAppId"
        let version = "2019-01-16"
        let payload = "{}"
        let timestamp = Int(Date().timeIntervalSince1970)
        let date = String(Self.iso8601DateFormatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp))).prefix(10))
        let algorithm = "TC3-HMAC-SHA256"
        let canonicalHeaders = "content-type:application/json; charset=utf-8\nhost:\(host)\nx-tc-action:\(action.lowercased())\n"
        let signedHeaders = "content-type;host;x-tc-action"
        let canonicalRequest = "POST\n/\n\n\(canonicalHeaders)\n\(signedHeaders)\n\(sha256Hex(payload))"
        let credentialScope = "\(date)/\(service)/tc3_request"
        let stringToSign = "\(algorithm)\n\(timestamp)\n\(credentialScope)\n\(sha256Hex(canonicalRequest))"
        let secretDate = hmacSHA256(key: Data(("TC3" + secretKey).utf8), message: date)
        let secretService = hmacSHA256(key: secretDate, message: service)
        let secretSigning = hmacSHA256(key: secretService, message: "tc3_request")
        let signature = hmacSHA256(key: secretSigning, message: stringToSign)
            .map { String(format: "%02x", $0) }
            .joined()
        let authorization = "\(algorithm) Credential=\(secretID)/\(credentialScope), SignedHeaders=\(signedHeaders), Signature=\(signature)"

        var request = URLRequest(url: URL(string: "https://\(host)")!)
        request.httpMethod = "POST"
        request.httpBody = Data(payload.utf8)
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue(host, forHTTPHeaderField: "Host")
        request.setValue(action, forHTTPHeaderField: "X-TC-Action")
        request.setValue(version, forHTTPHeaderField: "X-TC-Version")
        request.setValue(String(timestamp), forHTTPHeaderField: "X-TC-Timestamp")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw TTSProviderError.serverError("无法校验腾讯云 AppID。HTTP \(http.statusCode)\(body.isEmpty ? "" : ": \(body)")")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let responseJSON = json["Response"] as? [String: Any],
              let appID = responseJSON["AppId"] as? Int else {
            throw TTSProviderError.serverError("无法从腾讯云返回中解析 AppID。")
        }
        return String(appID)
    }

    private func sendStreamingText(text: String, sessionID: String, webSocket: URLSessionWebSocketTask) async throws {
        let synthesisPayload: [String: Any] = [
            "session_id": sessionID,
            "message_id": UUID().uuidString,
            "action": "ACTION_SYNTHESIS",
            "data": text
        ]
        try await sendStreamingCommand(synthesisPayload, webSocket: webSocket)

        let completionPayload: [String: Any] = [
            "session_id": sessionID,
            "message_id": UUID().uuidString,
            "action": "ACTION_COMPLETE",
            "data": ""
        ]
        try await sendStreamingCommand(completionPayload, webSocket: webSocket)
    }

    private func sendStreamingCommand(_ payload: [String: Any], webSocket: URLSessionWebSocketTask) async throws {
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let text = String(data: data, encoding: .utf8) else {
            throw TTSProviderError.serverError("无法编码腾讯云流式文本请求。")
        }
        try await webSocket.send(.string(text))
    }

    private func sha256Hex(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func hmacSHA256(key: Data, message: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: key)))
    }

    private static let iso8601DateFormatter = ISO8601DateFormatter()
}
