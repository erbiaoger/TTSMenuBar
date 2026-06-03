# Audio

Audio output code lives here.

- `PCMStreamPlayer.swift`: accepts 16-bit little-endian mono PCM chunks and schedules them into `AVAudioEngine` for low-latency playback.
- `WAVPCMDecoder.swift`: validates RIFF/WAVE PCM16 mono WAV payloads and extracts the raw `data` chunk for providers that return WAV instead of PCM.
