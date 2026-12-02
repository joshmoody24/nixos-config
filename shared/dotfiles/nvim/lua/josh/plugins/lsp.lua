-- The servers themselves are installed by home.nix.
return {
	"neovim/nvim-lspconfig",
	config = function()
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

		-- MDX Language Server
		vim.lsp.config("mdx", {
			cmd = { "mdx-language-server", "--stdio" },
			filetypes = { "mdx" },
			root_markers = { "package.json", ".git" },
		})

		-- GDScript LSP (Godot's built-in LSP on port 6005)
		vim.lsp.config("gdscript", {
			cmd = vim.lsp.rpc.connect("127.0.0.1", 6005),
			root_markers = { "project.godot", ".git" },
		})

		vim.lsp.enable({ "tsrs", "lua_ls", "pyright", "html", "clangd", "clojure_lsp", "fennel_ls", "prolog_ls", "mdx", "gdscript" })
	end,
}
