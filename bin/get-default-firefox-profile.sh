#!/bin/bash

# Detect OS and set the profile directory
if [[ "$OSTYPE" == "darwin"* ]]; then
    FIREFOX_DIR="$HOME/Library/Application Support/Firefox"
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
    FIREFOX_DIR="$HOME/.config/mozilla/firefox"
else
    echo "Unsupported OS" >&2
    exit 1
fi

rg --no-line-number 'Default=Profiles' "$FIREFOX_DIR/profiles.ini" | \
    cut -d'/' -f2
