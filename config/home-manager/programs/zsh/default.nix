# programs/zsh/default.nix
{
  config,
  options,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.zsh;
  pluginDefs = import ./plugins.nix { inherit pkgs; };
  availablePlugins = pluginDefs.plugins;
  enabledPlugins = lib.attrValues (
    lib.filterAttrs (name: _plugin: cfg.pluginSettings.${name}.enable or false) availablePlugins
  );
in
# user.nix passes the zsh.* options: (zsh { ... })
settings: {
  imports = [
    ./distrobox.nix
    { zsh = settings; }
  ];

  options.zsh.pluginSettings = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            description = "Whether to enable this zsh plugin";
          };
        };
      }
    );
    default = { };
    description = "Settings for individual zsh plugins";
  };
  options.zsh.debug.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };
  options.zsh.devenv.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  options.zsh.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Prompt (p10k) and fzf colours per wal run (wal.targets.p10k, modules/wal.nix).";
  };

  config = {
    home.packages = with pkgs; [
      bat
      fzf # needed by fzf-tab, Ctrl+R history widget and the Executer menus
      dfrs
      eza
      tldr
      jless
      ripgrep
      util-linux
      zoxide
      zsh-powerlevel10k
    ];
    home.sessionVariables = {
      FZF_PATH = "${config.xdg.configHome}/fzf";
    };
    home.file = {
      # step 08: also zcompile fzf's key-bindings.zsh / completion.zsh (sourced via fzf.zsh)
      "${config.xdg.configHome}/fzf/shell".source =
        pkgs.runCommand "fzf-shell" { nativeBuildInputs = [ pkgs.zsh ]; }
          ''
            cp -r ${
              builtins.fetchGit {
                url = "https://github.com/junegunn/fzf.git";
                rev = "978b6254c71a8b71d0ad0e58bee74c70a53c1345";
              }
            }/shell $out
            chmod -R u+w $out
            for f in $out/*.zsh; do zsh -fc 'zcompile -R -- "$1.zwc" "$1"' _ "$f" || echo "zcompile skipped: $f"; done
          '';
    };

    programs.zsh = {
      enable = true;
      dotDir = "${config.xdg.configHome}/zsh";
      # PERF step 01: /etc/zshrc re-sources every /etc/profile.d/*.sh on each
      # NON-login shell (~110 ms, ~47% of startup). A non-login shell inherits all
      # of that environment from its parent already, so skip the system rc files
      # there. Login shells (TTY, SSH) keep the full system init. The few
      # shell-local things /etc/zshrc provided are replicated in config.nix.
      envExtra = ''
        [[ -o login ]] || setopt NO_GLOBAL_RCS
      '';
      history.save = 20000;
      history.size = 20000;
      setOptions = [
        "HIST_FIND_NO_DUPS" # When searching history don't display results already cycled through twice
        "AUTOCD" # change directory just by typing its name
        "PROMPT_SUBST" # enable command substitution in prompt
        "MENU_COMPLETE" # Automatically highlight first element of completion menu
        "LIST_PACKED" # The completion menu takes less space.
        "AUTO_LIST" # Automatically list choices on ambiguous completion.
        "COMPLETE_IN_WORD" # Complete from both ends of a word.
      ];
      # FIX + PERF step 06: the previous check was
      #   [[ -n $ZDOTDIR/.zcompdump(#qN.mh+24) ]]
      # but [[ ]] never performs globbing, so that is a literal non-empty string
      # and `compinit -C` ran unconditionally: the dump was never refreshed (it
      # dated from 2025-12-21) and never zcompiled. Now: regenerate when the dump
      # is missing or older than 24h, and keep a .zwc next to it.
      completionInit = ''
        autoload -Uz compinit
        () {
          setopt local_options extended_glob
          local dump=$ZDOTDIR/.zcompdump
          local -a fresh=($dump(N.mh-24))
          if (( $#fresh )); then
            compinit -C -d $dump   # dump < 24h old: trust it, skip the fpath scan
          else
            compinit -u -d $dump   # regenerate (skip insecure-dir checks)
          fi
          [[ $dump.zwc -nt $dump ]] || zcompile -R $dump
        }
      '';
      initContent = (import ./config.nix { inherit config pkgs lib; }).config;
      plugins = enabledPlugins;
    };
    # (step 07) The ~/.cache/p10k copy + compileP10k activation that used to be
    # here are gone: p10k is now pre-compiled at build time in config.nix.
  }
  # Guarded: this module is also exported as a homeModule, where modules/wal.nix may be absent.
  // lib.optionalAttrs (options ? wal) {
    wal.targets.p10k = {
      # off: both files link straight to the global ~/.cache/wal render.
      mode = lib.mkDefault (if cfg.wal.enable then "auto" else "off");
      files."zsh/p10k-pywal.zsh" = "custom-p10k.sh";
      files."zsh/fzf-pywal.sh" = "custom-fzf.sh";
      # Nothing to push: every open zsh re-sources on its next prompt (precmd in config.nix).
      hook = lib.mkDefault ":";
    };
  };
}
