#!/usr/bin/env bash
#
# Purpose:
# Reset the current macOS user's menu bar host state when third-party status
# items or even the system's right-side menu bar controls stop rendering.
#
# What this script does:
# 1. Backs up the current user's menu bar related preference files and caches.
# 2. Removes the live copies so macOS can rebuild them from scratch.
# 3. Restarts cfprefsd, ControlCenter, and SystemUIServer.
# 4. Optionally relaunches TTSMenuBar.app after the reset.
#
# Usage:
#   ./scripts/reset_menu_bar_env.sh
#   ./scripts/reset_menu_bar_env.sh --no-relaunch-app
#   ./scripts/reset_menu_bar_env.sh --app /Applications/TTSMenuBar.app
#   ./scripts/reset_menu_bar_env.sh --help
#
# Examples:
#   ./scripts/reset_menu_bar_env.sh
#     Reset the current user's menu bar environment and relaunch the default
#     TTSMenuBar app at /Users/zhangzhiyu/Applications/TTSMenuBar.app.
#
#   ./scripts/reset_menu_bar_env.sh --no-relaunch-app
#     Reset the environment but do not reopen TTSMenuBar afterward.
#
# Output:
# - Prints the backup directory path that stores the removed files.
# - Prints each restart step and whether the target app was reopened.
# - Leaves the backup untouched so the user can inspect or restore it manually.

set -euo pipefail

DEFAULT_APP="/Users/zhangzhiyu/Applications/TTSMenuBar.app"
RELAUNCH_APP=1
APP_PATH="$DEFAULT_APP"

usage() {
  sed -n '2,28p' "$0"
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-relaunch-app)
      RELAUNCH_APP=0
      shift
      ;;
    --app)
      APP_PATH="${2:-}"
      if [[ -z "$APP_PATH" ]]; then
        echo "--app requires a path." >&2
        exit 2
      fi
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

timestamp="$(date +%Y%m%d-%H%M%S)"
backup_dir="$HOME/Library/Preferences/menu-bar-reset-backup-$timestamp"
mkdir -p "$backup_dir"

move_if_exists() {
  local path="$1"
  if [[ -e "$path" ]]; then
    mv "$path" "$backup_dir"/
  fi
}

move_glob_if_exists() {
  local pattern="$1"
  shopt -s nullglob
  local matches=($pattern)
  shopt -u nullglob

  if [[ ${#matches[@]} -eq 0 ]]; then
    return 0
  fi

  local match
  for match in "${matches[@]}"; do
    mv "$match" "$backup_dir"/
  done
}

echo "Backing up menu bar state into:"
echo "  $backup_dir"

move_if_exists "$HOME/Library/Preferences/com.apple.controlcenter.plist"
move_if_exists "$HOME/Library/Preferences/com.apple.systemuiserver.plist"
move_if_exists "$HOME/Library/Application Support/com.apple.controlcenter"
move_if_exists "$HOME/Library/Group Containers/group.com.apple.controlcenter"

move_glob_if_exists "$HOME/Library/Preferences/ByHost/com.apple.controlcenter*.plist"

echo "Stopping menu bar related processes..."
killall cfprefsd 2>/dev/null || true
killall ControlCenter 2>/dev/null || true
killall SystemUIServer 2>/dev/null || true

sleep 4

echo "Menu bar host processes will be relaunched by macOS."

if [[ "$RELAUNCH_APP" -eq 1 ]]; then
  if [[ -d "$APP_PATH" ]]; then
    echo "Relaunching app:"
    echo "  $APP_PATH"
    open "$APP_PATH" || true
  else
    echo "App relaunch skipped because the app path does not exist:"
    echo "  $APP_PATH"
  fi
else
  echo "App relaunch skipped by request."
fi

echo "Done."
