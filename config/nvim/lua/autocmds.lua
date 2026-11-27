vim.api.nvim_create_autocmd({ "BufWritePre" }, {
	group = vim.api.nvim_create_augroup("clean_whitespace", { clear = true }),
	callback = function()
		-- delete trailing whitespace
		-- vim.cmd([[:keepjumps keeppatterns %s/\s\+$//e]])
		-- Guarded so this file also works when plugins are disabled (debugging)
		if rawget(_G, "MiniTrailspace") then
			MiniTrailspace.trim()
			-- delete trailing empty lined
			MiniTrailspace.trim_last_lines()
		end
		-- vim.cmd([[:keepjumps keeppatterns silent! 0;/^\%(\n*.\)\@!/,$d_]])
	end,
})

vim.api.nvim_create_autocmd({ "CmdWinEnter" }, {
	group = vim.api.nvim_create_augroup("remap_enter_to_default_in_cmdline_window", { clear = true }),
	pattern = "*",
	callback = function()
		vim.keymap.set("n", "<CR>", "<CR>", {
			buffer = true,
		})
	end,
})

vim.api.nvim_create_autocmd({ "CmdLineEnter" }, {
	group = vim.api.nvim_create_augroup("emulate_arrow_keys_in_search", { clear = true }),
	pattern = "*",
	callback = function()
		vim.keymap.set("c", "<C-j>", "<Down>", {
			buffer = true,
		})
		vim.keymap.set("c", "<C-k>", "<Up>", {
			buffer = true,
		})
	end,
})

-- Program Resume (OSC 7577): tell Rex to reopen bare `nvim` in this cwd after
-- a restart; auto-session restores the buffers and layout for that directory.
-- Spec: https://www.superlogical.com/rex/docs/build/program-resume
do
	local token = vim.env.OSC7577_TOKEN
	-- Children (:terminal, jobs) must not be able to replace our record.
	vim.env.OSC7577_TOKEN = nil

	if token and vim.api.nvim_ui_send then
		local uv = vim.uv or vim.loop
		local last_time, last_key, deferred = 0, nil, false

		-- Since 0.12 the TUI is the parent of the embedded server, so the pty
		-- owner is our ppid. Returns nil once the TUI has detached (terminal
		-- closed), so VimLeavePre then keeps the record instead of clearing it.
		local function owner_pid()
			local tuis = vim.tbl_filter(function(ui)
				return ui.stdout_tty
			end, vim.api.nvim_list_uis())
			if #tuis ~= 1 or not tuis[1].chan or tuis[1].chan == 0 then
				return nil
			end
			local ok, info = pcall(vim.api.nvim_get_chan_info, tuis[1].chan)
			if not ok or info.stream ~= "stdio" then
				return nil
			end
			return uv.os_getppid()
		end

		local function send(body)
			local mac = vim.fn.sha256(body .. ":" .. token)
			vim.api.nvim_ui_send("\27]7577;" .. body .. ":mac=" .. mac .. "\27\\")
		end

		local function report(force)
			local pid = owner_pid()
			if not pid then
				return
			end
			local cwd = vim.fn.getcwd(-1, -1)
			local key = pid .. "\0" .. cwd
			if not force and key == last_key then
				return
			end
			-- Reports from one pid must have strictly increasing times.
			local now = os.time()
			if now <= last_time then
				if not deferred then
					deferred = true
					vim.defer_fn(function()
						deferred = false
						report(true)
					end, 1000)
				end
				return
			end
			last_time, last_key = now, key
			send(("pid=%d:time=%d:argv=%s:cwd=%s"):format(
				pid,
				now,
				vim.base64.encode("nvim"),
				vim.base64.encode(cwd)
			))
		end

		local group = vim.api.nvim_create_augroup("osc7577_resume", { clear = true })
		vim.api.nvim_create_autocmd({ "VimEnter", "UIEnter", "DirChanged" }, {
			group = group,
			callback = function()
				report(false)
			end,
		})
		vim.api.nvim_create_autocmd("VimResume", {
			group = group,
			callback = function()
				report(true)
			end,
		})
		-- Deliberate quit: drop the record so a restart doesn't reopen nvim.
		vim.api.nvim_create_autocmd("VimLeavePre", {
			group = group,
			callback = function()
				local pid, now = owner_pid(), os.time()
				if vim.v.dying == 0 and pid and now > last_time then
					send(("pid=%d:time=%d:clear=1"):format(pid, now))
				end
			end,
		})
	end
end
