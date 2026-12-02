return {
	"neovim/nvim-lspconfig",
	dependencies = {
		"williamboman/mason.nvim",
		"williamboman/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",
	},
	config = function()
		local mason = require("mason")
		local mason_lspconfig = require("mason-lspconfig")
		local mason_tool_installer = require("mason-tool-installer")

		mason.setup()

		mason_lspconfig.setup({
			ensure_installed = { "html", "pyright", "lua_ls" },
		})

		vim.lsp.config("lua_ls", {
			settings = {
				Lua = {
					diagnostics = { globals = { "vim" } },
					workspace = { checkThirdParty = false },
				},
			},
		})
		-- In redo, tsrs loaded the merchant app 5x faster than tsc --lsp, in half the memory.
		vim.lsp.config("tsrs", {
			cmd = { "tsrs", "--lsp", "--stdio" },
			filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
			root_markers = { { "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock" }, ".git" },
			-- Auto-import completions from npm packages were a quarter of the list.
			settings = { ["js/ts"] = { preferences = { autoImportFileExcludePatterns = { "**/node_modules/**" } } } },
		})
		vim.lsp.enable("tsrs")

		-- MDX Language Server
		vim.lsp.config("mdx", {
			cmd = { "mdx-language-server", "--stdio" },
			filetypes = { "mdx" },
			root_markers = { "package.json", ".git" },
		})
		vim.lsp.enable("mdx")

		-- GDScript LSP (Godot's built-in LSP on port 6005)
		vim.lsp.config("gdscript", {
			cmd = vim.lsp.rpc.connect("127.0.0.1", 6005),
			root_markers = { "project.godot", ".git" },
		})
		vim.lsp.enable("gdscript")

		-- Installed by home.nix rather than mason, so it needs enabling explicitly
		vim.lsp.enable("fennel_ls")

		mason_tool_installer.setup({
			ensure_installed = { "prettierd", "stylua" },
		})
	end,
}
