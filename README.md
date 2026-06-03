# TTSMenuBar

macOS menu bar TTS tool. Select text in any app, press a profile shortcut, and the app sends the text to that profile's configured TTS provider for AI speech playback.

## Current Scope

- Swift + SwiftUI + AppKit menu bar app.
- Two fixed reading profiles: `Control + A` for `当前配置` and `Control + Q` for `中文配置`.
- Selected-text reading through Accessibility API, with clipboard fallback that restores the previous clipboard.
- Multi-provider TTS support: DashScope, Tencent Cloud TTS, iFlytek TTS, ElevenLabs, and VoxCPM.
- DashScope provider for Aliyun Bailian Qwen3-TTS realtime WebSocket synthesis and CosyVoice V3 HTTP synthesis.
- Tencent Cloud realtime WebSocket TTS, iFlytek WebSocket online TTS, ElevenLabs HTTP streaming TTS, and VoxCPM FastAPI REST TTS providers.
- PCM streaming playback through `AVAudioEngine`.
- Settings window for provider credentials, per-profile model, voice, speed, style instruction, output format, fixed shortcuts, and permission status.
- Speed control supports `0.5-3.0`; provider speed is capped to its documented range and extra speed is applied in local playback.
- Provider credentials are stored in macOS Keychain, not plaintext files.

## Folders

- `Sources/TTSMenuBar/App`: app entry point, menu bar controller, and app orchestration.
- `Sources/TTSMenuBar/Audio`: audio playback pipeline.
- `Sources/TTSMenuBar/Models`: shared data models and provider protocol.
- `Sources/TTSMenuBar/Providers`: TTS provider implementations.
- `Sources/TTSMenuBar/Services`: system services such as hotkeys, Keychain, text selection, settings, and chunking.
- `Sources/TTSMenuBar/UI`: SwiftUI settings interface.
- `Sources/TTSMenuBar/Utilities`: small shared helpers.
- `scripts`: build and packaging scripts.
- `docs`: technical notes and implementation references.

## Build

Command Line Tools are enough for the SwiftPM build:

```bash
swift build
```

Create a local `.app` bundle:

```bash
./scripts/package_app.sh
open /Applications/TTSMenuBar.app
```

The packaging script always creates `.build/app/TTSMenuBar.app` first, then copies it to `/Applications/TTSMenuBar.app`.

The app needs Accessibility permission for best selected-text detection. The settings window includes a permission prompt button.

## Provider Setup

Open Settings from the menu bar item, choose `当前配置` or `中文配置`, then edit that profile's provider, model, voice, speed, style instruction, output format, volume, and pitch.

Credentials are shared by provider and saved to Keychain under service `TTSMenuBar`. Two profiles using the same provider reuse the same credential values.

Selected text is sent to the provider configured by the shortcut profile:

- `Control + A`: reads with `当前配置`.
- `Control + Q`: reads with `中文配置`.

## Supported Providers

- `qwen3-tts-*-realtime`: low-latency realtime WebSocket TTS.
- `cosyvoice-v3-flash`: HTTP/SSE TTS, lower latency CosyVoice V3 path.
- `cosyvoice-v3-plus`: HTTP/SSE TTS, quality-prioritized CosyVoice V3 path.
- `tencent-realtime-16k`: Tencent Cloud realtime WebSocket TTS with PCM 16 kHz playback.
- `tencent-streaming-text-16k`: Tencent Cloud streaming-text WebSocket TTS for incremental text input style playback.
- `xunfei-online-tts-16k`: iFlytek online WebSocket TTS with PCM 16 kHz playback.
- `eleven_flash_v2_5`: ElevenLabs low-latency HTTP streaming TTS with PCM 24 kHz playback.
- `eleven_turbo_v2_5`: ElevenLabs low-latency quality-balanced HTTP streaming TTS with PCM 24 kHz playback.
- `eleven_multilingual_v2`: ElevenLabs stable multilingual HTTP streaming TTS with PCM 24 kHz playback.
- `eleven_v3`: ElevenLabs expressive HTTP streaming TTS with PCM 24 kHz playback.
- `voxcpm2-sync-wav`: VoxCPM FastAPI REST TTS with WAV response decoded to PCM 48 kHz locally.

Credential fields:

- DashScope: `DashScope API Key`.
- Tencent Cloud: `AppID`, `SecretID`, `SecretKey`.
- iFlytek: `AppID`, `APIKey`, `APISecret`.
- ElevenLabs: `ElevenLabs API Key`; optional `自定义 Voice ID` is used when the `自定义 Voice ID` voice is selected.
- VoxCPM: `Base URL`, `API Key`. The app validates `/readyz`, fetches `/v1/voices`, caches the voice list locally, and uses `/v1/text-to-speech/:voice_id` for synthesis.

Tencent Cloud currently exposes a larger built-in voice catalog in the app, including common realtime voices such as `智小柔`, `智小敏`, `智小悟`, `智小虎`, `暖心阿灿`, `专业梓欣`, `智斌`, `月华`, `飞镜`, `千嶂`, `爱小豪`, and `WeJames`.
