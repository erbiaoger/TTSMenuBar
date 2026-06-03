# Providers

Cloud TTS provider implementations.

- `DashScopeTTSProvider.swift`: Aliyun Bailian/DashScope Qwen3-TTS realtime WebSocket provider, CosyVoice HTTP/SSE provider path, and static model and voice metadata.
- `TencentCloudTTSProvider.swift`: Tencent Cloud TTS provider. It now supports both realtime WebSocket TTS (`/stream_ws`) and streaming-text WebSocket TTS (`/stream_wsv2`), signs request URLs with Tencent Cloud `AppID`, `SecretID`, and `SecretKey`, validates the true AppID through CAM, and exposes a larger set of common Tencent Cloud voices.
- `XunfeiTTSProvider.swift`: iFlytek online WebSocket TTS provider. It signs the WebSocket handshake with `AppID`, `APIKey`, and `APISecret`, sends one text synthesis request, and yields decoded PCM 16 kHz audio chunks.
- `ElevenLabsTTSProvider.swift`: ElevenLabs HTTP streaming TTS provider. It calls `/v1/text-to-speech/:voice_id/stream`, requests raw PCM 24 kHz audio, validates API keys through `/v1/user/subscription`, and supports built-in or custom Voice IDs.
- `VoxCPMTTSProvider.swift`: VoxCPM FastAPI REST provider. It validates `Base URL` and `API Key` against `/readyz` and `/v1/voices`, caches fetched voices in `UserDefaults`, calls `/v1/text-to-speech/:voice_id`, and decodes returned WAV into mono PCM 48 kHz for playback.
