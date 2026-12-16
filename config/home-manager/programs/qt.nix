# Qt / KDE theming from pywal, plus Dolphin.
#
# Pieces (each a wal target in modules/wal.nix, so --wallpaper / --pin reach them):
#   papirus   Papirus-Pywal: an icon theme that only holds the pywal-coloured folder icons
#             (config/wal/templates/Papirus) and inherits everything else from the
#             unmodified Papirus-Dark in nixpkgs. Replaces the downloaded Papirus copy that
#             papirus-folders used to edit in place.
#   kvantum   the Kvantum themes Pywal / PywalNT (config/wal/templates/Plasma/*).
#   kde       the KDE colour scheme (Plasma/color-scheme.colors) merged into kdeglobals,
#             which KDE apps read for their colours; kdeglobals stays a normal file
#             because KDE apps write their own keys into it.
# qt6ct.conf and kvantum.kvconfig are plain declarative files.
#
# Qt plugins: Nix Qt apps only see the plugins on their own QT_PLUGIN_PATH, and a global
# QT_PLUGIN_PATH would make Fedora's Qt apps load Nix-built plugins (another Qt, likely a
# crash). So only Dolphin's wrapper adds Kvantum and qt6ct.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (inputs.home-manager.lib.hm) dag;
  cfg = config.qt-theme;
  configDir = config.xdg.configHome;
  dataDir = config.xdg.dataHome;
  stateDir = "${config.xdg.stateHome}/wal/targets";
  walCache = "${config.xdg.cacheHome}/wal";
  outOfStore = config.lib.file.mkOutOfStoreSymlink;

  iconTheme = "Papirus-Pywal";
  # The sizes config/wal/templates/Papirus renders (papirus-folders' set).
  sizes = [
    "22x22"
    "24x24"
    "32x32"
    "48x48"
    "64x64"
  ];
  kvantum = pkgs.kdePackages.qtstyleplugin-kvantum;
  qt6ct = pkgs.kdePackages.qt6ct;

  # Papirus names that are links to a folder icon (inode-directory.svg -> folder.svg,
  # desktop.svg -> user-desktop.svg, ...): "<alias> <standard name>" per size, so the
  # copy can recreate them. Without these Dolphin's main view (inode-directory) stays blue.
  papirusAliases = pkgs.runCommand "papirus-pywal-aliases" { } ''
    mkdir $out
    for size in ${toString sizes}; do
      for l in ${pkgs.papirus-icon-theme}/share/icons/Papirus/$size/places/*.svg; do
        [ -L "$l" ] || continue
        f=$(readlink -f "$l")
        f=''${f##*/} a=''${l##*/}
        [[ $f =~ ^(folder|user)-blue(-.*)?\.svg$ ]] || continue
        std="''${BASH_REMATCH[1]}''${BASH_REMATCH[2]}.svg"
        [ "$a" = "$std" ] || echo "$a $std"
      done >"$out/$size"
    done
  '';

  # papirus-folders' renaming, done on our own copy instead of on Papirus:
  # folder-cat-mocha-pywal-documents.svg -> folder-documents.svg (same for user-*).
  # Each size's places/ is rebuilt beside the old one and swapped in.
  papirusApply = pkgs.writeShellScript "wal-papirus-apply" ''
    set -euo pipefail
    src=$1 dst=$2
    [ -d "$src" ] || { echo "no Papirus render in $src" >&2; exit 1; }
    for size in ${toString sizes}; do
      new="$dst/$size/places.new" old="$dst/$size/places.old"
      rm -rf "$new" "$old"
      mkdir -p "$new"
      for f in "$src/$size/places/"*.svg; do
        n=''${f##*/}
        cp "$f" "$new/''${n/-cat-mocha-pywal/}"
      done
      while read -r alias target; do
        if [ -e "$new/$target" ] && [ ! -e "$new/$alias" ]; then ln -s "$target" "$new/$alias"; fi
      done <${papirusAliases}/$size
      if [ -d "$dst/$size/places" ]; then mv "$dst/$size/places" "$old"; fi
      mv "$new" "$dst/$size/places"
      rm -rf "$old"
    done
  '';

  # index.theme for Papirus-Pywal. The @2x directories (HiDPI) point at the same SVGs.
  dirs = lib.concatMap (s: [
    {
      name = "${s}/places";
      size = s;
      scale = 1;
    }
    {
      name = "${s}@2x/places";
      size = s;
      scale = 2;
    }
  ]) sizes;
  indexTheme = ''
    [Icon Theme]
    Name=${iconTheme}
    Comment=Papirus with pywal-coloured folders (programs/qt.nix)
    Inherits=Papirus-Dark,breeze-dark,hicolor
    Directories=${lib.concatMapStringsSep "," (d: d.name) dirs}
  ''
  + lib.concatMapStrings (d: ''

    [${d.name}]
    Context=Places
    Size=${lib.head (lib.splitString "x" d.size)}
    Scale=${toString d.scale}
    Type=Fixed
  '') dirs;

  # kdeglobals = the KDE .colors scheme merged key by key (pkgs/ini-merge keeps the keys
  # KDE apps wrote themselves) plus these. UiSettings: outside Plasma, KDE apps otherwise
  # apply their automatic scheme (Breeze Light) to the app palette, which gave Dolphin
  # dark item text and a white status bar.
  kdeglobalsExtra = pkgs.writeText "kdeglobals-pywal" ''
    [Icons]
    Theme=${iconTheme}

    [UiSettings]
    ColorScheme=Pywal
  '';
  kdeglobalsApply = colors: target: "${lib.getExe pkgs.ini-merge} ${target} ${colors} ${kdeglobalsExtra}";

  # Dolphin with Kvantum + qt6ct on its plugin path. Its FileManager1 D-Bus service is
  # left out so it doesn't become the handler for "show in folder" in other apps.
  dolphin = config.lib.nixGL.wrap (
    pkgs.symlinkJoin {
      name = "dolphin-themed-${pkgs.kdePackages.dolphin.version}";
      paths = [ pkgs.kdePackages.dolphin ];
      nativeBuildInputs = [ pkgs.makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/dolphin \
          --prefix QT_PLUGIN_PATH : ${
            lib.makeSearchPath "lib/qt-6/plugins" [
              kvantum
              qt6ct
            ]
          } \
          --set QT_QPA_PLATFORMTHEME qt6ct \
          --set QT_STYLE_OVERRIDE kvantum
        rm -f $out/share/dbus-1/services/org.kde.dolphin.FileManager1.service
      '';
    }
  );

  walMode = if cfg.wal.enable then "auto" else "off";
in
{
  options.qt-theme = {
    wal.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Recolour Papirus-Pywal, Kvantum and kdeglobals per wal run (wal.targets.papirus / kvantum / kde).";
    };
    dolphin.enable = lib.mkEnableOption "Dolphin, wrapped with Kvantum and qt6ct";
  };

  config = lib.mkMerge [
    {
      home.packages = [
        pkgs.papirus-icon-theme
        kvantum # kvantummanager
      ];

      # --- Papirus-Pywal -------------------------------------------------------
      xdg.dataFile = {
        "icons/${iconTheme}/index.theme".text = indexTheme;
      }
      // lib.listToAttrs (
        lib.concatMap (s: [
          (lib.nameValuePair "icons/${iconTheme}/${s}" { source = outOfStore "${stateDir}/papirus/${s}"; })
          (lib.nameValuePair "icons/${iconTheme}/${s}@2x" {
            source = outOfStore "${stateDir}/papirus/${s}";
          })
        ]) sizes
      );

      wal.targets.papirus = {
        mode = lib.mkDefault walMode;
        # touch: GTK rescans an icon theme whose directory mtime changed.
        hook = lib.mkDefault ''
          ${papirusApply} "$WAL_CACHE/Papirus/Pywal" "$WAL_STATE/papirus"
          touch "''${XDG_DATA_HOME:-$HOME/.local/share}/icons/${iconTheme}"
        '';
      };

      # GTK apps: the icon theme they used to get by Papirus-Dark being edited in place.
      dconf.settings."org/gnome/desktop/interface".icon-theme = iconTheme;

      # --- Kvantum ---------------------------------------------------------------
      wal.targets.kvantum = {
        mode = lib.mkDefault walMode;
        files = {
          "Kvantum/Pywal/Pywal.kvconfig" = "Plasma/Pywal/Pywal.kvconfig";
          "Kvantum/Pywal/Pywal.svg" = "Plasma/Pywal/Pywal.svg";
          "Kvantum/PywalNT/PywalNT.kvconfig" = "Plasma/PywalNT/PywalNT.kvconfig";
          "Kvantum/PywalNT/PywalNT.svg" = "Plasma/PywalNT/PywalNT.svg";
        };
      };
      # PywalNT: the theme without translucency, for apps that draw badly with it.
      xdg.configFile."Kvantum/kvantum.kvconfig" = {
        force = true;
        text = ''
          [General]
          theme=Pywal

          [Applications]
          PywalNT=gwenview, systemsettings
        '';
      };

      # --- KDE colours (kdeglobals) ---------------------------------------------
      wal.targets.kde = {
        mode = lib.mkDefault walMode;
        hook = lib.mkDefault ''
          ${kdeglobalsApply ''"$WAL_CACHE/Plasma/color-scheme.colors"'' ''"''${XDG_CONFIG_HOME:-$HOME/.config}/kdeglobals"''}
        '';
      };

      # --- qt6ct -----------------------------------------------------------------
      # Read by Qt apps that load the qt6ct platform theme (Dolphin's wrapper).
      xdg.configFile."qt6ct/qt6ct.conf" = {
        force = true;
        text = ''
          [Appearance]
          custom_palette=false
          icon_theme=${iconTheme}
          standard_dialogs=default
          style=kvantum
        '';
      };

      home.activation = {
        # The old setupKvantumTheme linked whole directories into the cache. Remove those
        # links before home-manager links files under them, or it would write through
        # them into ~/.cache/wal. Same for the color-schemes link nothing reads now.
        qtThemeMigrate = dag.entryBefore [ "checkLinkTargets" ] ''
          for l in "${configDir}/Kvantum/Pywal" "${configDir}/Kvantum/PywalNT" \
            "${dataDir}/color-schemes/Pywal.colors"; do
            if [ -L "$l" ]; then run rm "$l"; fi
          done
        '';
        # Seed the icons and kdeglobals from the global cache, so the theme never points
        # at an empty directory before the first wal run.
        qtThemeSeed = dag.entryAfter [ "writeBoundary" ] (
          lib.optionalString (walMode != "off") ''
            if [ ! -d "${stateDir}/papirus/48x48/places" ] && [ -d "${walCache}/Papirus/Pywal" ]; then
              run ${papirusApply} "${walCache}/Papirus/Pywal" "${stateDir}/papirus"
            fi
            if [ -f "${walCache}/Plasma/color-scheme.colors" ]; then
              run ${kdeglobalsApply ''"${walCache}/Plasma/color-scheme.colors"'' ''"${configDir}/kdeglobals"''}
            fi
          ''
        );
      };
    }

    (lib.mkIf cfg.dolphin.enable {
      home.packages = [ dolphin ];
      # Outside Plasma there is no applications.menu, so KDE's "Open With" lists nothing.
      xdg.configFile."menus/applications.menu".text = ''
        <!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN"
          "http://www.freedesktop.org/standards/menu-spec/1.0/menu.dtd">
        <Menu>
          <Name>Applications</Name>
          <DefaultAppDirs/>
          <DefaultDirectoryDirs/>
          <Include><All/></Include>
        </Menu>
      '';
      programs.which-key.entries = [
        {
          key = "f";
          desc = "Dolphin";
          cmd = "dolphin";
        }
      ];
    })
  ];
}
