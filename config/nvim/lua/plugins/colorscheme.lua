return {
	{
		"sainnhe/gruvbox-material",
		lazy = false,
		priority = 1000,
		init = function()
			vim.g.gruvbox_material_background = "hard"
			vim.g.gruvbox_material_enable_bold = 1
			vim.g.gruvbox_material_transparent_background = 1
			vim.g.gruvbox_material_ui_contrast = "high"
			vim.g.gruvbox_material_diagnostic_virtual_text = "highlighted"
			vim.g.gruvbox_material_current_word = "high contrast background"

			--  Override highlight groups
			vim.api.nvim_create_autocmd("ColorScheme", {
				group = vim.api.nvim_create_augroup("custom_highlights_gruvboxmaterial", {}),
				pattern = "gruvbox-material",
				callback = function()
					local config = vim.fn["gruvbox_material#get_configuration"]()
					local palette = vim.fn["gruvbox_material#get_palette"](
						config.background,
						config.foreground,
						config.colors_override
					)
					local set_hl = vim.fn["gruvbox_material#highlight"]

					set_hl("IblScope", palette.green, palette.none)
					set_hl("SnacksIndentScope", palette.yellow, palette.none)
					set_hl("ColorfulWinSep", palette.yellow, palette.none)
					vim.api.nvim_set_hl(0, "LeapBackdrop", { link = "Comment" })
					vim.api.nvim_set_hl(0, "LeapMatch", { link = "TSNote" })
					vim.api.nvim_set_hl(0, "LeapLabelPrimary", { link = "TSNote" })
					vim.api.nvim_set_hl(0, "BlinkCmpGhostText", { link = "Grey" })
					vim.api.nvim_set_hl(0, "MiniCursorWord", { link = "CurrentWord" })
					vim.api.nvim_set_hl(0, "MiniCursorWordCurrent", { underline = true })
				end,
			})

			vim.cmd.colorscheme("gruvbox-material")
		end,
	},
}
