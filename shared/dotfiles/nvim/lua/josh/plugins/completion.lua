return {
	-- Installed by home.nix, which ships its compiled fuzzy matcher.
	dir = vim.fn.stdpath("data") .. "/nix/blink.cmp",
	name = "blink.cmp",
	-- Not lazy: it registers its capabilities with every language server, which
	-- start when a file opens, before the first InsertEnter.
	lazy = false,
	opts = {
		keymap = { preset = "default" },
		sources = {
			default = { "lsp", "path", "buffer" },
			providers = {
				lsp = {
					-- A one-letter prefix matches most of a big program's exports: 23k items
					-- (12.6 MB) for "a" in redo's merchant/server, a half-second freeze to decode.
					enabled = function()
						local before = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2])
						local word = before:match("[%w_]*$")
						return #word >= 3 or before:sub(-#word - 1, -#word - 1) == "."
					end,
				},
			},
		},
		fuzzy = { implementation = "rust" },
	},
}
