import Foundation

final class SpeechCoordinator {
    private let provider: TTSProvider
    private let settings: AppSettings
    private let keychain: KeychainStore
    private let player: PCMStreamPlayer
    private let chunker: TextChunker
    private var task: Task<Void, Never>?

    var isSpeaking: Bool {
        task != nil
    }

    init(
        provider: TTSProvider,
        settings: AppSettings,
        keychain: KeychainStore = .shared,
        player: PCMStreamPlayer = PCMStreamPlayer(),
        chunker: TextChunker = TextChunker()
    ) {
        self.provider = provider
        self.settings = settings
        self.keychain = keychain
        self.player = player
        self.chunker = chunker
    }

    func speak(_ text: String, onError: @escaping (Error) -> Void, onFinished: @escaping () -> Void) {
        stop()

        task = Task { [weak self] in
            guard let self else { return }
            do {
                let apiKey = try keychain.read(account: "DASHSCOPE_API_KEY") ?? ""
                guard !apiKey.isEmpty else { throw TTSProviderError.emptyAPIKey }

                let chunks = chunker.chunks(from: text)
                guard !chunks.isEmpty else { throw TextSelectionError.emptySelection }

                let requestedSpeed = min(max(settings.speed, 0.5), 3.0)
                let providerSpeed = min(requestedSpeed, 2.0)
                let localPlaybackRate = requestedSpeed / providerSpeed

                for chunk in chunks {
                    try Task.checkCancellation()
                    let request = TTSRequest(
                        text: chunk,
                        model: settings.model,
                        voice: settings.voice,
                        speed: providerSpeed,
                        format: settings.outputFormat,
                        styleInstruction: settings.styleInstruction,
                        volume: settings.volume,
                        pitch: settings.pitch
                    )

                    let stream = provider.synthesizeStream(request, apiKey: apiKey)
                    for try await audio in stream {
                        try Task.checkCancellation()
                        try player.playPCM(audio, playbackRate: localPlaybackRate)
                    }
                }

                runOnMain {
                    self.task = nil
                    onFinished()
                }
            } catch is CancellationError {
                runOnMain {
                    self.task = nil
                    onFinished()
                }
            } catch {
                player.stop()
                runOnMain {
                    self.task = nil
                    onError(error)
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player.stop()
    }
}
