import Foundation

struct WAVPCMDecodeResult: Equatable {
    let sampleRate: Double
    let pcm: Data
}

enum WAVPCMDecoder {
    static func decode(_ wav: Data) throws -> WAVPCMDecodeResult {
        guard wav.count >= 12 else {
            throw TTSProviderError.invalidWAVPayload
        }
        guard wav.asciiString(at: 0, length: 4) == "RIFF",
              wav.asciiString(at: 8, length: 4) == "WAVE" else {
            throw TTSProviderError.invalidWAVPayload
        }

        var offset = 12
        var sampleRate: UInt32?
        var pcmData: Data?

        while offset + 8 <= wav.count {
            let chunkID = wav.asciiString(at: offset, length: 4)
            let chunkSize = try wav.uint32LE(at: offset + 4)
            let chunkDataStart = offset + 8
            let chunkDataEnd = chunkDataStart + Int(chunkSize)
            if chunkID == "data", chunkDataEnd > wav.count {
                throw TTSProviderError.missingWAVDataChunk
            }
            guard chunkDataEnd <= wav.count else {
                throw TTSProviderError.invalidWAVPayload
            }

            switch chunkID {
            case "fmt ":
                sampleRate = try parseFormatChunk(wav, at: chunkDataStart, size: Int(chunkSize))
            case "data":
                pcmData = wav.subdata(in: chunkDataStart..<chunkDataEnd)
            default:
                break
            }

            offset = chunkDataEnd
            if chunkSize % 2 == 1 {
                offset += 1
            }
        }

        guard let sampleRate else {
            throw TTSProviderError.invalidWAVPayload
        }
        guard let pcmData else {
            throw TTSProviderError.missingWAVDataChunk
        }

        return WAVPCMDecodeResult(sampleRate: Double(sampleRate), pcm: pcmData)
    }

    private static func parseFormatChunk(_ wav: Data, at offset: Int, size: Int) throws -> UInt32 {
        guard size >= 16 else {
            throw TTSProviderError.invalidWAVPayload
        }

        let audioFormat = try wav.uint16LE(at: offset)
        let channelCount = try wav.uint16LE(at: offset + 2)
        let sampleRate = try wav.uint32LE(at: offset + 4)
        let blockAlign = try wav.uint16LE(at: offset + 12)
        let bitsPerSample = try wav.uint16LE(at: offset + 14)

        guard audioFormat == 1,
              channelCount == 1,
              bitsPerSample == 16,
              blockAlign == 2 else {
            throw TTSProviderError.unsupportedWAVFormat
        }

        return sampleRate
    }
}

private extension Data {
    func asciiString(at offset: Int, length: Int) -> String? {
        guard offset >= 0, length >= 0, offset + length <= count else { return nil }
        return String(data: subdata(in: offset..<(offset + length)), encoding: .ascii)
    }

    func uint16LE(at offset: Int) throws -> UInt16 {
        guard offset >= 0, offset + 2 <= count else {
            throw TTSProviderError.invalidWAVPayload
        }
        return subdata(in: offset..<(offset + 2)).withUnsafeBytes { rawBuffer in
            rawBuffer.load(as: UInt16.self).littleEndian
        }
    }

    func uint32LE(at offset: Int) throws -> UInt32 {
        guard offset >= 0, offset + 4 <= count else {
            throw TTSProviderError.invalidWAVPayload
        }
        return subdata(in: offset..<(offset + 4)).withUnsafeBytes { rawBuffer in
            rawBuffer.load(as: UInt32.self).littleEndian
        }
    }
}
