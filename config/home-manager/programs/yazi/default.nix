# programs/yazi/default.nix
{
  lib,
  pkgs,
  config,
  options,
  inputs,
  ...
}:
let
  cfg = config.yazi;
  # Our nixpkgs' wrapper around the patched yazi-unwrapped (pkgs/yazi-patched: Obsidian vault
  # dirs hidden), which CI builds and mshnwq.cachix.org serves. Plain pkgs.yazi where the
  # overlay is absent (this module is also exported by the root flake).
  yaziPackage =
    if pkgs ? yazi-unwrapped-patched then
      pkgs.yazi.override { yazi-unwrapped = pkgs.yazi-unwrapped-patched; }
    else
      pkgs.yazi;

  # Import plugin definitions
  pluginDefs = import ./plugins.nix { inherit pkgs inputs; };
  # TODO: add ClipBoard Plugin
  availablePlugins = pluginDefs.plugins;

  # Filter enabled plugins
  enabledPlugins = lib.filterAttrs (
    name: _plugin: cfg.pluginSettings.${name}.enable
  ) availablePlugins;

  # Convert to the format yazi.plugins expects
  pluginsConfig = lib.mapAttrs (_name: plugin: plugin.source) enabledPlugins;

  # Import base keymap and merge with enabled plugin keymaps
  baseKeymap = import ./keymap.nix { };
  pluginsKeymap = lib.flatten (
    lib.mapAttrsToList (_name: plugin: plugin.keymap or [ ]) enabledPlugins
  );
  mergedKeymap = baseKeymap // {
    mgr = (baseKeymap.mgr or { }) // {
      prepend_keymap = (baseKeymap.mgr.prepend_keymap or [ ]) ++ pluginsKeymap;
    };
  };

  keymapToml = (pkgs.formats.toml { }).generate "keymap.toml" mergedKeymap;

  # Import base settings and merge with enabled plugin settings
  baseSettings = import ./settings.nix { };
  pluginsSettings = lib.mapAttrsToList (
    _name: plugin: plugin.settings or { }
  ) enabledPlugins;
  # mergedSettings = lib.foldl' lib.recursiveUpdate baseSettings pluginsSettings;
  # TODO: so ugly
  mergePluginSettings =
    a: b:
    let
      mergePlugin = key: (a.plugin.${key} or [ ]) ++ (b.plugin.${key} or [ ]);
      mergeOpener = key: (a.opener.${key} or [ ]) ++ (b.opener.${key} or [ ]);
      openerKeys = [ "play" ];
      pluginKeys = [
        "prepend_preloaders"
        "prepend_previewers"
      ];
    in
    lib.recursiveUpdate a (
      (lib.optionalAttrs (b ? plugin) {
        plugin = lib.genAttrs pluginKeys mergePlugin;
      })
      // (lib.optionalAttrs (b ? opener) {
        opener = lib.genAttrs openerKeys mergeOpener;
      })
    );
  mergedSettings = lib.foldl' mergePluginSettings baseSettings pluginsSettings;

  # Import base initlua and merge with enabled plugin initlua
  baseInitLua = builtins.readFile ./init.lua;
  pluginsInitLua = lib.mapAttrsToList (
    _name: plugin: plugin.initLua or ""
  ) enabledPlugins;
  mergedInitLua = ''
    ${baseInitLua}
    ${lib.concatStringsSep "\n" pluginsInitLua}
  '';
in
# user.nix passes the yazi.* options: (yazi { ... })
settings: {
  imports = [ { yazi = settings; } ];

  options.yazi.pluginSettings = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            description = "Whether to enable this Yazi plugin";
          };
        };
      }
    );
    default = { };
    description = "Settings for individual Yazi plugins";
  };

  options.yazi.sops.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  options.yazi.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Theme yazi per wal run and restart FileTerm (wal.targets.yazi, modules/wal.nix).";
  };

  config = {
    yazi.pluginSettings = lib.mapAttrs (_name: plugin: {
      enable = lib.mkDefault plugin.defaultEnable;
    }) availablePlugins;

    home.packages = with pkgs; [
      gnome-epub-thumbnailer
      trash-cli
      mediainfo
      exiftool
    ];

    programs.yazi = {
      enable = true;
      # Not the yazi flake's wrapped package: it is built against an older glibc than our
      # nixpkgs, so its ffmpeg/ffprobe fail to start under nixGL's LD_LIBRARY_PATH (no
      # audio/video previews). Only its unwrapped binary is used, see yaziPackage.
      package = yaziPackage;
      enableZshIntegration = false;
      enableBashIntegration = false;
      plugins = pluginsConfig;
      initLua = mergedInitLua;
      settings = mergedSettings;
    };

    # keymap.toml is the generated keymap, with the yazi-goto secret appended when sops
    # is on: sops-nix renders that at runtime, so the secret stays out of the store.
    xdg.configFile."yazi/keymap.toml" = lib.mkIf (!cfg.sops.enable) {
      force = true;
      source = keymapToml;
    };
  }
  # Guarded: this module is also exported as a homeModule (root flake.nix), where sops-nix
  # and modules/wal.nix may be absent.
  // lib.optionalAttrs (options ? sops) {
    sops.secrets = lib.mkIf cfg.sops.enable { yazi-goto.mode = "0400"; };
    sops.templates = lib.mkIf cfg.sops.enable {
      "yazi-keymap.toml" = {
        path = "${config.xdg.configHome}/yazi/keymap.toml";
        file = pkgs.concatText "yazi-keymap.toml" [
          keymapToml
          (pkgs.writeText "yazi-goto" config.sops.placeholder.yazi-goto)
        ];
      };
    };
  }
  // lib.optionalAttrs (options ? wal) {
    wal.targets.yazi = {
      # off: theme.toml still links to the global ~/.cache/wal render, with no restart.
      mode = lib.mkDefault (if cfg.wal.enable then "auto" else "off");
      files."yazi/theme.toml" = "custom-yazi.toml";
      # app:theme makes yazi re-read theme.toml in place (26.9; tested on scratch instances);
      # receiver 0 broadcasts to every running yazi, so no restart and no tab saving.
      # No yazi running: ya fails, which is fine.
      hook = lib.mkDefault "${config.programs.yazi.package}/bin/ya emit-to 0 app:theme 2>/dev/null || true";
    };
  };
}
