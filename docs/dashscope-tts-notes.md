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

The first runnable build keeps CosyVoice in the selectable model metadata, but synthesis is implemented through the Qwen3 realtime WebSocket path. CosyVoice HTTP streaming can be added behind the same `TTSProvider` interface without changing menu bar or playback code.

## References

- Aliyun Qwen-TTS realtime WebSocket API reference: https://help.aliyun.com/zh/model-studio/interactive-process-of-qwen-tts-realtime-synthesis
- Aliyun Qwen-TTS realtime client events: https://help.aliyun.com/zh/model-studio/qwen-tts-realtime-client-events
- Aliyun Qwen-TTS realtime server events: https://help.aliyun.com/zh/model-studio/qwen-tts-realtime-server-events
- Aliyun CosyVoice HTTP API reference: https://help.aliyun.com/zh/model-studio/non-realtime-cosyvoice-api/
