# pkgs/nixpaks/qbittorrent.nix
#
# qBittorrent in a bubblewrap sandbox built by NixPak, installed by
# programs/nixpak/qbittorrent.nix.
#
# What it can reach, and nothing else in $HOME:
#   rw  ~/.var/app/org.qbittorrent.qBittorrent   config and data. The same
#       directory and XDG layout as the Flatpak it replaced, so nothing was
#       migrated and going back is free. Never run both at once.
#   rw  ~/Downloads/Torrent
#   ro  ~/.local/state/wal/targets/qbit          the pywal theme. The directory,
#       not the file: the hook replaces the file, which a file bind would miss.
#   plus the network, the Wayland socket and a filtered D-Bus. No GPU (its UI is
#   Qt Widgets, drawn on the CPU), no X11, no sound.
#
# The environment is cleared, so variables of the session (tokens, nixGL's
# LD_LIBRARY_PATH) do not get in; what the app needs is set below.
#
# .torrent files: a path outside the sandbox means nothing inside it, and NixPak
# has no equivalent of `flatpak run --file-forwarding`. The outer script copies
# local .torrent arguments into the app's cache and passes the copies. The file
# picker goes through the portal, which grants access to the picked file only.
{
  lib,
  pkgs,
  nixpak,
  # Extra NixPak module, for tests (`override { extraModule = ...; }`).
  extraModule ? { },
}:
let
  appId = "org.qbittorrent.qBittorrent";

  sandboxed =
    (import "${nixpak}/modules" { inherit lib pkgs; } {
      config =
        { sloth, ... }:
        let
          home = sloth.concat' sloth.homeDir;
          runtime = sloth.concat' sloth.runtimeDir;
        in
        {
          imports = [ extraModule ];

          app.package = pkgs.qbittorrent;
          flatpak.appId = appId;

          # As in the Flathub manifest, plus the portals.
          dbus.policies = {
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.*" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.freedesktop.PowerManagement" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          };

          etc.sslCertificates.enable = true;
          fonts.enable = true;
          locale.enable = true;
          timeZone.enable = true;

          bubblewrap = {
            network = true;
            newSession = true;
            clearEnv = true;
            sockets.wayland = true;

            bind.rw = [
              (sloth.mkdir sloth.appDir)
              (sloth.mkdir (home "/Downloads/Torrent"))
              # files picked in the portal's file chooser
              [
                (runtime "/doc/by-app/${appId}")
                (runtime "/doc")
              ]
              # the path the portal returns for them
              [
                (runtime "/doc/by-app/${appId}")
                "/run/flatpak/doc"
              ]
            ];
            bind.ro = [ (home "/.local/state/wal/targets/qbit") ];
            tmpfs = [ "/tmp" ];

            env = {
              HOME = sloth.homeDir;
              XDG_RUNTIME_DIR = sloth.runtimeDir;
              XDG_CONFIG_HOME = sloth.appConfigDir;
              XDG_DATA_HOME = sloth.appDataDir;
              XDG_CACHE_HOME = sloth.appCacheDir;
              XDG_CURRENT_DESKTOP = sloth.envOr "XDG_CURRENT_DESKTOP" "Hyprland";
              XDG_SESSION_TYPE = "wayland";
              XDG_DATA_DIRS = lib.makeSearchPath "share" [
                pkgs.adwaita-icon-theme
                pkgs.hicolor-icon-theme
                pkgs.shared-mime-info
              ];
              WAYLAND_DISPLAY = sloth.envOr "WAYLAND_DISPLAY" "wayland-0";
              QT_QPA_PLATFORM = "wayland";
              QT_QPA_PLATFORMTHEME = "xdgdesktopportal";
              XCURSOR_PATH = "${pkgs.adwaita-icon-theme}/share/icons";
              XCURSOR_SIZE = sloth.envOr "XCURSOR_SIZE" "24";
              LANG = sloth.envOr "LANG" "C.UTF-8";
              PATH = lib.makeBinPath [ pkgs.coreutils ];
            };
          };
        };
    }).config;

  launcher = pkgs.writeShellScript "qbittorrent" ''
    set -euo pipefail
    inbox="$HOME/.var/app/${appId}/cache/inbox"
    args=()
    for arg in "$@"; do
      file="$arg"
      if [[ $file == file://* ]]; then
        file="''${file#file://}"
        file="''${file//\\/\\\\}"
        printf -v file '%b' "''${file//%/\\x}"
      fi
      if [[ $file == *.torrent && -f $file ]]; then
        ${pkgs.coreutils}/bin/mkdir -p "$inbox"
        # copies are only needed until qBittorrent has read them
        ${pkgs.findutils}/bin/find "$inbox" -mindepth 1 -mmin +1440 -delete
        dir="$(${pkgs.coreutils}/bin/mktemp -d "$inbox/XXXXXX")"
        ${pkgs.coreutils}/bin/cp -- "$file" "$dir/"
        arg="$dir/''${file##*/}"
      fi
      args+=("$arg")
    done
    exec ${sandboxed.script}/bin/qbittorrent "''${args[@]}"
  '';
in
pkgs.symlinkJoin {
  name = "qbittorrent-sandboxed-${pkgs.qbittorrent.version}";
  paths = [ sandboxed.env ];
  postBuild = ''
    rm "$out/bin/qbittorrent"
    ln -s ${launcher} "$out/bin/qbittorrent"
  '';
  meta.mainProgram = "qbittorrent";
}
