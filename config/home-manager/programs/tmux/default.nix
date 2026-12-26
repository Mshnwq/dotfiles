# programs/tmux/default.nix
{
  lib,
  pkgs,
  config,
  options,
  ...
}:
let
  cfg = config.tmux;
  pluginDefs = import ./plugins.nix { inherit lib pkgs config; };
  availablePlugins = pluginDefs.plugins;
  # `order` (default 0) sorts the plugins; the sort is stable. continuum has to
  # load after the theme, because it hooks into the status-right the theme sets.
  enabledPlugins = map (p: removeAttrs p [ "order" ]) (
    builtins.sort (a: b: a.order < b.order) (
      lib.filter (p: p != null) (
        lib.mapAttrsToList (
          name: plugin:
          let
            isEnabled = cfg.pluginSettings.${name}.enable or plugin.defaultEnable;
          in
          if isEnabled then
            {
              inherit (plugin) plugin extraConfig;
              order = plugin.order or 0;
            }
          else
            null
        ) availablePlugins
      )
    )
  );
in
# user.nix passes the tmux.* options: (tmux { ... })
settings: {
  imports = [ { tmux = settings; } ];

  options.tmux.pluginSettings = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            description = "Whether to enable this tmux plugin";
          };
        };
      }
    );
    default = { };
    description = "Settings for individual tmux plugins";
  };

  options.tmux.server.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  options.tmux.tmuxp.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = "Enable tmuxp";
  };

  options.tmux.systemShell.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  options.tmux.shortcut = lib.mkOption {
    type = lib.types.nonEmptyStr;
    default = "Space";
  };

  options.tmux.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Recolour tmux per wal run (wal.targets.tmux, modules/wal.nix).";
  };

  config = {
    # Set default enable values for all available plugins
    tmux.pluginSettings = lib.mapAttrs (_name: plugin: {
      enable = lib.mkDefault plugin.defaultEnable;
    }) availablePlugins;

    programs.tmux = {
      enable = true;
      sensibleOnTop = true;
      terminal = "tmux-256color";
      historyLimit = 1000;
      baseIndex = 1;
      keyMode = "vi";
      mouse = true;
      tmuxp.enable = config.tmux.tmuxp.enable;
      shortcut = config.tmux.shortcut;
      extraConfig = (import ./config.nix { inherit lib config; }).config;
      plugins = enabledPlugins;
    }
    // lib.optionalAttrs config.tmux.systemShell.enable {
      shell = "/usr/bin/zsh";
    };

    home.sessionVariables = lib.mkIf config.tmux.tmuxp.enable {
      TMUXP_CONFIGDIR = "${config.xdg.configHome}/tmux/tmuxp";
    };
    # One file per session, split out of the single `tmuxp` secret so the session
    # names stay private. After sops-nix, so it reads this generation's secret.
    home.activation.extractTmuxp = lib.mkIf config.tmux.tmuxp.enable (
      config.lib.dag.entryAfter [ "writeBoundary" "sops-nix" ] ''
        run ${pkgs.python3.withPackages (ps: [ ps.pyyaml ])}/bin/python3 ${./tmuxp-extract.py} \
          "${config.sops.secrets.tmuxp.path}" "${config.xdg.configHome}/tmux/tmuxp"
      ''
    );
  }
  # Guarded: this module is also exported as a homeModule (root flake.nix), where sops-nix
  # and modules/wal.nix may be absent.
  // lib.optionalAttrs (options ? sops) {
    sops.secrets = lib.mkIf config.tmux.tmuxp.enable { tmuxp.mode = "0400"; };
  }
  // lib.optionalAttrs (options ? wal) {
    wal.targets.tmux = {
      # off: pywal.conf links straight to the global ~/.cache/wal render.
      mode = lib.mkDefault (if cfg.wal.enable then "auto" else "off");
      # Sourced from tmux.conf (plugins.nix).
      files."tmux/pywal.conf" = "custom-tmux.conf";
      # Re-source the config in the default server, when one is running.
      hook = lib.mkDefault ''
        tmux has-session 2>/dev/null || return 0
        tmux source-file "$CFG_HOME/tmux/tmux.conf"
      '';
    };
  };
}
