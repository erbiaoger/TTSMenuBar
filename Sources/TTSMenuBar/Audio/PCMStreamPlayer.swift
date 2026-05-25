import AVFoundation
import Foundation

final class PCMStreamPlayer {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate: Double
    private let channels: AVAudioChannelCount
    private let queue = DispatchQueue(label: "TTSMenuBar.PCMStreamPlayer")
    private var isPrepared = false

    init(sampleRate: Double = 24_000, channels: AVAudioChannelCount = 1) {
        self.sampleRate = sampleRate
        self.channels = channels
    }

    func playPCM(_ data: Data) throws {
        guard !data.isEmpty else { return }
        let buffer = try makeFloatBuffer(fromPCM16LE: data)

        try queue.sync {
            try prepareIfNeeded()
            player.scheduleBuffer(buffer, completionHandler: nil)
            if !player.isPlaying {
                player.play()
            }
        }
    }

    func stop() {
        queue.sync {
            player.stop()
            engine.stop()
            engine.reset()
            isPrepared = false
        }
    }

    private func prepareIfNeeded() throws {
        guard !isPrepared else { return }

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: channels,
            interleaved: false
        )!

        if !engine.attachedNodes.contains(player) {
            engine.attach(player)
        }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        isPrepared = true
    }

    private func makeFloatBuffer(fromPCM16LE data: Data) throws -> AVAudioPCMBuffer {
        let frameCount = data.count / MemoryLayout<Int16>.size
        guard frameCount > 0 else { throw AudioPlaybackError.invalidPCMData }

        let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: channels,
            interleaved: false
        )!

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frameCount)),
              let channelData = buffer.floatChannelData else {
            throw AudioPlaybackError.bufferAllocationFailed
        }

        buffer.frameLength = AVAudioFrameCount(frameCount)

        data.withUnsafeBytes { rawBuffer in
            let bytes = rawBuffer.bindMemory(to: UInt8.self)
            for frame in 0..<frameCount {
                let low = UInt16(bytes[frame * 2])
                let high = UInt16(bytes[frame * 2 + 1]) << 8
                let sample = Int16(bitPattern: high | low)
                channelData[0][frame] = Float(sample) / Float(Int16.max)
            }
        }

        return buffer
    }
}

enum AudioPlaybackError: LocalizedError {
    case invalidPCMData
    case bufferAllocationFailed

    var errorDescription: String? {
        switch self {
        case .invalidPCMData:
            return "收到的 PCM 音频数据为空或长度不正确。"
        case .bufferAllocationFailed:
            return "无法分配音频播放缓冲区。"
        }
    }
}
