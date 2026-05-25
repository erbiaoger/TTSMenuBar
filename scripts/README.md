# scripts

Build helper scripts.

- `package_app.sh`: builds the SwiftPM executable, creates `.build/app/TTSMenuBar.app` with an `Info.plist`, then installs it to `/Users/zhangzhiyu/Applications/TTSMenuBar.app`.
- `reset_menu_bar_env.sh`: backs up and resets the current user's `ControlCenter` / `SystemUIServer` menu bar state, clears related caches, restarts menu bar host processes, and optionally relaunches `TTSMenuBar.app`.
