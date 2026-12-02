return {
	{
		"Olical/conjure",
		ft = { "clojure", "python", "fennel", "scheme", "racket" },
		lazy = true,
		init = function()
			-- Disable Conjure's K mapping so LSP hover works
			vim.g["conjure#mapping#doc_word"] = false

			-- Don't auto-start REPLs on buffer load; Conjure's scheduled start
			-- crashes if the buffer is no longer current. Start with ;cs instead
			vim.g["conjure#client_on_load"] = false

			-- Set configuration options here
			vim.g["conjure#filetype#fennel"] = "conjure.client.fennel.stdio"
			-- MIT Scheme is the default

			-- Auto-start nREPL for Clojure
			vim.g["conjure#client#clojure#nrepl#connection#auto_repl#enabled"] = true
			vim.g["conjure#client#clojure#nrepl#connection#auto_repl#cmd"] = "clj -Sdeps '{:deps {nrepl/nrepl {:mvn/version \"1.0.0\"} cider/cider-nrepl {:mvn/version \"0.42.1\"}}}' -M -m nrepl.cmdline --middleware '[\"cider.nrepl/cider-middleware\"]' --interactive"
		end,
	},
}
