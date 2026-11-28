# Let the ricing begin!

Welcome to my dotfiles! Huge credits to folks over at [r/unixporn](https://www.reddit.com/r/unixporn/). Not quite an original rice but bits and pieces joined together from different places.

## Overview

### Inside the terminal
- Terminal emulator - [Wezterm](https://wezfurlong.org/wezterm/). Also serves as a
multiplexer when needed.
- Shell - [zsh](http://zsh.sourceforge.net/). [zinit](https://github.com/zdharma-continuum/zinit) for configuration management. More on zinit [here](./TODO.md#the-state-of-zinit).
- Shell prompt - [powerlevel10k](https://github.com/romkatv/powerlevel10k). A faster drop-in replacement of powerlevel9k.

### Desktop environment
- Linux
  - WM - [i3-gaps](https://github.com/Airblader/i3). Fork of i3 (a tiling window manager) enabling gaps between windows
  - Status Bar - [polybar](https://github.com/polybar/polybar). Easily configurable status bar.
  - Launcher - [rofi](https://github.com/davatorium/rofi). For those who find dmenu ancient.
  - Others - [dunst](https://dunst-project.org/) for notifications, [sxhkd](https://github.com/baskerville/sxhkd) for keyboard hotkeys and [compton](https://github.com/tryone144/compton) (tryone's fork) for transparency effects.
- MacOS
  - WM - [yabai](https://github.com/koekeishiya/yabai). Most feature complete WM on MacOS by far.
  - Hotkey management - [skhd](https://github.com/koekeishiya/skhd).

## Dotfiles showcase (must watch)
- https://youtu.be/ZZ5LpwO-An4
- https://youtu.be/dQw4w9WgXcQ
- https://youtu.be/tDacjrSCeq4

## Installation

This repository uses [mise](https://mise.jdx.dev/) for bootstrapping your development environment.

```sh
# Ensure mise is installed
curl https://mise.jdx.dev/install.sh | sh

# Bootstrap the environment
mise bootstrap
```

### Local app settings

Bootstrap fills missing keys from `config/` in the Antigravity CLI and Codex
CLI settings. It leaves existing values, arrays, credentials, and machine-local
state alone. Changes to these merged files aren't copied back to the repo.

Zsh-patina, Claude Code, and both OpenCode settings files are symlinked. Mise
refuses to replace existing regular files with links unless forced, so back up
and review those files before switching.

Pi's user profile is managed in [pi-config](https://github.com/PrayagS/pi-config).
Run `mise -C ~/dev/pi-config bootstrap` to set it up after installing Pi.

The `macos` module fills missing keys in `~/.config/linearmouse/linearmouse.json`,
the file LinearMouse uses unless one already exists under `~/Library/Application
Support/linearmouse/`. Bootstrap leaves existing device rules intact. The repo
uses vendor and product identifiers, not hardware serial numbers.

### Watch global skills

`skills` CLI owns its live lockfile (`~/.local/state/skills/.skill-lock.json`).
Portable remote skills are tracked declaratively in `config/skills/skills.json`
without symlinking the lockfile or capturing `updatedAt`/hash churn.

Start a report-only watcher:

```sh
mise -E skills-watch run skills:watch
```

The first run records a local baseline without inferring deletions. Later runs
report skill additions, removals, and source changes; run `mise run skills:capture`
to write them to `config/skills/skills.json` (or `mise run skills:reset-baseline`
if the manifest was edited independently).

To capture changes automatically via an opt-in login service (updating the
working copy only, never committing or pushing):

```sh
mise -E skills-watch bootstrap --only tools,services
```

Its log is under `${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/skills-watch.log`.
