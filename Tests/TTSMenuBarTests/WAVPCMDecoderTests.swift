import Foundation
import Testing
@testable import TTSMenuBar

@Test func decodesMonoPCM16LEWAV() throws {
        let samples: [Int16] = [0, 1_000, -1_000, Int16.max, Int16.min]
        let wav = makeWAV(samples: samples, sampleRate: 48_000)

        let decoded = try WAVPCMDecoder.decode(wav)

        #expect(decoded.sampleRate == 48_000)
        #expect(decoded.pcm == pcmData(samples))
}

@Test func rejectsNonRIFFData() {
    do {
        _ = try WAVPCMDecoder.decode(Data("not a wav".utf8))
        Issue.record("Expected invalidWAVPayload to be thrown.")
    } catch {
        if case .invalidWAVPayload? = error as? TTSProviderError {
            return
        }
        Issue.record("Expected invalidWAVPayload, got \(error).")
    }
}

@Test func rejectsStereoWAV() {
    let wav = makeWAV(samples: [0, 1], sampleRate: 48_000, channels: 2)

    do {
        _ = try WAVPCMDecoder.decode(wav)
        Issue.record("Expected unsupportedWAVFormat to be thrown.")
    } catch {
        if case .unsupportedWAVFormat? = error as? TTSProviderError {
            return
        }
        Issue.record("Expected unsupportedWAVFormat, got \(error).")
    }
}

@Test func rejectsWAVWithoutDataChunk() {
    let wav = makeWAV(samples: [0, 1], sampleRate: 48_000, includeDataChunk: false)

    do {
        _ = try WAVPCMDecoder.decode(wav)
        Issue.record("Expected missingWAVDataChunk to be thrown.")
    } catch {
        if case .missingWAVDataChunk? = error as? TTSProviderError {
            return
        }
        Issue.record("Expected missingWAVDataChunk, got \(error).")
    }
}

private func makeWAV(
    samples: [Int16],
    sampleRate: UInt32,
    channels: UInt16 = 1,
    includeDataChunk: Bool = true
) -> Data {
    var data = Data()
    let pcm = pcmData(samples)
    let fmtChunkSize: UInt32 = 16
    let audioFormat: UInt16 = 1
    let bitsPerSample: UInt16 = 16
    let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
    let blockAlign = channels * (bitsPerSample / 8)
    let riffSize = 4 + (8 + fmtChunkSize) + (includeDataChunk ? 8 + UInt32(pcm.count) : 0)

    data.appendASCII("RIFF")
    data.appendLittleEndian(riffSize)
    data.appendASCII("WAVE")
    data.appendASCII("fmt ")
    data.appendLittleEndian(fmtChunkSize)
    data.appendLittleEndian(audioFormat)
    data.appendLittleEndian(channels)
    data.appendLittleEndian(sampleRate)
    data.appendLittleEndian(byteRate)
    data.appendLittleEndian(blockAlign)
    data.appendLittleEndian(bitsPerSample)
    if includeDataChunk {
        data.appendASCII("data")
        data.appendLittleEndian(UInt32(pcm.count))
        data.append(pcm)
    }
    return data
}

private func pcmData(_ samples: [Int16]) -> Data {
    var data = Data()
    for sample in samples {
        data.appendLittleEndian(UInt16(bitPattern: sample))
    }
    return data
}

private extension Data {
    mutating func appendASCII(_ text: String) {
        append(Data(text.utf8))
    }

    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { append(contentsOf: $0) }
    }
}
