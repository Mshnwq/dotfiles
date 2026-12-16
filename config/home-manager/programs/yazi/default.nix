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
  # Patched build (hide _templates/_attachments dirs) disabled: it compiled Yazi from source.
  # Using the prebuilt pkgs.yazi instead (cache.nixos.org).
  # # https://github.com/sxyazi/yazi/issues/694
  # # https://forum.obsidian.md/t/enable-use-access-to-hidden-files-and-folders-starting-with-a-dot-dotfiles-dotfolders-within-obsidian/26908
  # patched-yazi =
  #   let
  #     yazi-unwrapped-patched =
  #       inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.yazi-unwrapped.overrideAttrs
  #         (old: {
  #           postPatch = (old.postPatch or "") + ''
  #             awk '
  #               /starts_with\("\."\)/ {
  #                 print "\t\t\tif _name.as_strand().starts_with(\".\") || (_meta.is_dir() && (_name.as_strand().starts_with(\"_templates\") || _name.as_strand().starts_with(\"_attachments\"))) {"
  #                 next
  #               }
  #               { print }
  #             ' yazi-fs/src/cha/kind.rs > kind.rs.tmp && mv kind.rs.tmp yazi-fs/src/cha/kind.rs
  #             echo "=== PATCHED kind.rs ===" >&2
  #             cat yazi-fs/src/cha/kind.rs >&2
  #           '';
  #         });
  #   in
  #   inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.yazi.override {
  #     yazi-unwrapped = yazi-unwrapped-patched;
  #   };

  # Import plugin definitions
  pluginDefs = import ./plugins.nix { inherit pkgs inputs; };
  # TODO: add ClipBoard Plugin
  availablePlugins = pluginDefs.plugins;

  # Filter enabled plugins
  enabledPlugins = lib.filterAttrs (
    name: plugin: cfg.pluginSettings.${name}.enable
  ) availablePlugins;

  # Convert to the format yazi.plugins expects
  pluginsConfig = lib.mapAttrs (name: plugin: plugin.source) enabledPlugins;

  # Import base keymap and merge with enabled plugin keymaps
  baseKeymap = import ./keymap.nix { };
  pluginsKeymap = lib.flatten (
    lib.mapAttrsToList (name: plugin: plugin.keymap or [ ]) enabledPlugins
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
    name: plugin: plugin.settings or { }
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
    name: plugin: plugin.initLua or ""
  ) enabledPlugins;
  mergedInitLua = ''
    ${baseInitLua}
    ${lib.concatStringsSep "\n" pluginsInitLua}
  '';
in
{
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
    yazi.pluginSettings = lib.mapAttrs (name: plugin: {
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
      # Not the yazi flake package: it is built against an older glibc than our nixpkgs, so its
      # ffmpeg/ffprobe fail to start under nixGL's LD_LIBRARY_PATH (no audio/video previews).
      # package = inputs.yazi.packages.${pkgs.stdenv.hostPlatform.system}.default;
      # package = patched-yazi;
      package = pkgs.yazi;
      enableZshIntegration = false;
      enableBashIntegration = false;
      plugins = pluginsConfig;
      initLua = mergedInitLua;
      settings = mergedSettings;
    };

    sops.secrets.yazi-goto.mode = "0400";
    # keymap.toml is the generated keymap, with the yazi-goto secret appended when sops
    # is on: sops-nix renders that at runtime, so the secret stays out of the store.
    xdg.configFile."yazi/keymap.toml" = lib.mkIf (!cfg.sops.enable) {
      force = true;
      source = keymapToml;
    };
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
  # Guarded: this module is also exported as a homeModule, where modules/wal.nix may be absent.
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
