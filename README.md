# TTSMenuBar

macOS menu bar TTS tool. Select text in any app, press the global shortcut, and the app sends the text to the configured cloud TTS provider for AI speech playback.

## Current Scope

- Swift + SwiftUI + AppKit menu bar app.
- Global shortcut, default `Option + Q`.
- Selected-text reading through Accessibility API, with clipboard fallback that restores the previous clipboard.
- DashScope provider for Aliyun Bailian Qwen3-TTS realtime WebSocket synthesis and Sambert WebSocket TTS synthesis.
- PCM streaming playback through `AVAudioEngine`.
- Settings window for API key, model, voice, speed, style instruction, output format, shortcut, and permission status.
- Speed control supports `0.5-3.0`; provider speed is capped to its documented range and extra speed is applied in local playback.
- API keys are stored in macOS Keychain, not plaintext files.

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
open /Users/zhangzhiyu/Applications/TTSMenuBar.app
```

The packaging script always creates `.build/app/TTSMenuBar.app` first, then copies it to `/Users/zhangzhiyu/Applications/TTSMenuBar.app`.

The app needs Accessibility permission for best selected-text detection. The settings window includes a permission prompt button.

## DashScope Setup

Open Settings from the menu bar item and paste your DashScope API key. The key is saved to Keychain under service `TTSMenuBar` and account `DASHSCOPE_API_KEY`.

Selected text is sent to the currently selected cloud provider for AI-generated speech.

## Supported DashScope Audio Models

- `qwen3-tts-*-realtime`: low-latency realtime TTS path.
- `sambert-*`: text-to-speech path through DashScope `SpeechSynthesizer`.
- `paraformer-*`: speech-to-text ASR models. These are visible in Bailian audio model usage pages, but they are not used by this text-reading app.
