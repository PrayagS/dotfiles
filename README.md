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

The agent settings in `config/` are portable starting points. Bootstrap copies
only missing files and leaves existing settings untouched. Credentials, account
and project state, and machine-local integrations stay local. To share a change,
review it and update the repo copy explicitly; to use an updated repo copy on an
existing machine, merge the changes into the live file. Pi also references the
separately maintained `~/dev/pi-config` checkout.

The `macos` module seeds LinearMouse at its current Application Support path.
Its device rules use vendor and product identifiers, not hardware serial numbers.
Zsh-patina uses a symlink; back up an existing file before replacing it.
