# Audio

Audio output code lives here.

- `PCMStreamPlayer.swift`: accepts 16-bit little-endian mono PCM chunks and schedules them into `AVAudioEngine` for low-latency playback.
