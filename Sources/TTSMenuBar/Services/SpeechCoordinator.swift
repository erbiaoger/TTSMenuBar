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

    func speak(_ text: String, profile: TTSProfile, onError: @escaping (Error) -> Void, onFinished: @escaping () -> Void) {
        stop()

        task = Task { [weak self] in
            guard let self else { return }
            do {
                let provider = TTSProviderRegistry.provider(id: profile.providerID)
                let credentials = try credentialStore.read(provider: provider)

                let chunks = chunker.chunks(from: text)
                guard !chunks.isEmpty else { throw TextSelectionError.emptySelection }

                let requestedSpeed = min(max(profile.speed, 0.5), 3.0)
                let providerSpeed = min(requestedSpeed, provider.maximumProviderSpeed)
                let localPlaybackRate = requestedSpeed / providerSpeed

                for chunk in chunks {
                    try Task.checkCancellation()
                    let request = TTSRequest(
                        text: chunk,
                        model: profile.model,
                        voice: profile.voice,
                        speed: providerSpeed,
                        format: profile.outputFormat,
                        styleInstruction: profile.styleInstruction,
                        volume: profile.volume,
                        pitch: profile.pitch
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
