# DashScope TTS Implementation Notes

The first implementation prioritizes Qwen3-TTS realtime because it supports bidirectional WebSocket streaming and lower first-audio latency than full-request HTTP synthesis.

## Qwen3-TTS Realtime

- Endpoint: `wss://dashscope.aliyuncs.com/api-ws/v1/realtime?model=<model>`.
- Authentication: `Authorization: Bearer <DASHSCOPE_API_KEY>` during the WebSocket handshake.
- Session setup uses `session.update`.
- Text is sent with `input_text_buffer.append`, then `input_text_buffer.commit`.
- Audio chunks arrive as `response.audio.delta` events. The `delta` field is base64 encoded audio.
- The app requests `response_format = pcm` and `sample_rate = 24000`, then feeds mono 16-bit PCM into `AVAudioEngine`.
- The UI speed range is `0.5-3.0`. DashScope speech rate is capped to the provider documented range, then rates above that cap are completed with local `AVAudioUnitTimePitch` playback acceleration.

## CosyVoice HTTP

CosyVoice non-realtime HTTP uses `POST https://dashscope.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer`. Streaming HTTP responses are enabled with `X-DashScope-SSE: enable`.

`cosyvoice-v3-flash` and `cosyvoice-v3-plus` are implemented through the same `TTSProvider` interface. The app requests `format = pcm` and `sample_rate = 24000` so CosyVoice audio chunks can reuse the existing `AVAudioEngine` PCM playback path. SSE `data:` payloads are parsed as JSON and audio chunks are read from `output.audio.data`.

CosyVoice V3 uses V3-specific voice IDs. The app lists `longanyang` and `longanhuan` for Plus, and adds common Flash voices such as `longhuhu_v3`, `longxiaochun_v3`, `longxiaoxia_v3`, `longshuo_v3`, `longshu_v3`, and `loongbella_v3`.

## References

- Aliyun Qwen-TTS realtime WebSocket API reference: https://help.aliyun.com/zh/model-studio/interactive-process-of-qwen-tts-realtime-synthesis
- Aliyun Qwen-TTS realtime client events: https://help.aliyun.com/zh/model-studio/qwen-tts-realtime-client-events
- Aliyun Qwen-TTS realtime server events: https://help.aliyun.com/zh/model-studio/qwen-tts-realtime-server-events
- Aliyun CosyVoice HTTP API reference: https://help.aliyun.com/zh/model-studio/non-realtime-cosyvoice-api/
- Aliyun CosyVoice voice list: https://help.aliyun.com/zh/model-studio/cosyvoice-voice-list
