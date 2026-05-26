# Services

System integrations and app services.

- `AppSettings.swift`: persisted user settings.
- `KeychainStore.swift`: secure API key storage.
- `TTSCredentialStore.swift`: provider-scoped credential JSON storage in Keychain, with migration support for the original DashScope API key account.
- `GlobalHotKey.swift`: Carbon global shortcut registration.
- `TextSelectionService.swift`: Accessibility selected-text reading and clipboard fallback.
- `TextChunker.swift`: paragraph and sentence based long text splitting.
- `SpeechCoordinator.swift`: coordinates chunking, provider streaming, playback, and cancellation.
