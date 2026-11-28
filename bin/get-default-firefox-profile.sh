#!/usr/bin/env bash
set -euo pipefail

if [[ "$OSTYPE" == "darwin"* ]]; then
  FIREFOX_DIR="$HOME/Library/Application Support/Firefox"
elif [[ -f "$HOME/.config/mozilla/firefox/profiles.ini" ]]; then
  FIREFOX_DIR="$HOME/.config/mozilla/firefox"
elif [[ -f "$HOME/.mozilla/firefox/profiles.ini" ]]; then
  FIREFOX_DIR="$HOME/.mozilla/firefox"
else
  exit 0
fi

[[ -f "$FIREFOX_DIR/profiles.ini" ]] || exit 0

profile="$(awk -F= '
  /^\[Install/ { in_install = 1; next }
  /^\[/ { in_install = 0; next }
  in_install && $1 == "Default" { val = $2 }
  END { if (val != "") print val }
' "$FIREFOX_DIR/profiles.ini")"

[[ -n "$profile" ]] && printf '%s\n' "$FIREFOX_DIR/$profile"
