import CryptoKit
import Foundation

final class TencentCloudTTSProvider: TTSProvider {
    let id = "tencent"
    let displayName = "腾讯云 TTS"
    let defaultModel = "tencent-realtime-16k"
    let credentialFields = [
        TTSCredentialField(id: "appID", name: "AppID", placeholder: "腾讯云应用 AppID", isSecret: false),
        TTSCredentialField(id: "secretID", name: "SecretID", placeholder: "AKID...", isSecret: false),
        TTSCredentialField(id: "secretKey", name: "SecretKey", placeholder: "腾讯云 SecretKey", isSecret: true)
    ]
    let pcmSampleRate = 16_000.0
    let maximumProviderSpeed = 2.0

    private let host = "tts.cloud.tencent.com"
    private let path = "/stream_ws"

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
                name: "腾讯云实时语音合成 16k",
                transport: .webSocket,
                supportsInstruction: false,
                notes: "WebSocket 流式 TTS，PCM 16k 输出。"
            )
        ]
    }

    func listVoices(model: String) -> [TTSVoice] {
        [
            TTSVoice(id: "101001", name: "智瑜", language: "中文"),
            TTSVoice(id: "101002", name: "智聆", language: "中文"),
            TTSVoice(id: "101003", name: "智美", language: "中文"),
            TTSVoice(id: "101004", name: "智云", language: "中文"),
            TTSVoice(id: "101005", name: "智莉", language: "中文")
        ]
    }

    func validateCredential(_ credentials: TTSCredentials) async throws {
        _ = try signedURL(text: "验证", voice: "101001", speed: 1.0, volume: 50, credentials: credentials)
    }

    private func runSynthesis(
        request: TTSRequest,
        credentials: TTSCredentials,
        continuation: AsyncThrowingStream<Data, Error>.Continuation
    ) async throws {
        let url = try signedURL(
            text: request.text,
            voice: request.voice,
            speed: request.speed,
            volume: request.volume,
            credentials: credentials
        )

        let webSocket = URLSession.shared.webSocketTask(with: url)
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
            throw mapWebSocketError(error)
        }
    }

    private func signedURL(
        text: String,
        voice: String,
        speed: Double,
        volume: Int,
        credentials: TTSCredentials
    ) throws -> URL {
        let appID = try credentials.requiredValue(for: "appID", named: "腾讯云 AppID")
        let secretID = try credentials.requiredValue(for: "secretID", named: "腾讯云 SecretID")
        let secretKey = try credentials.requiredValue(for: "secretKey", named: "腾讯云 SecretKey")
        let now = Int(Date().timeIntervalSince1970)
        let sessionID = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let providerSpeed = min(max(Int(round((speed - 1.0) * 4.0)), -2), 6)
        let providerVolume = min(max(volume / 10, 0), 10)

        var parameters: [String: String] = [
            "Action": "TextToStreamAudioWS",
            "AppId": appID,
            "Codec": "pcm",
            "Expired": "\(now + 3600)",
            "ModelType": "1",
            "SampleRate": "16000",
            "SecretId": secretID,
            "SessionId": sessionID,
            "Speed": "\(providerSpeed)",
            "Text": text,
            "Timestamp": "\(now)",
            "VoiceType": voice,
            "Volume": "\(providerVolume)"
        ]

        let canonicalQuery = parameters
            .sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
        let signText = "GET\(host)\(path)?\(canonicalQuery)"
        let key = SymmetricKey(data: Data(secretKey.utf8))
        let signature = HMAC<Insecure.SHA1>.authenticationCode(for: Data(signText.utf8), using: key)
        parameters["Signature"] = Data(signature).base64EncodedString()

        var components = URLComponents()
        components.scheme = "wss"
        components.host = host
        components.path = path
        components.queryItems = parameters
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }

        guard let url = components.url else {
            throw TTSProviderError.invalidServerURL
        }
        return url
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
