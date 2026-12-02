return {
	"neovim/nvim-lspconfig",
	dependencies = {
		"williamboman/mason.nvim",
		"williamboman/mason-lspconfig.nvim",
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		"hrsh7th/cmp-nvim-lsp",
	},
	config = function()
		local mason = require("mason")
		local mason_lspconfig = require("mason-lspconfig")
		local mason_tool_installer = require("mason-tool-installer")

		mason.setup()

		local capabilities = require("cmp_nvim_lsp").default_capabilities()

		mason_lspconfig.setup({
			ensure_installed = { "html", "emmet_ls", "pyright", "lua_ls" },
		})

		-- Modern approach: use vim.lsp.config instead of lspconfig.server.setup()
		vim.lsp.config("html", { capabilities = capabilities })
		vim.lsp.config("emmet_ls", { capabilities = capabilities })
		vim.lsp.config("pyright", { capabilities = capabilities })
		vim.lsp.config("lua_ls", {
			capabilities = capabilities,
			settings = {
				Lua = {
					diagnostics = { globals = { "vim" } },
					workspace = { checkThirdParty = false },
				},
			},
		})
		-- In redo, tsrs loaded the merchant app 5x faster than tsc --lsp, in half the memory.
		vim.lsp.config("tsrs", {
			capabilities = capabilities,
			cmd = { "tsrs", "--lsp", "--stdio" },
			filetypes = { "javascript", "javascriptreact", "typescript", "typescriptreact" },
			root_markers = { { "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "bun.lockb", "bun.lock" }, ".git" },
		})
		vim.lsp.enable("tsrs")

		-- MDX Language Server
		vim.lsp.config("mdx", {
			capabilities = capabilities,
			cmd = { "mdx-language-server", "--stdio" },
			filetypes = { "mdx" },
			root_markers = { "package.json", ".git" },
		})
		vim.lsp.enable("mdx")

		-- GDScript LSP (Godot's built-in LSP on port 6005)
		vim.lsp.config("gdscript", {
			capabilities = capabilities,
			cmd = vim.lsp.rpc.connect("127.0.0.1", 6005),
			root_markers = { "project.godot", ".git" },
		})
		vim.lsp.enable("gdscript")

		-- Installed by home.nix rather than mason, so it needs enabling explicitly
		vim.lsp.config("fennel_ls", { capabilities = capabilities })
		vim.lsp.enable("fennel_ls")

		mason_tool_installer.setup({
			ensure_installed = { "prettierd", "stylua", "eslint_d" },
		})
	end,
}
