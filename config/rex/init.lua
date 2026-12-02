-- Rex keybindings mirroring config/herdr/config.toml.
-- Prefix is ctrl+a, written as a key sequence: "ctrl+a>c" means ctrl+a, then c.
-- Apply changes with `rex config reload`; inspect with `rex keymap`.

local P = "ctrl+a>"

local function bind(key, action, args)
	rex.bind(P .. key, action, args)
end

-- Write raw bytes to the focused terminal. Unlike pane.send_key, this skips
-- Rex's own bindings, so a key that Rex binds (ctrl+a, ctrl+l) reaches the
-- program instead of re-triggering the binding.
rex.action({
	name = "send_bytes",
	title = "Send Bytes to Terminal",
	description = "Write the given bytes to the focused terminal, bypassing Rex key bindings.",
	run = function(_, args)
		local _, err = rex.block.call("com.superlogical.terminal", "write", { data = args.data })
		if err ~= nil then
			error(err, 0)
		end
	end,
})

-- Press the prefix twice to send a literal ctrl+a (start of line in the shell).
bind("ctrl+a", "send_bytes", { data = "\1" })

-- Config
bind("r", "client.config.reload")

-- Resize mode (herdr: prefix+shift+r). Escape or enter leaves it.
rex.mode("resize", { exclusive = true })
bind("shift+r", "client.mode.enter", { name = "resize" })
for key, direction in pairs({
	h = "left",
	j = "down",
	k = "up",
	l = "right",
	left = "left",
	down = "down",
	up = "up",
	right = "right",
}) do
	rex.bind("resize/" .. key, "pane.resize", { direction = direction })
end
rex.bind("resize/enter", "client.mode.exit")

-- Sessions (herdr workspaces)
bind("w", "session.switch")
bind("s", "pane.go_to") -- Go to Anything
bind("shift+n", "session.new")
bind("shift+w", "session.rename")
bind("shift+d", "session.close")
bind("alt+p", "session.previous")
bind("alt+n", "session.next")

rex.action({
	name = "session_goto",
	title = "Go to Session by Number",
	description = "Select the Nth session in server order.",
	run = function(_, args)
		local index = tonumber(args.index)
		local result, err = rex.call("session.list")
		if err ~= nil then
			error(err, 0)
		end
		local session = index and result.sessions[index]
		if session == nil then
			error("no session " .. tostring(args.index), 0)
		end
		rex.client.queue("session.select", { session_id = session.session_id })
	end,
})
for i = 1, 9 do
	bind("shift+" .. i, "session_goto", { index = i })
end

