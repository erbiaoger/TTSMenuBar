import CryptoKit
import Foundation

final class XunfeiTTSProvider: TTSProvider {
    let id = "xunfei"
    let displayName = "科大讯飞 TTS"
    let defaultModel = "xunfei-online-tts-16k"
    let credentialFields = [
        TTSCredentialField(id: "appID", name: "AppID", placeholder: "讯飞开放平台 AppID", isSecret: false),
        TTSCredentialField(id: "apiKey", name: "APIKey", placeholder: "讯飞 APIKey", isSecret: false),
        TTSCredentialField(id: "apiSecret", name: "APISecret", placeholder: "讯飞 APISecret", isSecret: true)
    ]
    let pcmSampleRate = 16_000.0
    let maximumProviderSpeed = 2.0

    private let host = "tts-api.xfyun.cn"
    private let path = "/v2/tts"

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
                id: defaultModel,
                name: "讯飞在线语音合成 16k",
                transport: .webSocket,
                supportsInstruction: false,
                notes: "讯飞开放平台 WebSocket 在线语音合成，PCM 16k 输出。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        [
            TTSVoice(id: "xiaoyan", name: "小燕", language: "中文"),
            TTSVoice(id: "xiaofeng", name: "小峰", language: "中文"),
            TTSVoice(id: "aisxping", name: "讯飞小萍", language: "中文"),
            TTSVoice(id: "aisjinger", name: "讯飞小婧", language: "中文"),
            TTSVoice(id: "aisbabyxu", name: "许小宝", language: "中文")
        ]
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        _ = try credentials.requiredValue(for: "appID", named: "讯飞 AppID")
        let url = try signedURL(credentials: credentials)
        if let error = try await probeValidationFailureIfNeeded(credentials: credentials, signedURL: url) {
            throw error
        }
    }

    private func runSynthesis(
        request: TTSRequest,
        credentials: TTSCredentials,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        let appID = try credentials.requiredValue(for: "appID", named: "讯飞 AppID")
        let url = try signedURL(credentials: credentials)
        let webSocket = URLSession.shared.webSocketTask(with: url)
        webSocket.resume()
        try await send(request: request, appID: appID, webSocket: webSocket)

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
            if let handshakeError = try await probeHandshakeFailureIfNeeded(error, signedURL: url) {
                throw handshakeError
            }
            throw mapWebSocketError(error)
        }
    }

    private func signedURL(credentials: TTSCredentials) throws -> URL {
        let apiKey = try credentials.requiredValue(for: "apiKey", named: "讯飞 APIKey")
        let apiSecret = try credentials.requiredValue(for: "apiSecret", named: "讯飞 APISecret")
        let date = Self.rfc1123DateFormatter.string(from: Date())
        let signatureOrigin = "host: \(host)\ndate: \(date)\nGET \(path) HTTP/1.1"
        let key = SymmetricKey(data: Data(apiSecret.utf8))
        let signature = HMAC<SHA256>.authenticationCode(for: Data(signatureOrigin.utf8), using: key)
        let signatureText = Data(signature).base64EncodedString()
        let authorizationOrigin = "api_key=\"\(apiKey)\", algorithm=\"hmac-sha256\", headers=\"host date request-line\", signature=\"\(signatureText)\""
        let authorization = Data(authorizationOrigin.utf8).base64EncodedString()

        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "authorization", value: authorization),
            URLQueryItem(name: "date", value: date),
            URLQueryItem(name: "host", value: host)
        ]

        guard let url = components.url else {
            throw TTSProviderError.invalidServerURL
        }
        return url
    }

    private func send(request: TTSRequest, appID: String, webSocket: URLSessionWebSocketTask) async throws {
        let text = Data(request.text.utf8).base64EncodedString()
        let speed = min(max(Int(round((request.speed - 0.5) / 1.5 * 100.0)), 0), 100)
        let pitch = min(max(Int(round((request.pitch - 0.5) / 1.5 * 100.0)), 0), 100)
        let payload: [String: Any] = [
            "common": [
                "app_id": appID
            ],
            "business": [
                "aue": "raw",
                "auf": "audio/L16;rate=16000",
                "vcn": request.voice,
                "tte": "UTF8",
                "speed": speed,
                "volume": min(max(request.volume, 0), 100),
                "pitch": pitch
            ],
            "data": [
                "status": 2,
                "text": text
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        guard let json = String(data: data, encoding: .utf8) else {
            throw TTSProviderError.serverError("无法编码讯飞请求。")
        }
        try await webSocket.send(.string(json))
    }

    private func handle(
        message: URLSessionWebSocketTask.Message,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) throws -> Bool {
        let data: Data
        switch message {
        case .data(let payload):
            data = payload
        case .string(let text):
            data = Data(text.utf8)
        @unknown default:
            return false
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        let code = json["code"] as? Int ?? 0
        if code != 0 {
            let message = json["message"] as? String ?? "讯飞语音合成失败。"
            throw TTSProviderError.serverError(message)
        }

        guard let responseData = json["data"] as? [String: Any] else {
            return false
        }
        if let audioBase64 = responseData["audio"] as? String,
           let audio = Data(base64Encoded: audioBase64, options: .ignoreUnknownCharacters),
           !audio.isEmpty {
            continuation.yield(audio)
        }
        if responseData["status"] as? Int == 2 {
            continuation.finish()
            return true
        }
        return false
    }

    private func mapWebSocketError(_ error: Error) -> Error {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorBadServerResponse {
            return TTSProviderError.serverError("讯飞服务端返回了无效响应。请检查 AppID、APIKey、APISecret 是否来自同一个应用，并确认已开通在线语音合成服务。")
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

    private func probeHandshakeFailureIfNeeded(_ error: Error, signedURL: URL) async throws -> Error? {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain, nsError.code == NSURLErrorBadServerResponse else {
            return nil
        }

        var components = URLComponents(url: signedURL, resolvingAgainstBaseURL: false)
        components?.scheme = "https"
        guard let probeURL = components?.url else {
            return nil
        }

        do {
            let (data, response) = try await URLSession.shared.data(from: probeURL)
            let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let http = response as? HTTPURLResponse {
                let detail = body.isEmpty ? "HTTP \(http.statusCode)" : "HTTP \(http.statusCode): \(body)"
                return TTSProviderError.serverError("讯飞握手失败。\(detail)")
            }
            if !body.isEmpty {
                return TTSProviderError.serverError("讯飞握手失败。\(body)")
            }
        } catch {
            return mapWebSocketError(error)
        }
        return nil
    }

    private func probeValidationFailureIfNeeded(
        credentials: TTSCredentials,
        signedURL: URL
    ) async throws -> Error? {
        var components = URLComponents(url: signedURL, resolvingAgainstBaseURL: false)
        components?.scheme = "https"
        guard let probeURL = components?.url else {
            return nil
        }

        let (data, response) = try await URLSession.shared.data(from: probeURL)
        guard let http = response as? HTTPURLResponse else {
            throw TTSProviderError.invalidHTTPResponse
        }
        guard !(400..<600).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            var message = body.isEmpty ? "讯飞握手失败。HTTP \(http.statusCode)" : "讯飞握手失败。HTTP \(http.statusCode): \(body)"
            if body.localizedCaseInsensitiveContains("apikey not found"),
               let hint = decodedAPIKeyHint(for: credentials.value(for: "apiKey")) {
                message += " \(hint)"
            }
            return TTSProviderError.serverError(message)
        }
        return nil
    }

    private func decodedAPIKeyHint(for apiKey: String) -> String? {
        guard let data = Data(base64Encoded: apiKey),
              let decoded = String(data: data, encoding: .utf8),
              !decoded.isEmpty,
              decoded.allSatisfy({ $0.isASCII && !$0.isNewline }) else {
            return nil
        }
        return "当前填写的 APIKey 看起来像 Base64 编码后的字符串，解码后是 `\(decoded)`。请确认你填的是讯飞控制台显示的原始 APIKey，而不是被编码后的值。"
    }

    private static let rfc1123DateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter
    }()
}
