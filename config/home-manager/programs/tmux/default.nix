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
{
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
    tmux.pluginSettings = lib.mapAttrs (name: plugin: {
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
    sops.secrets.tmuxp.mode = "0400";
    home.activation.extractTmuxp =
      lib.mkIf
        (config.tmux.tmuxp.enable && builtins.pathExists config.sops.secrets.tmuxp.path)
        (
          config.lib.dag.entryAfter [ "writeBoundary" ] ''
            ${pkgs.python3.withPackages (ps: [ ps.pyyaml ])}/bin/python3 << 'EOF'
            import yaml
            import os
            import sys
            verbose = os.environ.get("VERBOSE", "0") == "1"
            def log(msg):
              if verbose:
                print(msg)
            secret_path = "${config.sops.secrets.tmuxp.path}";
            output_dir = "${config.xdg.configHome}/tmux/tmuxp";
            os.makedirs(output_dir, exist_ok=True)
            if not os.path.exists(secret_path):
              log(f"Warning: secret not found: {secret_path}")
              sys.exit(0)
            try:
              with open(secret_path, 'r') as f:
                tmuxp_data = yaml.safe_load(f)
              for name, content in tmuxp_data.items():
                file_path = os.path.join(output_dir, f"{name}.yaml")
                try:
                  with open(file_path, 'w') as f:
                      yaml.dump(content, f)
                  os.chmod(file_path, 0o444)
                  log(f"Wrote {file_path}")
                except PermissionError:
                  log(f"Warning: Could not write {file_path}, skipping.")
            except Exception as e:
              log(f"Warning: Failed: {e}")
              sys.exit(0)
            EOF
          ''
        );
  }
  # Guarded: this module is also exported as a homeModule, where modules/wal.nix may be absent.
  // lib.optionalAttrs (options ? wal) {
    wal.targets.tmux = {
      # off: pywal.conf links straight to the global ~/.cache/wal render.
      mode = lib.mkDefault (if cfg.wal.enable then "auto" else "off");
      # Sourced from tmux.conf (plugins.nix).
      files."tmux/pywal.conf" = "custom-tmux.conf";
      # Re-source the config in the default server, when one is running.
      hook = lib.mkDefault ''
        tmux has-session 2>/dev/null || return 0
        tmux source-file "''${XDG_CONFIG_HOME:-$HOME/.config}/tmux/tmux.conf"
      '';
    };
  };
}