-- Open a session in a zoxide directory (herdr: goto). Lists zoxide's folders
-- in the command palette with rex.ui.pick each time it runs, so new folders
-- show up without a reload. After the folder it asks what the session is for:
-- the session is labelled "<folder>: <label>", or just "<folder>" if left
-- blank, and an existing session with that label is reused. Escape at either
-- question cancels. `rex do zoxide_open path=DIR [label=TEXT]` skips both.
do
	local home = os.getenv("HOME")
	-- The Rex server's PATH has no zoxide. Call mise's install directly: the
	-- shim (mise/shims/zoxide) also works but adds ~0.4s per call, paid on
	-- every reload and every pick. `latest` follows mise upgrades.
	local zoxide_bin = home .. "/.local/share/mise/installs/zoxide/latest/zoxide"

	local function zoxide(args)
		return rex.exec({ zoxide_bin, (table.unpack or unpack)(args) })
	end

	local function tilde(dir)
		if dir == home or dir:sub(1, #home + 1) == home .. "/" then
			return "~" .. dir:sub(#home + 1)
		end
		return dir
	end

	local function open_dir(dir, suffix)
		zoxide({ "add", dir })
		local label = dir:match("([^/]+)/*$") or dir
		suffix = (suffix or ""):match("^%s*(.-)%s*$")
		if suffix ~= "" then
			label = label .. ": " .. suffix
		end
		local list, err = rex.call("session.list")
		if err ~= nil then
			error(err, 0)
		end
		local session_id
		for _, session in ipairs(list.sessions) do
			if session.label == label then
				session_id = session.session_id
				break
			end
		end
		if session_id == nil then
			local created, create_err = rex.call("session.create", {
				label = label,
				initial_windows = {
					{
						layout = rex.layout.block({
							flavor = "com.superlogical.terminal.shell",
							options = { cwd = dir },
						}),
					},
				},
			})
			if create_err ~= nil then
				error(create_err, 0)
			end
			session_id = created.session_id
		end
		rex.client.queue("session.select", { session_id = session_id })
	end

	local function pick_dir()
		local listed = zoxide({ "query", "--list" })
		if listed == nil or not listed.ok then
			error("zoxide query failed: " .. (listed and listed.stderr or zoxide_bin), 0)
		end
		local items = {}
		for dir in listed.stdout:gmatch("[^\n]+") do
			-- rex.ui.pick shows at most 2,000 items; zoxide lists best matches first.
			if #items == 2000 then
				break
			end
			items[#items + 1] = { id = dir, title = tilde(dir), icon = "folder" }
		end
		local dir, why, detail = rex.ui.pick({
			title = "Open session",
			placeholder = "Filter zoxide directories",
			items = items,
		})
		if dir == nil and why ~= "cancelled" then
			rex.log("warn", "zoxide_open: " .. why .. " " .. (detail or ""))
		end
		return dir
	end

	local function ask_label(dir)
		local suffix, why, detail = rex.ui.input({
			-- The title is a chip before the field, so "dotfiles" + "debug" reads
			-- like the label it makes. Keep both short; the placeholder truncates.
			title = dir:match("([^/]+)/*$") or dir,
			placeholder = "Label (optional)",
			confirm = "Open Session",
		})
		if suffix == nil and why ~= "cancelled" then
			rex.log("warn", "zoxide_open: " .. why .. " " .. (detail or ""))
		end
		return suffix
	end

	rex.action({
		name = "zoxide_open",
		title = "Open Session for Directory…",
		description = "Pick a zoxide directory and switch to its session, creating it if needed.",
		args = { path = "string?", label = "string?" },
		run = function(_, args)
			if args.path ~= nil then
				open_dir(args.path, args.label)
				return
			end
			local dir = pick_dir()
			if dir == nil then
				return
			end
			local suffix = ask_label(dir)
			if suffix ~= nil then
				open_dir(dir, suffix)
			end
		end,
	})
	bind("shift+s", "zoxide_open")
end

-- Tabs
bind("c", "client.tab.new")
bind("p", "client.tab.previous")
bind("n", "client.tab.next")
bind("q", "client.tab.close")
-- herdr also had prefix+& for close tab; it collides with prefix+shift+7 above.

-- Panes
bind(",", "pane.move.up")
bind(".", "pane.move.down")
bind("shift+,", "pane.move.left") -- <
bind("shift+.", "pane.move.right") -- >
bind("shift+\\", "pane.split.right") -- |
bind("-", "pane.split.down")
bind("x", "pane.close")
bind("z", "pane.zoom")
-- Clear screen: ctrl+l itself navigates (vim-rex-navigator), so send ^L raw.
bind("l", "send_bytes", { data = "\f" })

-- Search
bind("/", "client.find.open")

-- Copy mode (tmux: prefix+[). Rex's copy mode brings its own vim-style keys:
-- h/j/k/l and friends to move, v/V/ctrl+v to select, y or enter to copy.
bind("[", "pane.copy_mode.enter")

-- Scrollback in Neovim ("e" for edit). Captures the focused pane's screen and
-- scrollback, opens it read-only in a split to the right, and deletes the
-- temp file when Neovim exits.
rex.action({
	name = "scrollback_edit",
	title = "Open Scrollback in Neovim",
	description = "Open the focused pane's scrollback read-only in Neovim.",
	run = function()
		local result, err = rex.block.call("com.superlogical.terminal", "format", { trim = true, unwrap = true })
		if err ~= nil then
			error(err, 0)
		end

		local path = os.tmpname()
		local file = assert(io.open(path, "w"))
		file:write(result.content)
		file:close()

		local _, split_err = rex.session.new_split({
			direction = "horizontal",
			side = "after",
			focus = true,
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell",
				options = {
					command = { "sh", "-c", 'nvim -R +"normal! G" "$1"; rm -f "$1"', "rex-scrollback", path },
				},
			}),
		})
		if split_err ~= nil then
			os.remove(path)
			error(split_err, 0)
		end
	end,
})
bind("e", "scrollback_edit")

-- System updates: bin/update-all opens an Updates tab with one pane per job.
-- Commands started by an action inherit the server's bare launchd PATH and no
-- REX_SESSION, so zsh -c reads .zshenv for the user's PATH (jq), the server's
-- own directory supplies rex, and the session comes from ctx.
local rex_bin_dir = os.getenv("HOME")
	.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"
rex.action({
	name = "update_all",
	title = "Update Everything",
	description = "Open an Updates tab running brew, mise, antidote, pi and the other updates, one pane each.",
	keywords = "upgrade brew mise system",
	run = function(ctx)
		if ctx.session_id == nil then
			error("update_all needs a session", 0)
		end
		local r, err = rex.exec(
			{ "/bin/zsh", "-c", 'PATH="$1:$PATH" exec "$HOME/bin/update-all"', "update_all", rex_bin_dir },
			{ env = { REX_SESSION = ctx.session_id }, timeout = 20 }
		)
		if r == nil then
			error(err, 0)
		end
		if not r.ok then
			error(r.stderr ~= "" and r.stderr or ("update-all exited " .. r.code), 0)
		end
	end,
})

-- Direct shortcuts
rex.bind("cmd+k", "client.palette.toggle")

-- ctrl+h/j/k/l: seamless navigation between Neovim splits and Rex panes.
-- Paired with config/nvim/lua/rex_navigator.lua. Neovim gets the key when
-- it is in the foreground; otherwise Rex moves pane focus.
do
	local vim_names = { vim = true, nvim = true, view = true, vimdiff = true }

	local function in_vim()
		local ok, proc = pcall(rex.block.call, "com.superlogical.terminal", "process")
		local fg = ok and proc and proc.foreground
		return fg ~= nil and (vim_names[fg.name] or vim_names[fg.argv0]) == true
	end

	for key, direction in pairs({
		["ctrl+h"] = "left",
		["ctrl+j"] = "down",
		["ctrl+k"] = "up",
		["ctrl+l"] = "right",
	}) do
		rex.bind(key, function(ctx)
			if in_vim() then
				return false
			end
			rex.call("session.focus_direction", { session_id = ctx.session_id, direction = direction })
			return true
		end)
	end
end

-- Program Resume (OSC 7577): reopen bare `nvim` in its saved cwd after a
-- restart. auto-session restores buffers; config/nvim/lua/autocmds.lua reports.
rex.set("resume.trust.nvim", { command = { "nvim" } })
-- Bare `jjui`, reported by the bin/override/jjui wrapper.
rex.set("resume.trust.jjui", { command = { "jjui" } })

-- >>> rex-agent-resume
-- Starts the rex-agent-resume watcher whenever the server loads this file.
pcall(dofile, os.getenv("HOME") .. "/.local/share/rex-agent-resume/plugin.lua")
-- <<< rex-agent-resume

require("plannotator.annotate").setup({})

-- rex-grapple: viewport hints, 2-char leap, and fzf fuzzy extraction.
pcall(function()
	dofile(os.getenv("HOME") .. "/dev/rex-grapple/lua/rex-grapple/init.lua").setup({
		keys = {
			hints = "ctrl+a>space",
			leap = "ctrl+a>f",
			extract = "ctrl+a>tab",
		},
	})
end)
