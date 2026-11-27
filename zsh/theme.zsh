# Follow the terminal's light/dark theme for LS_COLORS (vivid; also used by
# completion list-colors and eza) and fzf colours (also used by fzf-tab).
#
# Each prompt sends an OSC 11 background-colour query. The reply arrives as
# keyboard input and is handled by the _term_theme_osc11 widget, so nothing
# blocks. While at the prompt, mode 2031 makes the terminal announce theme
# switches (CSI ? 997 ; Ps n), which trigger a fresh query. The 997 value is
# not trusted: Ghostty reports "light" when its theme isn't a light:/dark:
# pair (ghostty-org/ghostty#13604), so the background colour decides.
# Terminals that answer neither query keep the dark default.

typeset -g _term_theme=
typeset -g _term_theme_fzf_base=$FZF_DEFAULT_OPTS
typeset -gA _term_theme_ls_colors
typeset -gA _term_theme_vivid=(
	dark gruvbox-dark-soft
	light gruvbox-light-soft
)
# Each starts with a base scheme, which resets colours inherited from a parent shell.
typeset -gA _term_theme_fzf=(
	dark '
    --color=dark
    --color=bg:#1b1b1b
    --color=preview-bg:#1b1b1b
    --color=hl+:#fb4934
    --color=gutter:#1b1b1b
    --color=pointer:#f9f5d7,marker:#f9f5d7
    --color=info:#ebdbb2,spinner:#f9f5d7
    --color=query:#ebdbb2,prompt:#ebdbb2
    --color=border:#ebdbb2
'
	light '
    --color=light
    --color=bg:#f9f5d7
    --color=preview-bg:#f9f5d7
    --color=hl+:#9d0006
    --color=gutter:#f9f5d7
    --color=pointer:#1d2021,marker:#1d2021
    --color=info:#3c3836,spinner:#1d2021
    --color=query:#3c3836,prompt:#3c3836
    --color=border:#3c3836
'
)

_term_theme_apply() {
	local theme=$1
	[[ $theme == $_term_theme ]] && return
	_term_theme=$theme
	if [[ -z ${_term_theme_ls_colors[$theme]} ]]; then
		# Call the binary directly: the mise shim costs ~400ms per exec
		_term_theme_ls_colors[$theme]="$(~/.local/share/mise/installs/cargo-https-github-com-sharkdp-vivid/latest/bin/vivid generate ${_term_theme_vivid[$theme]})"
	fi
	export LS_COLORS=${_term_theme_ls_colors[$theme]}
	zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
	export FZF_DEFAULT_OPTS="$_term_theme_fzf_base${_term_theme_fzf[$theme]}"
}

# Bound to the start of an OSC 11 reply: ESC ] 11 ; rgb:RRRR/GGGG/BBBB (BEL | ESC \)
_term_theme_osc11() {
	setopt localoptions extendedglob
	local reply ch
	while read -rk1 -t 0.1 ch; do
		[[ $ch == $'\a' ]] && break
		reply+=$ch
		[[ $reply == *$'\e\\' ]] && break
		(( $#reply > 64 )) && return
	done
	[[ $reply == rgb(|a):(#b)([[:xdigit:]]##)/([[:xdigit:]]##)/([[:xdigit:]]##)* ]] || return
	local -F lum
	local -a weights=(0.2126 0.7152 0.0722)
	local i
	for i in 1 2 3; do
		(( lum += weights[i] * (16#$match[i]) / (16 ** $#match[i] - 1.0) ))
	done
	if (( lum > 0.5 )); then
		_term_theme_apply light
	else
		_term_theme_apply dark
	fi
}

_term_theme_query() {
	printf '\e]11;?\a'
}

_term_theme_line_init() {
	# A reply landing behind typeahead could reach the next command's stdin.
	(( PENDING || KEYS_QUEUED_COUNT )) && return
	printf '\e[?2031h'
	_term_theme_query
}

# Running programs must not receive unsolicited 997 reports.
_term_theme_preexec() {
	printf '\e[?2031l'
}

_term_theme_apply dark

if [[ -o interactive && $TERM != dumb ]]; then
	zle -N _term_theme_osc11
	zle -N _term_theme_query
	() {
		local keymap
		for keymap in viins vicmd emacs; do
			bindkey -M $keymap $'\e]11;' _term_theme_osc11
			bindkey -M $keymap $'\e[?997;1n' _term_theme_query
			bindkey -M $keymap $'\e[?997;2n' _term_theme_query
		done
	}
	autoload -Uz add-zle-hook-widget add-zsh-hook
	add-zle-hook-widget line-init _term_theme_line_init
	add-zsh-hook preexec _term_theme_preexec
fi
