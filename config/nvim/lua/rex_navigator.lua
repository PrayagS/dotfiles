-- Seamless <C-h/j/k/l> navigation between Neovim splits and Rex panes.
-- Paired with the ctrl+h/j/k/l bindings in config/rex/init.lua.
if vim.g.loaded_rex_navigator or not vim.env.REX_BLOCK or vim.env.REX_BLOCK == "" then
	return
end
vim.g.loaded_rex_navigator = true

local function rex_bin()
	if vim.env.REX_BIN_DIR and vim.env.REX_BIN_DIR ~= "" then
		return vim.env.REX_BIN_DIR .. "/rex"
	end
	return "rex"
end

local function navigate(wincmd, direction)
	local win = vim.api.nvim_get_current_win()
	vim.cmd("wincmd " .. wincmd)
	if vim.api.nvim_get_current_win() == win then
		vim.system({ rex_bin(), "focus", direction })
	end
end

-- Mapped on VimEnter so these win over other plugins' defaults.
local function map()
	for lhs, nav in pairs({
		["<C-h>"] = { "h", "left" },
		["<C-j>"] = { "j", "down" },
		["<C-k>"] = { "k", "up" },
		["<C-l>"] = { "l", "right" },
	}) do
		vim.keymap.set("n", lhs, function()
			navigate(nav[1], nav[2])
		end, { silent = true, desc = "Navigate " .. nav[2] .. " (Neovim/Rex)" })
	end
end

if vim.v.vim_did_enter == 1 then
	map()
else
	vim.api.nvim_create_autocmd("VimEnter", { once = true, callback = map })
end
