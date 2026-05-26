import Foundation

final class SpeechCoordinator {
    private let settings: AppSettings
    private let credentialStore: TTSCredentialStore
    private let player: PCMStreamPlayer
    private let chunker: TextChunker
    private var task: Task<Void, Never>?

    var isSpeaking: Bool {
        task != nil
    }

    init(
        settings: AppSettings,
        credentialStore: TTSCredentialStore = TTSCredentialStore(),
        player: PCMStreamPlayer = PCMStreamPlayer(),
        chunker: TextChunker = TextChunker()
    ) {
        self.settings = settings
        self.credentialStore = credentialStore
        self.player = player
        self.chunker = chunker
    }

    func speak(_ text: String, onError: @escaping (Error) -> Void, onFinished: @escaping () -> Void) {
        stop()

        task = Task { [weak self] in
            guard let self else { return }
            do {
                let provider = TTSProviderRegistry.provider(id: settings.providerID)
                let credentials = try credentialStore.read(provider: provider)

                let chunks = chunker.chunks(from: text)
                guard !chunks.isEmpty else { throw TextSelectionError.emptySelection }

                let requestedSpeed = min(max(settings.speed, 0.5), 3.0)
                let providerSpeed = min(requestedSpeed, provider.maximumProviderSpeed)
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

                    let stream = provider.synthesizeStream(request, credentials: credentials)
                    for try await audio in stream {
                        try Task.checkCancellation()
                        try player.playPCM(audio, sampleRate: provider.pcmSampleRate, playbackRate: localPlaybackRate)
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
