# modules/which-key.nix
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.which-key;

  entryType = lib.types.submodule {
    options = {
      key = lib.mkOption { type = lib.types.str; };
      desc = lib.mkOption { type = lib.types.str; };
      cmd = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
      submenu = lib.mkOption {
        type = lib.types.nullOr (lib.types.listOf entryType);
        default = null;
      };
    };
  };

  # Menus and submenus are shown alphabetically by description, ignoring case.
  entriesToYAML =
    indent: entries:
    lib.concatStrings (
      map (entryToYAML indent) (lib.sort (a: b: lib.toLower a.desc < lib.toLower b.desc) entries)
    );

  entryToYAML =
    indent: entry:
    let
      pad = lib.strings.replicate indent " ";
    in
    ''
      ${pad}- key: "${entry.key}"
      ${pad}  desc: ${entry.desc}
    ''
    + lib.optionalString (entry.cmd != null) ''
      ${pad}  cmd: ${entry.cmd}
    ''
    + lib.optionalString (entry.submenu != null) (
      ''
        ${pad}  submenu:
      ''
      + entriesToYAML (indent + 4) entry.submenu
    );
in
{
  options.programs.which-key = {
    enable = lib.mkEnableOption "which-key";
    entries = lib.mkOption {
      type = lib.types.listOf entryType;
      default = [ ];
    };
  };

  options.programs.which-key.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Recolour the which-key popup per wal run (wal.targets.wlr, modules/wal.nix).";
  };

  # config.yaml = a 3-line colour header + the menu body from the store. It is a
  # rendered file in ~/.local/state, not a store link: the wal hook re-renders the
  # header from $color* (so --wallpaper / --pin reach it), activation re-renders the
  # body. No eval-time read of ~/.cache/wal, no sudo sed. wlr-which-key reads its
  # config on every launch, so nothing needs reloading.
  config = lib.mkIf cfg.enable (
    let
      stateFile = "${config.xdg.stateHome}/wal/targets/wlr/config.yaml";
      body = pkgs.writeText "wlr-which-key-body.yaml" (
        ''
          font: JetBrainsMono Nerd Font 12
          anchor: top-left
          margin_right: 0
          margin_bottom: 0
          margin_left: 20
          margin_top: 20
          separator: " ➜ "
          border_width: 1.5
          corner_r: 5
          padding: 20
          rows_per_column: 5
          column_padding: 20
          auto_kbd_layout: true
          menu:
        ''
        + entriesToYAML 2 cfg.entries
      );
      # usage: wlr-which-key-render <background> <border> <color>, or --keep to reuse
      # the current header (activation: a menu change must not undo a pinned colour).
      render = pkgs.writeShellScript "wlr-which-key-render" ''
        set -euo pipefail
        out="${stateFile}"
        mkdir -p "''${out%/*}"
        if [[ $1 == --keep ]]; then
          header=$(head -n 3 "$out")
        else
          header=$(printf 'background: "%s"\nborder: "%s"\ncolor: "%s"' "$1" "$2" "$3")
        fi
        { printf '%s\n' "$header"; cat ${body}; } >"$out.tmp"
        mv -f "$out.tmp" "$out"
      '';
      walColors = "${config.xdg.cacheHome}/wal/colors";
    in
    {
      home.packages = [ pkgs.wlr-which-key ];
      # force: replaces the old store link this path used to be.
      home.file.".config/wlr-which-key/config.yaml" = {
        force = true;
        source = config.lib.file.mkOutOfStoreSymlink stateFile;
      };
      home.activation.wlrWhichKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        if [ -f "${stateFile}" ] && head -n 1 "${stateFile}" | grep -q '^background: '; then
          run ${render} --keep
        elif [ -f "${walColors}" ]; then
          run ${render} "$(sed -n 1p "${walColors}")88" "$(sed -n 9p "${walColors}")" "$(sed -n 8p "${walColors}")"
        else
          run ${render} "#0d0d1f88" "#5c5c71" "#c2c2c7"
        fi
      '';
      wal.targets.wlr = {
        mode = lib.mkDefault (if cfg.wal.enable then "auto" else "off");
        hook = lib.mkDefault ''${render} "''${color0}88" "$color8" "$color7"'';
      };
    }
  );
}
