CHANGE_ID="$1"

BOOKMARK=$(jj log --no-graph -T "self.bookmarks()" -r "$CHANGE_ID" | choose 0)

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

gh pr create --fill-verbose --head "${BOOKMARK}" | clip_copy
