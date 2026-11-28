CHANGE_ID="$1"

clip_copy() {
  if command -v pbcopy >/dev/null 2>&1; then
    pbcopy
  elif command -v wl-copy >/dev/null 2>&1; then
    wl-copy
  elif command -v xclip >/dev/null 2>&1; then
    xclip -selection clipboard
  else
    cat >/dev/null
  fi
}

jj log --no-graph -T "self.bookmarks()" -r "$CHANGE_ID" | clip_copy
