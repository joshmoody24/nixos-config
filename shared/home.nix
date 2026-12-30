{ config, pkgs, lib, inputs, ... }:

let
  # Every config file goes through this, so adding a colour to one is never a
  # thing to remember: it only replaces the role names it knows, and a file
  # without any comes out unchanged.
  themed = config.theme.apply;

  # One .md per skill, named after the skill. Claude wants each one in a
  # directory of its own as SKILL.md, so the shape is derived rather than kept.
  claudeSkills = lib.listToAttrs (map
    (file: lib.nameValuePair
      ".claude/skills/${lib.removeSuffix ".md" (baseNameOf file)}/SKILL.md"
      { source = themed file; })
    (lib.filter (lib.hasSuffix ".md")
      (lib.filesystem.listFilesRecursive ./dotfiles/agents/skills)));

  treesitterLanguages = [
    "json" "javascript" "typescript" "tsx" "yaml" "html" "css"
    "markdown" "markdown_inline" "bash" "dockerfile" "lua" "vim"
    "gitignore" "sql" "astro" "clojure" "glsl" "fennel" "scheme"
    "elixir" "heex" "python" "gdscript" "vimdoc" "query" "jsdoc" "c"
  ];
  # Highlight queries that the languages above inherit but that have no parser of their own.
  treesitterQueryOnly = [ "ecma" "jsx" "html_tags" ];

  treesitterParsers = pkgs.symlinkJoin {
    name = "nvim-treesitter-parsers";
    paths = map (lang: pkgs.vimPlugins.nvim-treesitter-parsers.${lang}) treesitterLanguages;
  };

  # lazy.nvim resets the packpath, which hides plugins home-manager installs, but it keeps the
  # config dir. Parsers and their queries go there, from one nixpkgs so their versions match.
  treesitterFiles = {
    ".config/nvim/parser".source = "${treesitterParsers}/parser";
  } // lib.listToAttrs (map
    (lang: lib.nameValuePair ".config/nvim/queries/${lang}"
      { source = "${pkgs.vimPlugins.nvim-treesitter}/runtime/queries/${lang}"; })
    (treesitterLanguages ++ treesitterQueryOnly));

  # T3 disables antigravity, opencode, and network access by default and writes
  # UI settings to these files, so we merge instead of symlinking from the store.
  seedT3Settings = pkgs.writeShellApplication {
    name = "seed-t3-settings";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      userdata="$HOME/.t3/userdata"
      mkdir -p "$userdata"

      merge_json() {
        local file="$1"
        shift
        local existing
        existing=$(jq . "$file" 2>/dev/null || echo '{}')
        jq "$@" <<<"$existing" > "$file.tmp"
        mv "$file.tmp" "$file"
      }

      # shellcheck disable=SC2016
      merge_json "$userdata/settings.json" --arg agy "${lib.getExe pkgs.antigravity-cli}" '
        .providerInstances.antigravity = (
          (.providerInstances.antigravity // {})
          | .driver = "antigravity"
          | .enabled = true
          | .config = ((.config // {}) | .binaryPath = $agy)
        )
        | .providerInstances.opencode = (
          (.providerInstances.opencode // {})
          | .driver = "opencode"
          | .enabled = true
        )
      '

      merge_json "$userdata/desktop-settings.json" '
        .serverExposureMode = "network-accessible"
      '
    '';
  };
in
{
  imports = [ ./theme.nix ];

  home.username = "josh";
  home.homeDirectory = "/home/josh";

  news.display = "silent";

  home.file = claudeSkills // treesitterFiles // {
    # Lets `home-manager switch` (no args) find the flake and pick josh@$(hostname).
    ".config/home-manager/flake.nix".text = let
      repoPath = "${config.home.homeDirectory}/code/nixos-config";
    in ''
      {
        description = "Home Manager entrypoint (managed by nixos-config)";

        inputs.nixos-config.url = "path:${repoPath}";

        outputs = { nixos-config, ... }: {
          homeConfigurations = nixos-config.homeConfigurations;
        };
      }
    '';
    ".bashrc".source = themed ./dotfiles/.bashrc;

    ".config/nvim/lua" = {
      source = ./dotfiles/nvim/lua;
      recursive = true;
    };

    ".config/nvim/after" = {
      source = ./dotfiles/nvim/after;
      recursive = true;
    };

    # Plugins with compiled parts come from nixpkgs; lazy.nvim loads them by path
    # (lua/josh/plugins/completion.lua), since it hides the packpath.
    ".local/share/nvim/nix/blink.cmp".source = pkgs.vimPlugins.blink-cmp;

    # SWI-Prolog loads packs from here at startup. This one is the Prolog language server.
    ".local/share/swi-prolog/pack/lsp_server".source = pkgs.fetchFromGitHub {
      owner = "jamesnvc";
      repo = "lsp_server";
      rev = "v3.18.2";
      hash = "sha256-hiTb9ijjIB5u7sMD78n5jf/FAmo417hZQDlmPsxY7q0=";
    };

    # lazy.nvim rewrites this on update, so it points at the checkout rather
    # than the store. A store copy would be read-only, and a committed lock
    # would never reach nvim.
    ".config/nvim/lazy-lock.json".source = config.lib.file.mkOutOfStoreSymlink
      "${config.home.homeDirectory}/code/nixos-config/shared/dotfiles/nvim/lazy-lock.json";

    # Both terminals take the palette from upstream directly, so they cannot
    # drift from each other or from nvim.
    ".config/kitty/current-theme.conf".source =
      "${inputs.tokyonight}/extras/kitty/tokyonight_${config.theme.style}.conf";

    ".config/ghostty/config".source = themed ./dotfiles/ghostty/config;
    ".config/ghostty/themes/tokyonight_${config.theme.style}".source =
      "${inputs.tokyonight}/extras/ghostty/tokyonight_${config.theme.style}";
    ".config/ghostty/cursor_tail.glsl".source = pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/sahaj-b/ghostty-cursor-shaders/main/cursor_tail.glsl";
      sha256 = "1g9vsbsxnvcj0y6rzdkxrd4mj0ldl9aha7381g8nfs3bz829y46w";
    };

    ".config/zellij/config.kdl".source = themed ./dotfiles/zellij/config.kdl;
    ".config/zellij/themes/tokyonight.kdl".source =
      themed ./dotfiles/zellij/themes/tokyonight.kdl;
    ".config/zellij/layouts" = {
      source = ./dotfiles/zellij/layouts;
      recursive = true;
    };
    ".local/bin/zj" = {
      source = themed ./dotfiles/zellij/zj;
      executable = true;
    };

    # Startup: one kitty window hosting a zellij session, so a crash or a closed
    # terminal costs no history.
    ".config/autostart/kitty.desktop".source = themed ./dotfiles/autostart/kitty.desktop;

    ".local/bin/dashboard" = {
      source = themed ./dotfiles/dashboard/dashboard;
      executable = true;
    };

    ".gitconfig".source = themed ./dotfiles/.gitconfig;

    ".claude/CLAUDE.md".source = themed ./dotfiles/agents/AGENTS.md;
    ".codex/AGENTS.md".source = themed ./dotfiles/agents/AGENTS.md;
    ".gemini/GEMINI.md".source = themed ./dotfiles/agents/AGENTS.md;
  };

  programs.neovim = {
    enable = true;
    withRuby = false;
    withPython3 = false;
    initLua = builtins.readFile ./dotfiles/nvim/init.lua;
  };

  home.packages = with pkgs; [
    ripgrep
    xclip
    git
    delta
    wget
    (config.lib.nixGL.wrap google-chrome)
    (config.lib.nixGL.wrap firefox)
    unzip
    python314
    nodejs
    tsrs
    tsx
    gcc
    tree-sitter
    jq
    deque

    cascadia-code
    (config.lib.nixGL.wrap ghostty)
    gimp
    antigravity-cli
    codex
    claude-code
    claude-move
    opencode
    (config.lib.nixGL.wrap (t3code.override {
      enableClaude = true;
      enableOpencode = true;
      enableGitLab = true;
      browser = config.lib.nixGL.wrap google-chrome;
    }))
    gh
    glab
    github-copilot-cli
    libreoffice
    fd
    zellij
    rlwrap

    swi-prolog
    racket
    factor-lang

    # Clojure
    clojure
    openjdk
    clojure-lsp
    cljfmt

    # Fennel
    fennel-ls
    fnlfmt

    typescript
    ast-grep

    # Neovim language servers and formatters (lua/josh/plugins/lsp.lua, formatting.lua)
    lua-language-server
    pyright
    vscode-langservers-extracted
    clang-tools
    prettierd
    stylua
  ];

  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };

  home.activation.seedT3Settings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${lib.getExe seedT3Settings}
  '';

  fonts.fontconfig.enable = true;

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # Was an unmanaged file that drifted to firefox on its own. Managing it means
  # the GUI "default apps" pickers can no longer change it, since it becomes a
  # read-only store symlink.
  xdg.mimeApps = {
    enable = true;
    defaultApplications = let
      chrome = [ "google-chrome.desktop" ];
    in {
      "text/html" = chrome;
      "application/xhtml+xml" = chrome;
      "application/x-extension-htm" = chrome;
      "application/x-extension-html" = chrome;
      "application/x-extension-shtml" = chrome;
      "application/x-extension-xhtml" = chrome;
      "application/x-extension-xht" = chrome;
      "video/webm" = chrome;
      "x-scheme-handler/http" = chrome;
      "x-scheme-handler/https" = chrome;
      "x-scheme-handler/about" = chrome;
      "x-scheme-handler/unknown" = chrome;
      "x-scheme-handler/chrome" = chrome;

      "x-scheme-handler/claude-cli" = [ "claude-code-url-handler.desktop" ];
      "x-scheme-handler/slack" = [ "slack.desktop" ];
      "x-scheme-handler/discord" = [ "discord.desktop" ];
      "x-scheme-handler/mongodb" = [ "mongodb-compass.desktop" ];
      "x-scheme-handler/mongodb+srv" = [ "mongodb-compass.desktop" ];
      "x-scheme-handler/grokbot" = [ "grok-bot.desktop" ];
      "x-scheme-handler/sand" = [ "grok-bot.desktop" ];

      "application/sql" = [ "nvim.desktop" ];
    };
  };

  programs.git.enable = true; # config in dotfiles/.gitconfig

  programs.kitty = {
    enable = true;
    package = config.lib.nixGL.wrap pkgs.kitty;
    extraConfig = builtins.readFile ./dotfiles/kitty/kitty.conf;
  };

  home.stateVersion = "25.05";

  dconf = {
    enable = true;
    settings."org/gnome/desktop/interface".color-scheme = "prefer-dark";
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;

    # Tools that write ssh config of their own, like `coder config-ssh`, get a
    # file each in here instead of fighting us over ~/.ssh/config. Included
    # first, and ssh takes the first value it is given, so their host blocks
    # beat the catch-all below.
    includes = [ "config.d/*" ];

    settings = let
      tailnet = name: {
        # Stale registrations hold the unsuffixed names, so the live machines are -1.
        HostName = "joshm-${name}-1";
        User = "josh";
        # Keep long remote jobs alive across lid closes and Wi-Fi hops.
        ServerAliveInterval = 30;
        ServerAliveCountMax = 6;
        ControlMaster = "auto";
        ControlPersist = "10m";
      };
    in {
      framework = tailnet "framework";
      thinkpad = tailnet "thinkpad";
      unit = (tailnet "unit") // { HostName = "unit"; };

      "*" = {
        ForwardAgent = false;
        AddKeysToAgent = "no";
        Compression = false;
        ServerAliveInterval = 0;
        ServerAliveCountMax = 3;
        HashKnownHosts = false;
        UserKnownHostsFile = "~/.ssh/known_hosts";
        ControlMaster = "no";
        ControlPath = "~/.ssh/master-%r@%n:%p";
        ControlPersist = "no";
      };
    };
  };

  # Let home Manager install and manage itself.
  programs.home-manager.enable = true;

  # Generating them warns about a missing store reference, a home-manager bug,
  # and the same options are a web search away.
  manual.manpages.enable = false;
}
