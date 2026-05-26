# Providers

Cloud TTS provider implementations.

- `DashScopeTTSProvider.swift`: Aliyun Bailian/DashScope Qwen3-TTS realtime WebSocket provider, CosyVoice HTTP/SSE provider path, and static model and voice metadata.
- `TencentCloudTTSProvider.swift`: Tencent Cloud realtime WebSocket TTS provider. It signs request URLs with Tencent Cloud `AppID`, `SecretID`, and `SecretKey`, then streams PCM 16 kHz audio frames into the shared playback pipeline.
- `XunfeiTTSProvider.swift`: iFlytek online WebSocket TTS provider. It signs the WebSocket handshake with `AppID`, `APIKey`, and `APISecret`, sends one text synthesis request, and yields decoded PCM 16 kHz audio chunks.
