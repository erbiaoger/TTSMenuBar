# scripts

Build helper scripts.

- `generate_app_icon.swift`: generates the source PNG used to build the app icon. The drawing is deterministic and can be regenerated during packaging.
- `set_app_file_icon.swift`: applies the generated image as a custom Finder icon on the `.app` bundle itself, which helps Finder and Launchpad show the icon even when bundle icon caches are stale.
- `package_app.sh`: builds the SwiftPM executable, creates `.build/app/TTSMenuBar.app` with an `Info.plist`, then installs it to `/Users/zhangzhiyu/Applications/TTSMenuBar.app`.
- `reset_menu_bar_env.sh`: backs up and resets the current user's `ControlCenter` / `SystemUIServer` menu bar state, clears related caches, restarts menu bar host processes, and optionally relaunches `TTSMenuBar.app`.
