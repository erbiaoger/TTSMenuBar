# App

Contains the macOS process entry point, `NSApplicationDelegate`, status bar menu, fixed profile shortcut callback wiring, and the top-level speech orchestration.

- `main.swift`: starts `NSApplication`.
- `AppDelegate.swift`: owns app services, profile menu items, settings window, and the selected-text-to-speech workflow.
