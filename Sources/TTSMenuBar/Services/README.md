# Services

System integrations and app services.

- `AppSettings.swift`: persisted two-profile TTS settings, legacy single-profile migration, and fixed profile shortcut metadata.
- `KeychainStore.swift`: secure API key storage.
- `TTSCredentialStore.swift`: provider-scoped credential JSON storage in Keychain, with migration support for the original DashScope API key account.
- `GlobalHotKey.swift`: Carbon global shortcut registration for one or more fixed hotkeys.
- `TextSelectionService.swift`: Accessibility selected-text reading and clipboard fallback.
- `TextChunker.swift`: paragraph and sentence based long text splitting.
- `SpeechCoordinator.swift`: coordinates chunking, profile-specific provider streaming, playback, and cancellation.
